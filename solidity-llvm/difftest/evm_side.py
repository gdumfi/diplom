"""Сторона «настоящая EVM»: тот же исходник компилируется эталонным solc и
исполняется в EVM средствами Foundry.

Для каждого случая в свежий экземпляр контракта записывается начальное состояние
(cheatcode store), вызов делается от имени нужного отправителя (prank), после чего
читаются признак успеха, возвращённые данные и ячейки хранилища. Раскладку
переменных по ячейкам и селекторы функций сообщает сам solc — мы их не вычисляем.
"""

import json
import os
import subprocess

IMAGE = os.environ.get("DIFFTEST_FOUNDRY_IMAGE", "ghcr.io/foundry-rs/foundry:latest")
SOLC_VERSION = os.environ.get("DIFFTEST_SOLC", "0.8.26")
CACHE = os.path.expanduser(os.environ.get("DIFFTEST_CACHE", "~/.cache/solidity-llvm-difftest"))
# docker может хранить устаревший вход в ghcr.io, из-за которого публичный образ
# не скачивается; пустой каталог настроек заставляет его идти анонимно
DOCKER_ENV = dict(os.environ, DOCKER_CONFIG=os.path.join(CACHE, "docker-anon"))

FOUNDRY_TOML = f"""[profile.default]
src = "src"
test = "test"
out = "out"
solc = "{SOLC_VERSION}"
optimizer = false
# память в тесте не освобождается, её расширение дорожает квадратично;
# лимит газа по умолчанию (2^30) кончается на нескольких сотнях случаев
gas_limit = "18446744073709551615"
memory_limit = 1073741824
fs_permissions = [{{ access = "read-write", path = "./" }}]
"""

TEST_TEMPLATE = """// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.12;

import "../src/Target.sol";

interface Vm {
    function store(address target, bytes32 slot, bytes32 value) external;
    function load(address target, bytes32 slot) external view returns (bytes32);
    function prank(address sender) external;
    function readFileBinary(string calldata path) external view returns (bytes memory);
    function writeLine(string calldata path, string calldata line) external;
    function toString(bytes calldata value) external pure returns (string memory);
    function toString(bytes32 value) external pure returns (string memory);
}

contract DiffTest {
    Vm constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));
    uint256 constant NSLOTS = __NSLOTS__;

    function _word(bytes memory blob, uint256 offset) internal pure returns (bytes32 w) {
        assembly { w := mload(add(add(blob, 32), offset)) }
    }

    // запись случая: отправитель, NSLOTS слов состояния, nargs слов аргументов
    function _run(bytes4 selector, uint256 nargs, string memory inPath, string memory outPath) internal {
        bytes memory blob = vm.readFileBinary(inPath);
        uint256 rec = (1 + NSLOTS + nargs) * 32;
        for (uint256 base = 0; base + rec <= blob.length; base += rec) {
            __CONTRACT__ target = new __CONTRACT__();
            for (uint256 s = 0; s < NSLOTS; s++) {
                vm.store(address(target), bytes32(s), _word(blob, base + 32 * (1 + s)));
            }
            bytes memory callData = abi.encodePacked(selector);
            for (uint256 a = 0; a < nargs; a++) {
                callData = bytes.concat(callData, _word(blob, base + 32 * (1 + NSLOTS + a)));
            }
            vm.prank(address(uint160(uint256(_word(blob, base)))));
            (bool ok, bytes memory ret) = address(target).call(callData);
            string memory line = string.concat(ok ? "1 " : "0 ", vm.toString(ret));
            for (uint256 s = 0; s < NSLOTS; s++) {
                line = string.concat(line, " ", vm.toString(vm.load(address(target), bytes32(s))));
            }
            vm.writeLine(outPath, line);
        }
    }

__RUNS__
}
"""


def _forge(project, *args):
    os.makedirs(CACHE, exist_ok=True)
    os.makedirs(DOCKER_ENV["DOCKER_CONFIG"], exist_ok=True)
    return subprocess.run(
        ["docker", "run", "--rm", "-u", f"{os.getuid()}:{os.getgid()}",
         "-e", "HOME=/cache", "-v", f"{CACHE}:/cache",
         "-v", f"{project}:/w", "-w", "/w", "--entrypoint", "forge", IMAGE, *args],
        capture_output=True, text=True, env=DOCKER_ENV)


def _inspect(project, contract_name, what):
    r = _forge(project, "inspect", contract_name, what, "--json")
    if r.returncode != 0:
        raise RuntimeError(f"forge inspect {what}:\n{r.stderr}{r.stdout}")
    return json.loads(r.stdout)


def prepare(workdir, sol_name, contract_name):
    """Проект Foundry с исходником; возвращает раскладку хранилища и селекторы."""
    project = os.path.join(workdir, "evm")
    for d in ("src", "test", "cases", "result"):
        os.makedirs(os.path.join(project, d), exist_ok=True)
    with open(os.path.join(project, "foundry.toml"), "w") as f:
        f.write(FOUNDRY_TOML)
    with open(os.path.join(workdir, sol_name)) as f:
        source = f.read()
    # нашему компилятору pragma не нужна, эталонному — нужна
    with open(os.path.join(project, "src", "Target.sol"), "w") as f:
        f.write("// SPDX-License-Identifier: UNLICENSED\npragma solidity ^0.8.0;\n" + source)
    r = _forge(project, "build", "--skip", "test")
    if r.returncode != 0:
        raise RuntimeError(f"эталонный solc отклонил {sol_name}:\n{r.stderr}{r.stdout}")
    layout = _inspect(project, contract_name, "storageLayout")
    selectors = _inspect(project, contract_name, "methodIdentifiers")
    variables = {}
    for item in layout["storage"]:
        size = int(layout["types"][item["type"]]["numberOfBytes"])
        variables[item["label"]] = {"slot": int(item["slot"]), "offset": item["offset"], "bytes": size}
    by_name = {sig.split("(")[0]: sel for sig, sel in selectors.items()}
    return {"project": project, "variables": variables, "selectors": by_name}


def _nslots(variables):
    return max((v["slot"] for v in variables.values()), default=-1) + 1


def _pack(variables, state):
    """Значения переменных -> слова ячеек с учётом упаковки нескольких переменных в одну."""
    words = [0] * _nslots(variables)
    for name, v in variables.items():
        mask = (1 << (8 * v["bytes"])) - 1
        words[v["slot"]] |= (state.get(name, 0) & mask) << (8 * v["offset"])
    return words


def _unpack(variables, words):
    return {name: (words[v["slot"]] >> (8 * v["offset"])) & ((1 << (8 * v["bytes"])) - 1)
            for name, v in variables.items()}


def run(evm, contract, cases):
    """Прогон случаев в EVM. Результат на случай:
    {"ok": bool, "ret": int|None, "state": {...}|None, "revert": строка с данными отката}."""
    project, variables = evm["project"], evm["variables"]
    nslots = _nslots(variables)
    by_fn = {}
    for i, c in enumerate(cases):
        by_fn.setdefault(c.fn, []).append(i)

    runs = []
    for fn in contract["functions"]:
        ids = by_fn.get(fn["name"], [])
        blob = b""
        for i in ids:
            c = cases[i]
            for w in [c.sender] + _pack(variables, c.state) + c.args:
                blob += w.to_bytes(32, "big")
        with open(os.path.join(project, "cases", fn["name"] + ".bin"), "wb") as f:
            f.write(blob)
        out = os.path.join(project, "result", fn["name"] + ".txt")
        if os.path.exists(out):
            os.remove(out)
        # отдельная тестовая функция на каждую функцию контракта: у каждой своя память
        runs.append(f'    function test_diff_{fn["name"]}() public {{\n'
                    f'        _run(0x{evm["selectors"][fn["name"]]}, {len(fn["params"])}, '
                    f'"cases/{fn["name"]}.bin", "result/{fn["name"]}.txt");\n    }}')

    test = (TEST_TEMPLATE.replace("__NSLOTS__", str(nslots))
            .replace("__CONTRACT__", contract["name"]).replace("__RUNS__", "\n".join(runs)))
    with open(os.path.join(project, "test", "Diff.t.sol"), "w") as f:
        f.write(test)
    r = _forge(project, "test", "--match-test", "test_diff_")
    if r.returncode != 0:
        raise RuntimeError(f"forge test:\n{r.stdout[-3000:]}{r.stderr[-2000:]}")

    results = [None] * len(cases)
    for fn in contract["functions"]:
        ids = by_fn.get(fn["name"], [])
        path = os.path.join(project, "result", fn["name"] + ".txt")
        lines = open(path).read().splitlines() if ids else []
        if len(lines) != len(ids):
            raise RuntimeError(f"{fn['name']}: ожидалось {len(ids)} результатов, получено {len(lines)}")
        for i, line in zip(ids, lines):
            parts = line.split()
            ok, data = parts[0] == "1", parts[1]
            if not ok:
                results[i] = {"ok": False, "ret": None, "state": None, "revert": data}
                continue
            words = [int(w, 16) for w in parts[2:]]
            ret = int(data, 16) if len(data) > 2 else None
            results[i] = {"ok": True, "ret": ret, "state": _unpack(variables, words), "revert": ""}
    return results

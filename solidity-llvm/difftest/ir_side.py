"""Сторона «наш IR»: описание контракта, сборка исполнимой программы, прогон случаев."""

import os
import re
import subprocess

IMAGE = os.environ.get("DIFFTEST_IR_IMAGE", "solidity-llvm-difftest")
# эталон — solc 0.8, поэтому наш компилятор по умолчанию тоже запускается в режиме
# проверки переполнения; DIFFTEST_FLAGS="" вернёт арифметику по модулю 2^256
FLAGS = os.environ.get("DIFFTEST_FLAGS", "--checked-arith")


def _docker(workdir, command):
    """Команда в образе с компилятором и clang; рабочий каталог смонтирован в /w."""
    return subprocess.run(
        ["docker", "run", "--rm", "-i", "-u", f"{os.getuid()}:{os.getgid()}",
         "-v", f"{workdir}:/w", "-w", "/w", IMAGE, "sh", "-c", command],
        capture_output=True, text=True)


def describe(workdir, sol_name):
    """Переменные состояния и функции — из печати дерева после семантического анализа.

    Берём именно то, что решил наш компилятор (в том числе номера ячеек), а не
    разбираем исходник повторно: расхождение раскладки с solc — предмет проверки.
    """
    r = _docker(workdir, f"solidity-llvm --legacy --input {sol_name} --ast-dump")
    if r.returncode != 0:
        raise RuntimeError(f"наш компилятор отклонил {sol_name}:\n{r.stderr}{r.stdout}")
    contract = {"name": None, "state": [], "functions": []}
    for line in r.stdout.splitlines():
        if m := re.match(r"ContractDecl (\w+)", line):
            contract["name"] = m.group(1)
        elif m := re.match(r"  StateVar (\w+) : (\w+) \[slot (\d+)\]", line):
            contract["state"].append(
                {"name": m.group(1), "type": m.group(2), "slot": int(m.group(3))})
        elif m := re.match(r"  FunctionDecl (\w+)\((.*?)\)(?: returns (\w+))?$", line):
            params = [p.split()[0] for p in m.group(2).split(",") if p.strip()]
            contract["functions"].append(
                {"name": m.group(1), "params": params, "returns": m.group(3)})
    if contract["name"] is None:
        raise RuntimeError(f"не удалось разобрать печать дерева:\n{r.stdout}")
    return contract


def build(workdir, sol_name):
    """Исходник -> исполнимый модуль -> программа ./ir.bin; возвращает номера функций."""
    r = _docker(workdir,
                f"solidity-llvm --legacy {FLAGS} --input {sol_name} --emit-exec -o ir.exec.ll"
                " && clang-18 -O1 -w ir.exec.ll /opt/difftest/runtime.c -o ir.bin"
                " && ./ir.bin --list")
    if r.returncode != 0:
        raise RuntimeError(f"не удалось собрать исполнимый модуль:\n{r.stderr}{r.stdout}")
    index, nslots = {}, None
    for line in r.stdout.splitlines():
        parts = line.split()
        if parts[0] == "slots":
            nslots = int(parts[1])
        else:
            index[parts[1]] = int(parts[0])
    return index, nslots


def run(workdir, contract, index, nslots, cases):
    """Прогон всех случаев одним запуском. Результат на случай:
    {"ok": bool, "ret": int|None, "state": {имя: значение}}."""
    by_slot = {v["slot"]: v["name"] for v in contract["state"]}
    lines = []
    for c in cases:
        words = [c.sender, 0]                               # msg.value всегда 0
        words += [c.state.get(by_slot.get(s), 0) for s in range(nslots)]
        words += c.args
        lines.append(" ".join([str(index[c.fn])] + [hex(w) for w in words]))
    with open(os.path.join(workdir, "ir.cases.txt"), "w") as f:
        f.write("\n".join(lines) + "\n")
    r = _docker(workdir, "./ir.bin < ir.cases.txt")
    if r.returncode != 0:
        raise RuntimeError(f"программа из IR завершилась с ошибкой:\n{r.stderr}")
    out = r.stdout.splitlines()
    if len(out) != len(cases):
        raise RuntimeError(f"ожидалось {len(cases)} результатов, получено {len(out)}")
    results = []
    for line in out:
        parts = line.split()
        if parts[0] == "REVERT":
            results.append({"ok": False, "ret": None, "state": None})
            continue
        ret = None if parts[1] == "-" else int(parts[1], 16)
        slots = [int(w, 16) for w in parts[2:]]
        results.append({"ok": True, "ret": ret,
                        "state": {name: slots[s] for s, name in by_slot.items()}})
    return results

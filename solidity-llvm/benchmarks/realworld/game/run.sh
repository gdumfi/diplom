#!/usr/bin/env bash
#
# run.sh — инцидент Game (Ethereum, 11.02.2024) через весь конвейер:
#   адрес → исходник → находка анализатора → подтверждение KLEE → PoC → forge test на форке.
#
# использование: ./benchmarks/realworld/game/run.sh [рабочий-каталог]
# требует: собранный solidity-llvm (или SCSA_BIN), docker, образы klee/klee:3.3,
#          ethereum/solc:0.8.23, ghcr.io/foundry-rs/foundry; RPC архивного узла в RPC_URL.
# ключ Etherscan не нужен: без него исходник берётся с Sourcify.

set -u -o pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
SCSA="${SCSA_BIN:-$REPO_ROOT/build/src/solidity-llvm}"
KLEE_IMG="${KLEE_IMAGE:-klee/klee:3.3}"
FOUNDRY_IMG="${FOUNDRY_IMAGE:-ghcr.io/foundry-rs/foundry:latest}"
RPC_URL="${RPC_URL:-https://eth.drpc.org}"
KLEE_MAXTIME="${KLEE_MAXTIME:-300s}"

ADDRESS=0x52d69c67536f55EfEfe02941868e5e762538dBD6   # жертва
CHAIN=1
FUNCTION=makeBid          # функция из находки (шаг 1 показывает все три)
FORK_BLOCK=19213946       # блок перед транзакцией атаки

[ -x "$SCSA" ] || { echo "error: собери solidity-llvm или задай SCSA_BIN" >&2; exit 2; }
WORK="${1:-$(mktemp -d)}"
mkdir -p "$WORK/klee" "$WORK/forge/test" "$WORK/forge/src"
chmod -R a+rwX "$WORK"
echo "рабочий каталог: $WORK"

echo; echo "== [1/5] адрес → исходник → анализ =="
"$SCSA" --address "$ADDRESS" --chain "$CHAIN" --audit 2>&1 | tee "$WORK/audit.txt"
grep -q "\[HIGH\] reentrancy — функция '$FUNCTION'" "$WORK/audit.txt" ||
    { echo "error: находки HIGH reentrancy в $FUNCTION нет" >&2; exit 1; }

echo; echo "== [2/5] понижение в модуль KLEE (слот-эффект берётся из находки) =="
"$SCSA" --address "$ADDRESS" --chain "$CHAIN" --emit-klee --klee-entry "$FUNCTION" \
    -o "$WORK/klee/m.ll" 2>/dev/null
[ -s "$WORK/klee/m.ll" ] || { echo "error: модуль KLEE не получен" >&2; exit 1; }
echo "модуль: $WORK/klee/m.ll ($(grep -c 'klee_make_symbolic(' "$WORK/klee/m.ll") символьных объектов)"

echo; echo "== [3/5] KLEE: достижим ли путь, где выплачено больше, чем лежало и внесено =="
docker run --rm -v "$WORK/klee":/work -w /work "$KLEE_IMG" bash -c "
    llvm-as m.ll -o m.bc &&
    klee --output-dir=/work/out --max-time=$KLEE_MAXTIME --exit-on-error-type=Assert m.bc 2>&1 |
        grep -E 'KLEE: (ERROR|done)|HaltTimer'
    for e in out/*.reentrancy; do
        [ -f \"\$e\" ] && ktest-tool \"\${e%.reentrancy}.ktest\" > witness.txt
    done" | tee "$WORK/klee.txt"
grep -q 'ERROR.*reentrancy' "$WORK/klee.txt" ||
    { echo "РЕЗУЛЬТАТ: KLEE путь кражи не нашёл — PoC не генерируем" >&2; exit 1; }
# контрпример: значения ячеек и msg.value, при которых оракул нарушен
python3 - "$WORK/klee/witness.txt" "$WORK/audit.txt" "$FUNCTION" <<'PY'
import re, sys
text = open(sys.argv[1]).read()
slot = re.search(r"функция '%s'.*?\n.*?слот (\d+)" % sys.argv[3], open(sys.argv[2]).read()).group(1)
vals = dict(re.findall(r"name: '(\w+)'\n.*\n.*\n.*hex : 0x([0-9a-f]+)", text))
le = lambda h: int.from_bytes(bytes.fromhex(h), "little")
print("контрпример KLEE: storage[%s] = %d wei, msg.value = %d wei" %
      (slot, le(vals["storage" + slot]), le(vals["msg_value"])))
PY

echo; echo "== [4/5] генерация PoC для форка =="
( cd "$WORK/forge/test" && "$SCSA" --address "$ADDRESS" --chain "$CHAIN" --poc \
    --poc-function "$FUNCTION" --klee-confirmed --victim "$ADDRESS" \
    --fork-block "$FORK_BLOCK" 2>&1 | grep 'PoC записан' )
POC="$WORK/forge/test/GameReentrancyPoC.t.sol"
[ -s "$POC" ] || { echo "error: PoC не сгенерирован" >&2; exit 1; }

echo; echo "== [5/5] forge test на форке основной сети, блок $FORK_BLOCK =="
printf '[profile.default]\nsrc = "src"\ntest = "test"\nlibs = ["lib"]\n' > "$WORK/forge/foundry.toml"
chmod -R a+rwX "$WORK/forge"
docker run --rm -e RPC_URL="$RPC_URL" -v "$WORK/forge":/w -w /w --entrypoint sh "$FOUNDRY_IMG" -c '
    [ -d lib/forge-std ] || forge install foundry-rs/forge-std --no-git >/dev/null 2>&1
    forge test --match-contract GameReentrancyForkTest -vv 2>&1' | tee "$WORK/forge.txt"
grep -q '\[PASS\] test_ReentrancyDrainsVictim' "$WORK/forge.txt" ||
    { echo "РЕЗУЛЬТАТ: тест на форке не прошёл" >&2; exit 1; }
echo; echo "РЕЗУЛЬТАТ: конвейер пройден — находка подтверждена KLEE и воспроизведена на форке."

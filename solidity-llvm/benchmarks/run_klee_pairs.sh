#!/usr/bin/env bash
#
# run_klee_pairs.sh — парный корпус klee_pairs: безопасные контракты и их уязвимые
# двойники. Для каждого файла сравниваются с истиной (метка `// truth:`, проверена
# исполнением — klee_pairs/run_truth.sh) три вердикта:
#   анализатор  — есть ли HIGH reentrancy во входной функции (`// entry:`);
#   KLEE        — находит ли символьное исполнение путь кражи при ПРИНУДИТЕЛЬНОМ
#                 запуске на этой функции, независимо от анализатора;
#   конвейер    — анализатор И KLEE (так инструмент работает штатно).
#
# использование: ./benchmarks/run_klee_pairs.sh [рабочий-каталог]
# требует: собранный solidity-llvm (или SCSA_BIN), docker, образ klee/klee:3.3.

set -u -o pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
SCSA="${SCSA_BIN:-$REPO_ROOT/build/src/solidity-llvm}"
KLEE_IMG="${KLEE_IMAGE:-klee/klee:3.3}"
MAXTIME="${KLEE_MAXTIME:-60s}"
DIR="$SCRIPT_DIR/klee_pairs"
[ -x "$SCSA" ] || { echo "error: собери solidity-llvm или задай SCSA_BIN" >&2; exit 2; }
WORK="${1:-$(mktemp -d)}"; mkdir -p "$WORK"; chmod a+rwX "$WORK"

# 1. анализатор и понижение
: > "$WORK/static.txt"
for f in "$DIR"/*.sol; do
    n="$(basename "$f" .sol)"
    entry="$(sed -n 's#^// entry: *##p' "$f" | head -1)"
    aud="$("$SCSA" --input "$f" --audit 2>/dev/null || true)"
    if echo "$aud" | grep -q "\[HIGH\] reentrancy — функция '$entry'"; then st=HIGH; else st=-; fi
    echo "$n $st" >> "$WORK/static.txt"
    "$SCSA" --input "$f" --emit-klee --klee-entry "$entry" -o "$WORK/$n.ll" 2>/dev/null ||
        echo "  понижение не удалось: $n" >&2
done

# 2. KLEE одним проходом
docker run --rm -v "$WORK":/work -w /work "$KLEE_IMG" bash -c '
    for f in *.ll; do n=${f%.ll}
        llvm-as $f -o $n.bc 2>/dev/null || { echo "$n ERR"; continue; }
        out=$(klee --output-dir=/work/out.$n.$$ --max-time='"$MAXTIME"' --exit-on-error-type=Assert $n.bc 2>&1)
        if   echo "$out" | grep -q "ERROR.*reentrancy"; then echo "$n CONFIRMED"
        elif echo "$out" | grep -q "HaltTimer";         then echo "$n TIMEOUT"
        else echo "$n clean"; fi
    done' > "$WORK/klee.txt"

# выравнивание столбцов, если есть column; иначе строки с табуляцией как есть
table() { if command -v column >/dev/null 2>&1; then column -t -s "$(printf '\t')"; else cat; fi; }

# 3. таблица и сводка (FP — ложное срабатывание на безопасном, FN — пропуск уязвимого)
s_fp=0; s_fn=0; k_fp=0; k_fn=0; p_fp=0; p_fn=0; nsafe=0; nvuln=0
{
printf "файл\tистина\tанализатор\tKLEE\tконвейер\tпредел модели\n"
for f in "$DIR"/*.sol; do
    n="$(basename "$f" .sol)"
    truth="$(sed -n 's#^// truth: *##p' "$f" | head -1)"
    trap="$(sed -n 's#^// trap: *##p' "$f" | head -1)"
    st="$(awk -v n="$n" '$1==n{print $2}' "$WORK/static.txt")"
    kl="$(awk -v n="$n" '$1==n{print $2}' "$WORK/klee.txt")"; kl="${kl:-ERR}"
    if [ "$st" = HIGH ] && [ "$kl" = CONFIRMED ]; then pipe=CONFIRMED; else pipe=-; fi
    mark() { # $1 = сработал ли вердикт (1/0) → пометка ошибки относительно истины
        if [ "$truth" = safe ] && [ "$1" = 1 ]; then echo " (FP)"; fi
        if [ "$truth" = vuln ] && [ "$1" = 0 ]; then echo " (FN)"; fi; }
    sh=$([ "$st" = HIGH ] && echo 1 || echo 0); kh=$([ "$kl" = CONFIRMED ] && echo 1 || echo 0)
    ph=$([ "$pipe" = CONFIRMED ] && echo 1 || echo 0)
    if [ "$truth" = safe ]; then nsafe=$((nsafe+1)); s_fp=$((s_fp+sh)); k_fp=$((k_fp+kh)); p_fp=$((p_fp+ph))
    else nvuln=$((nvuln+1)); s_fn=$((s_fn+1-sh)); k_fn=$((k_fn+1-kh)); p_fn=$((p_fn+1-ph)); fi
    printf "%s\t%s\t%s\t%s\t%s\t%s\n" "$n" "$truth" "$st$(mark $sh)" "$kl$(mark $kh)" "$pipe$(mark $ph)" "${trap:--}"
    echo "$nsafe $nvuln $s_fp $s_fn $k_fp $k_fn $p_fp $p_fn" > "$WORK/counts.txt"
done
} | table
read -r nsafe nvuln s_fp s_fn k_fp k_fn p_fp p_fn < "$WORK/counts.txt"
echo
echo "безопасных: $nsafe, уязвимых: $nvuln"
{
printf "\tложных на безопасных\tпропущено уязвимых\n"
printf "анализатор\t%s из %s\t%s из %s\n" "$s_fp" "$nsafe" "$s_fn" "$nvuln"
printf "KLEE принудительно\t%s из %s\t%s из %s\n" "$k_fp" "$nsafe" "$k_fn" "$nvuln"
printf "конвейер (анализатор и KLEE)\t%s из %s\t%s из %s\n" "$p_fp" "$nsafe" "$p_fn" "$nvuln"
} | table

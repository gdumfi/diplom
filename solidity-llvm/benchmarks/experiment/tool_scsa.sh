#!/usr/bin/env bash
#
# tool_scsa.sh — вердикты анализатора solidity-llvm по списку файлов.
# stdin: строки manifest.sh; stdout: набор, файл, вердикт (YES|NO|ERR), секунды, примечание.
# Вердикт YES — есть находка reentrancy важности HIGH или MEDIUM (LOW означает, что
# защита распознана). Для каждой такой находки в каталог
# $KLEE_OUT кладётся модуль для символьной проверки функции (см. tool_klee.sh).
# Файлы на Solidity 0.4/0.5 идут через рукописный фронтенд (--legacy), 0.8 — через solc.

set -u
BIN="${SCSA_BIN:-solidity-llvm}"
ROOT="${BENCH_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
KLEE_OUT="${KLEE_OUT:-}"
now() { date +%s.%N; }

while IFS=$'\t' read -r set file truth solc; do
    [ -n "$file" ] || continue
    mode=(); case "$solc" in 0.8.*) ;; *) mode=(--legacy) ;; esac
    t0=$(now)
    out="$("$BIN" --input "$ROOT/$file" "${mode[@]}" --audit 2>&1)"; rc=$?
    t1=$(now)
    secs=$(awk "BEGIN{printf \"%.2f\", $t1-$t0}")
    fns="$(echo "$out" | sed -n "s/^\[\(HIGH\|MEDIUM\)\] reentrancy — функция '\([^']*\)'.*/\2/p" | sort -u)"
    if [ -n "$fns" ]; then verdict=YES; note="$(echo $fns | tr ' ' ',')"
    elif [ "$rc" -ne 0 ] && echo "$out" | grep -qE '^error|SCSA_SKIP'; then
        verdict=ERR; note="$(echo "$out" | grep -m1 -E '^error' | cut -c1-80 | tr '\t' ' ')"
    else verdict=NO; note=-; fi
    printf '%s\t%s\t%s\t%s\t%s\n' "$set" "$file" "$verdict" "$secs" "$note"

    [ -n "$KLEE_OUT" ] && [ "$verdict" = YES ] || continue
    n="$(basename "$file" .sol)"
    for fn in $fns; do
        "$BIN" --input "$ROOT/$file" "${mode[@]}" --emit-klee --klee-entry "$fn" \
            -o "$KLEE_OUT/$set@$n@$fn.ll" 2>/dev/null || rm -f "$KLEE_OUT/$set@$n@$fn.ll"
    done
done

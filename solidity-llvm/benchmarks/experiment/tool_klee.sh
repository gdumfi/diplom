#!/usr/bin/env bash
#
# tool_klee.sh — символьная проверка модулей, подготовленных tool_scsa.sh.
# Запускается внутри образа klee/klee в каталоге с файлами набор@контракт@функция.ll.
# stdout: набор, контракт, функция, вердикт (CONFIRMED|clean|TIMEOUT|ERR), секунды.

set -u
MAXTIME="${KLEE_MAXTIME:-60s}"
HARD=$(( ${MAXTIME%s} + 60 ))
now() { date +%s.%N; }

for ll in *.ll; do
    [ -e "$ll" ] || continue
    base="${ll%.ll}"; set="${base%%@*}"; rest="${base#*@}"; n="${rest%%@*}"; fn="${rest#*@}"
    t0=$(now)
    if ! llvm-as "$ll" -o "$base.bc" 2>/dev/null; then verdict=ERR
    else
        # --max-time не прерывает уже начатый запрос к решателю, поэтому время запроса
        # ограничено отдельно, а весь запуск — командой timeout
        out="$(timeout -k 5 "$HARD" klee --output-dir="out.$base" --max-time="$MAXTIME" \
                    --max-solver-time=20s --exit-on-error-type=Assert "$base.bc" 2>&1)"; rc=$?
        if   echo "$out" | grep -q "ERROR.*reentrancy"; then verdict=CONFIRMED
        elif [ "$rc" -ge 124 ] || echo "$out" | grep -q "HaltTimer"; then verdict=TIMEOUT
        else verdict=clean; fi
    fi
    t1=$(now)
    printf '%s\t%s\t%s\t%s\t%s\n' "$set" "$n" "$fn" "$verdict" \
        "$(awk "BEGIN{printf \"%.2f\", $t1-$t0}")"
done

#!/usr/bin/env bash
#
# tool_mythril.sh — вердикты Mythril по списку файлов (внутри образа mythril/myth).
# stdin: строки manifest.sh; stdout: набор, файл, вердикт (YES|NO|ERR), секунды, примечание.
# Mythril анализирует один контракт за запуск, поэтому перебираются все контракты файла,
# время суммируется. Вердикт YES — есть замечание SWC-107 «State access after external
# call». Более слабое замечание SWC-107 «External Call To User-Supplied Address» пишется
# в примечание как weak: оно срабатывает на любой вызов адреса, заданного пользователем.

set -u
ROOT="${BENCH_ROOT:-/bench}"
TIMEOUT="${MYTH_TIMEOUT:-60}"
now() { date +%s.%N; }

while IFS=$'\t' read -r set file truth solc; do
    [ -n "$file" ] || continue
    strong=0; weak=0; ok=0; err=""
    t0=$(now)
    for c in $(sed -n 's/^ *contract  *\([A-Za-z_0-9]*\).*/\1/p' "$ROOT/$file"); do
        json="$(myth analyze "$ROOT/$file:$c" --solv "$solc" -o json \
                    --execution-timeout "$TIMEOUT" 2>/dev/null | tail -1)"
        r="$(printf '%s' "$json" | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
except Exception:
    print("E нет вывода"); sys.exit()
if not d.get("success"):
    print("E " + str(d.get("error"))[:60].replace("\n", " ").replace("\t", " ")); sys.exit()
t = [i.get("title", "") for i in d.get("issues", []) if str(i.get("swc-id")) == "107"]
print("S" if any("State access" in x for x in t) else ("W" if t else "N"))')"
        case "$r" in
            S) strong=1; ok=1 ;; W) weak=1; ok=1 ;; N) ok=1 ;; *) err="${r#E }" ;;
        esac
    done
    t1=$(now)
    if [ "$strong" = 1 ]; then verdict=YES; note=-
    elif [ "$ok" = 1 ]; then verdict=NO; note=$([ "$weak" = 1 ] && echo weak || echo -)
    else verdict=ERR; note="${err:-нет контрактов}"; fi
    printf '%s\t%s\t%s\t%s\t%s\n' "$set" "$file" "$verdict" \
        "$(awk "BEGIN{printf \"%.2f\", $t1-$t0}")" "$note"
done

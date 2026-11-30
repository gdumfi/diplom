#!/usr/bin/env bash
#
# tool_slither.sh — вердикты Slither по списку файлов (внутри образа Dockerfile.slither).
# stdin: строки manifest.sh; stdout: набор, файл, вердикт (YES|NO|ERR), секунды, примечание.
# Вердикт YES — сработал детектор reentrancy-eth или reentrancy-no-eth (влияние High и
# Medium). Информационные reentrancy-benign, reentrancy-events и reentrancy-unlimited-gas
# не засчитываются: они не означают кражу средств. Версия solc берётся из списка.

set -u
ROOT="${BENCH_ROOT:-/bench}"
now() { date +%s.%N; }

while IFS=$'\t' read -r set file truth solc; do
    [ -n "$file" ] || continue
    t0=$(now)
    json="$(SOLC_VERSION="$solc" slither "$ROOT/$file" --json - 2>/dev/null)"
    t1=$(now)
    res="$(printf '%s' "$json" | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
except Exception:
    print("ERR\tнет вывода"); sys.exit()
if not d.get("success"):
    print("ERR\t" + str(d.get("error"))[:80].replace("\n", " ").replace("\t", " ")); sys.exit()
hits = sorted({x["check"] for x in d["results"].get("detectors", [])
               if x["check"] in ("reentrancy-eth", "reentrancy-no-eth")})
print(("YES\t" + ",".join(hits)) if hits else "NO\t-")')"
    printf '%s\t%s\t%s\t%s\t%s\n' "$set" "$file" "${res%%$'\t'*}" \
        "$(awk "BEGIN{printf \"%.2f\", $t1-$t0}")" "${res#*$'\t'}"
done

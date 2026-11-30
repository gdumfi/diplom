#!/usr/bin/env bash
#
# realworld.sh — какая доля настоящих контрактов проходит через транслятор.
# Берётся список адресов основной сети Ethereum (realworld_addresses.txt: контракты,
# исходный код которых был подтверждён в Sourcify последними на момент составления
# списка), каждый адрес обрабатывается командой --address ... --audit.
#
# использование: ./benchmarks/experiment/realworld.sh [каталог-результатов]
# Если списка нет, он составляется заново: REALWORLD_N последних адресов (по умолчанию 100).
#
# Исходы: OK — контракт переведён в IR и проанализирован; C — версия языка ниже 0.8
# (вне поддерживаемого подмножества); A0 — исходный код не получен; A1–A3 — ошибка
# компилятора solc; B1 — ошибка понижения в IR; TIMEOUT, CRASH — зависание и аварийный выход.

set -eu -o pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT="${1:-$HERE/results}"
LIST="$HERE/realworld_addresses.txt"
IMG="${FETCH_IMAGE:-solidity-llvm-fetch}"
SOCK=/var/run/docker.sock
mkdir -p "$OUT/raw"; OUT="$(cd "$OUT" && pwd)"

if [ ! -s "$LIST" ]; then
    curl -fsS "https://sourcify.dev/server/v2/contracts/1?limit=${REALWORLD_N:-100}&sort=desc" |
        grep -oE '"address":"0x[0-9a-fA-F]{40}"' | cut -d'"' -f4 > "$LIST"
fi
docker image inspect "$IMG" >/dev/null 2>&1 ||
    docker build -q -t "$IMG" -f "$HERE/Dockerfile.fetch" "$HERE" >/dev/null

docker run --rm -i -v "$SOCK:$SOCK" -v "$(command -v docker):/usr/bin/docker:ro" \
    --group-add "$(stat -c %g "$SOCK")" -e DOCKER_CONFIG=/tmp/dockercfg \
    -e LIMIT="${REALWORLD_TIMEOUT:-180}" "$IMG" bash -c '
    while read -r addr; do
        [ -n "$addr" ] || continue
        t0=$(date +%s.%N)
        out="$(timeout "$LIMIT" solidity-llvm --address "$addr" --audit 2>/tmp/err </dev/null)"; rc=$?
        secs=$(awk "BEGIN{printf \"%.1f\", $(date +%s.%N)-$t0}")
        skip="$(grep -m1 -oE "SCSA_SKIP:[A-Z0-9]+ .*" /tmp/err | cut -d: -f2- || true)"
        if   [ -n "$skip" ];    then res="${skip%% *}"; detail="$(echo "${skip#* }" | cut -c1-60)"
        elif [ "$rc" = 124 ];   then res=TIMEOUT; detail=-
        elif [ "$rc" -gt 2 ];   then res=CRASH; detail="код $rc"
        elif [ "$rc" = 1 ];     then res=ERR; detail="$(head -1 /tmp/err | cut -c1-60)"
        else res=OK; detail=-; fi
        n() { echo "$out" | grep -c "^\[$1\]" || true; }
        printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\n" "$addr" "$res" "$detail" "$secs" \
            "$(n HIGH)" "$(n MEDIUM)" "$(n LOW)"
    done' < "$LIST" > "$OUT/raw/realworld.tsv"

{
total=$(wc -l < "$OUT/raw/realworld.tsv")
echo "# Обработка настоящих контрактов"
echo
echo "Адресов: $total (основная сеть Ethereum, список realworld_addresses.txt)."
echo
echo "| Исход | Контрактов | Доля |"
echo "|---|---|---|"
cut -f2 "$OUT/raw/realworld.tsv" | sort | uniq -c | sort -rn |
    awk -v t="$total" '{printf "| %s | %d | %.0f %% |\n", $2, $1, 100*$1/t}'
echo
awk -F'\t' '$2!="C" && $2!="A0"{n++; if($2=="OK") ok++}
    END{printf "Среди контрактов на Solidity 0.8 с полученным исходным кодом обработано %d из %d.\n", ok, n}' \
    "$OUT/raw/realworld.tsv"
echo
awk -F'\t' '$2=="OK"{n++; if($5>0) h++; if($5+$6>0) hm++; print $4}
    END{printf "С находками HIGH: %d из %d обработанных, HIGH или MEDIUM: %d.\n", h, n, hm > "/dev/stderr"}' \
    "$OUT/raw/realworld.tsv" 2>&1 >/tmp/rw_times.$$ || true
sort -n /tmp/rw_times.$$ | awk '{a[NR]=$1} END{if(NR) printf "Время на обработанный контракт: медиана %.1f с, максимум %.1f с.\n", a[int((NR+1)/2)], a[NR]}'
rm -f /tmp/rw_times.$$
} > "$OUT/realworld.md"
cat "$OUT/realworld.md"

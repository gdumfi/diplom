#!/usr/bin/env bash
#
# run.sh — сравнительный эксперимент одной командой: solidity-llvm (анализатор и
# анализатор с проверкой KLEE), Slither и Mythril на одних и тех же файлах (manifest.sh).
#
# использование: ./benchmarks/experiment/run.sh [каталог-результатов]
# требует только docker. Образы: solidity-llvm (docker build -t solidity-llvm . в корне
# проекта), klee/klee:3.3, ethereum/solc:0.8.19; образы Slither и Mythril собираются
# здесь же из Dockerfile.slither и Dockerfile.mythril. Инструменты можно выбрать: TOOLS="scsa slither",
# наборы — тоже: ONLY="pairs|holdout".
#
# Результат: raw/*.tsv (вердикт и время по каждому файлу) и summary.md (таблицы).

set -eu -o pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BENCH="$(cd "$HERE/.." && pwd)"
OUT="${1:-$HERE/results}"
TOOLS="${TOOLS:-scsa klee slither mythril}"
SCSA_IMG="${SCSA_IMAGE:-solidity-llvm}"
KLEE_IMG="${KLEE_IMAGE:-klee/klee:3.3}"
MYTH_IMG="${MYTH_IMAGE:-solidity-llvm-mythril}"
SLITHER_IMG="${SLITHER_IMAGE:-solidity-llvm-slither}"
SOCK=/var/run/docker.sock

mkdir -p "$OUT/raw" "$OUT/klee"; chmod a+rwX "$OUT" "$OUT/raw" "$OUT/klee"
OUT="$(cd "$OUT" && pwd)"
"$HERE/manifest.sh" | grep -E "^(${ONLY:-.*})	" > "$OUT/manifest.tsv"
echo "файлов в эксперименте: $(wc -l < "$OUT/manifest.tsv")"
has() { case " $TOOLS " in *" $1 "*) return 0 ;; *) return 1 ;; esac; }

if has scsa; then
    echo "== solidity-llvm: анализатор =="
    # анализатор вызывает solc через docker, поэтому в контейнер передаются сокет и клиент
    docker run --rm -i -v "$SOCK:$SOCK" -v "$(command -v docker):/usr/bin/docker:ro" \
        --group-add "$(stat -c %g "$SOCK")" -e DOCKER_CONFIG=/tmp/dockercfg \
        -v "$BENCH:/bench:ro" -v "$OUT/klee:/klee" -e BENCH_ROOT=/bench -e KLEE_OUT=/klee \
        --entrypoint bash "$SCSA_IMG" /bench/experiment/tool_scsa.sh \
        < "$OUT/manifest.tsv" > "$OUT/raw/scsa.tsv"
fi

if has klee; then
    echo "== solidity-llvm: проверка находок в KLEE =="
    docker run --rm -v "$OUT/klee:/work" -w /work -v "$HERE:/exp:ro" \
        -e KLEE_MAXTIME="${KLEE_MAXTIME:-60s}" "$KLEE_IMG" bash /exp/tool_klee.sh \
        > "$OUT/raw/klee.tsv"
fi

if has slither; then
    echo "== Slither =="
    docker image inspect "$SLITHER_IMG" >/dev/null 2>&1 ||
        docker build -q -t "$SLITHER_IMG" -f "$HERE/Dockerfile.slither" "$HERE" >/dev/null
    docker run --rm -i -v "$BENCH:/bench:ro" "$SLITHER_IMG" bash /bench/experiment/tool_slither.sh \
        < "$OUT/manifest.tsv" > "$OUT/raw/slither.tsv"
fi

if has mythril; then
    echo "== Mythril =="
    docker image inspect "$MYTH_IMG" >/dev/null 2>&1 ||
        docker build -q -t "$MYTH_IMG" -f "$HERE/Dockerfile.mythril" "$HERE" >/dev/null
    docker run --rm -i --network none -v "$BENCH:/bench:ro" -e MYTH_TIMEOUT="${MYTH_TIMEOUT:-60}" \
        --entrypoint bash "$MYTH_IMG" /bench/experiment/tool_mythril.sh \
        < "$OUT/manifest.tsv" > "$OUT/raw/mythril.tsv"
fi

if [ -f "$HERE/summarize.py" ]; then
    docker run --rm -v "$OUT:/out" -v "$HERE:/exp:ro" python:3.12-slim \
        python3 /exp/summarize.py /out > "$OUT/summary.md"
    cat "$OUT/summary.md"
fi

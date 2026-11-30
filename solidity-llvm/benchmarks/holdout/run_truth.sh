#!/usr/bin/env bash
# проверка меток truth отложенного набора исполнением в EVM (Foundry в docker)
# использование: run_truth.sh <рабочий каталог>
set -eu
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IMG="${FOUNDRY_IMAGE:-ghcr.io/foundry-rs/foundry:latest}"
WORK="${1:?укажи рабочий каталог первым аргументом}"
mkdir -p "$WORK/src" "$WORK/test"
WORK="$(cd "$WORK" && pwd)"
cp "$DIR"/*.sol "$WORK/"
cp "$DIR/truth/HoldoutTruth.t.sol" "$WORK/test/"
printf '[profile.default]\nsrc = "."\ntest = "test"\nlibs = ["lib"]\n' > "$WORK/foundry.toml"
chmod -R a+rwX "$WORK" 2>/dev/null || true
docker run --rm -v "$WORK":/w -w /w --entrypoint sh "$IMG" -c '
    [ -d lib/forge-std ] || forge install foundry-rs/forge-std --no-git >/dev/null 2>&1
    forge test --match-contract HoldoutTruth 2>&1' | grep -E "PASS|FAIL|Suite result|Ran |Error|error|-->" || true

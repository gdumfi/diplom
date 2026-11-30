#!/usr/bin/env bash
# проверка меток truth корпуса исполнением в EVM (Foundry в docker)
set -eu
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IMG="${FOUNDRY_IMAGE:-ghcr.io/foundry-rs/foundry:latest}"
WORK="${1:-$(mktemp -d)}"
mkdir -p "$WORK/src" "$WORK/test"
cp "$DIR"/*.sol "$WORK/"
cp "$DIR/truth/GroundTruth.t.sol" "$WORK/test/"
printf '[profile.default]\nsrc = "."\ntest = "test"\nlibs = ["lib"]\n' > "$WORK/foundry.toml"
chmod -R a+rwX "$WORK" 2>/dev/null || true
docker run --rm -v "$WORK":/w -w /w --entrypoint sh "$IMG" -c '
    [ -d lib/forge-std ] || forge install foundry-rs/forge-std --no-git >/dev/null 2>&1
    forge test --match-contract GroundTruth 2>&1' | grep -E "PASS|FAIL|Suite result|Error|error" 

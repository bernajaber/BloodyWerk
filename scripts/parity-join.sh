#!/bin/bash
# Join the records that the jobs of one workflow run left in build/evidence and
# compare every platform with the baseline. A missing or repeated test shard,
# an incomplete reference file or a lost pair fails this script.
set -euo pipefail
cd "$(dirname "$0")/.."
revision=$(git rev-parse --verify HEAD)
./scripts/bootstrap.sh
export PATH="$PWD/.local/toolchain:$PATH"
blood pkg fetch
blood --frozen build pairwerk.main --dev -o build/pairwerk
blood --frozen build parityreport.main --dev -o build/parityreport
./scripts/ci-shards.sh files $(./scripts/ci-shards.sh all) > build/test-files
mkdir -p build/parity
failed=0
lost=0
for platform in macos linux; do
    if [ -e "build/parity/$platform" ]; then echo "Move the old build/parity/$platform aside first." >&2; exit 1; fi
    build/pairwerk join "$platform" "$revision" "build/evidence/$platform" build/test-files "build/parity/$platform" || failed=1
    if [ ! -s "build/parity/$platform/results.tsv" ]; then lost=1; continue; fi
    build/parityreport --platform "$platform" --revision "$revision" --evidence "build/parity/$platform/results.tsv" \
        --out "build/parity/$platform" --baseline parity/baseline.tsv || failed=1
done
if [ "$lost" != 0 ]; then echo 'A platform has no complete record. See the message above.' >&2; exit 1; fi
platforms=(macos linux)
require_windows=${BW_REQUIRE_WINDOWS:-0}
if [ -s build/parity/windows/results.tsv ]; then
    platforms+=(windows)
elif [ "$require_windows" = 1 ]; then
    echo 'No Windows result. See the Windows protocol job for the failure.'
else
    echo 'Windows omitted; macOS and Linux baseline checks completed above (Windows baseline rows preserved).'
fi
build/pairwerk combine build/parity "${platforms[@]}"
if [ -s build/parity/windows/results.tsv ] || [ "$require_windows" = 1 ]; then
    build/parityreport --platform all --revision "$revision" --evidence build/parity/results.tsv \
        --out build/parity --baseline parity/baseline.tsv || failed=1
else
    build/parityreport --platform all --revision "$revision" --evidence build/parity/results.tsv \
        --out build/parity || failed=1
fi
exit "$failed"

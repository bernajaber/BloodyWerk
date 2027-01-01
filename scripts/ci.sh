#!/bin/sh
# Local runs execute every phase. Hosted jobs can reuse the release build
# from the same workflow run, checkout and architecture.
set -eu
umask 022
cd "$(dirname "$0")/.."
phase=${1:-all}
[ "$#" -eq 0 ] || shift
part=
if [ "$phase" = test ]; then
    # Before the build ends: only the tests that start no release program.
    if [ "${1:-}" = --early ]; then part=early; shift; fi
elif [ "$phase" = build ]; then
    case "${1:-}" in cli|app) part=$1; shift ;; esac
fi
case "$phase" in
    all|build|ui|package|parity|reference|check|inventory)
        [ "$#" -eq 0 ] || { echo 'Only test and shard accept shard names.' >&2; exit 2; } ;;
    test) [ -z "$part" ] || [ "$#" -gt 0 ] || { echo 'Name the shards to run.' >&2; exit 2; } ;;
    shard) [ "$#" -gt 0 ] || { echo 'Name the shards to run.' >&2; exit 2; } ;;
    *) echo 'Expected all, build, test, ui, package, parity, reference, check, inventory or shard.' >&2; exit 2 ;;
esac
# Shard names contain no spaces. See scripts/ci-shards.sh.
shards=$*
./scripts/bootstrap.sh
export PATH="$PWD/.local/toolchain:$PATH"
unset BLOODYWERK_BUILD_MODE
# check and lint generate no code and need no C compiler or renderer.
if [ "$(uname -s)" = Linux ] && [ "$phase" != check ]; then
    ./scripts/linux/setup.sh
    export BLOOD_CC="$PWD/.local/linux-wgpu/bin/clang"
    # Blood reuses objects only after it verifies clang's default config files
    # with a bare `clang -v`. The driver above always adds linker options, so
    # that call tries to link and fails. Without config files there is nothing
    # to verify, and the compiled objects stay reusable.
    export CLANG_NO_DEFAULT_CONFIG=1
fi
blood pkg fetch
queued_blood() { ./scripts/build-queue.sh blood --frozen "$@"; }
check_tree() {
    git diff --exit-code -- package.lock workspace.blood
    if [ -n "${GITHUB_SHA:-}" ]; then test "$(git rev-parse HEAD)" = "$GITHUB_SHA"; fi
}
check_tree
if [ "$phase" = inventory ]; then
    ./scripts/ci-shards-test.sh
    ./scripts/parity.sh verify
    # A call that Windows lacks fails only when code for Windows is generated.
    # This finds it in a pull request, without a Windows machine or a linker.
    mkdir -p build
    windows=$(mktemp -d "$PWD/build/windows.XXXXXXXX")
    queued_blood build werkcli.main --dev --emit ir --target x86_64-pc-windows-msvc -o "$windows/werk"
    rm -rf -- "$windows"
    check_tree
    exit 0
fi
if [ "$phase" = all ] || [ "$phase" = check ]; then
    queued_blood check
    queued_blood lint
    if [ "$phase" = check ]; then
        check_tree
        exit 0
    fi
fi
if [ "$phase" = all ] || [ "$phase" = build ]; then
    if [ "$part" = cli ]; then
        ./scripts/build.sh cli
    else
        if [ "$part" = app ]; then
            ./scripts/build.sh app
            ./scripts/build.sh server
            ./scripts/build.sh web
        else
            ./scripts/build.sh all
        fi
        queued_blood build desktop.verify.main -o build/bin/verify-desktop
        queued_blood build checkwerk.main -o build/bin/checkwerk
    fi
    if [ "$phase" = build ]; then
        ./scripts/ci-artifact.sh save ${part:-cli app}
        check_tree
        exit 0
    fi
elif [ "$phase" != shard ] && [ "$phase" != reference ] && [ "$part" != early ]; then
    # Most macOS tests need and download only the cli part.
    if [ "$phase" = test ] && [ ! -d build/transfer/app ]; then ./scripts/ci-artifact.sh restore cli
    else ./scripts/ci-artifact.sh restore cli app; fi
fi

mkdir -p build
tmp=$(mktemp -d "$PWD/build/ci.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
mkdir "$tmp/project" "$tmp/home"
export BLOOD_NO_VERDICT_CACHE=1
export BLOODYWERK_HOME="$tmp/state"
# Some tests run the code of mods and need this exact Node.js. The GitHub Linux
# machines have it in their tool cache. Nothing is downloaded here.
find_test_node() {
    version=v24.22.3
    for program in "${BLOODYWERK_TEST_NODE:-}" "${RUNNER_TOOL_CACHE:-/nonexistent}/node/24.22.3"/*/bin/node "$(command -v node || true)"; do
        if [ -x "$program" ] && [ "$("$program" --version 2>/dev/null)" = "$version" ]; then
            export BLOODYWERK_TEST_NODE="$program"
            return
        fi
    done
    unset BLOODYWERK_TEST_NODE
}
# A skipped test looks green, so say how many of them really started Node.js.
report_test_node() {
    if ! git grep -q -F 'test_node()?' -- '*_tests.blood'; then
        echo 'No test that runs the code of mods was found. Correct report_test_node in scripts/ci.sh.' >&2
        return 1
    fi
    wanted=$(git grep -h -F 'test_node()?' -- "$@" | wc -l | tr -d ' ')
    [ "$wanted" -gt 0 ] || return 0
    started=$(find "$BLOODYWERK_TEST_NODE_RUNS" -type f | wc -l | tr -d ' ')
    echo "Tests that run the code of mods with Node.js $version: $started of $wanted started it."
    if [ "$started" -lt "$wanted" ] && [ "${GITHUB_ACTIONS:-}" = true ]; then
        echo "::warning::Only $started of $wanted tests that run the code of mods started Node.js $version."
    fi
}
run_tests() {
    find_test_node
    export BLOODYWERK_TEST_NODE_RUNS="$tmp/node-runs"
    mkdir "$BLOODYWERK_TEST_NODE_RUNS"
    if [ -z "$shards" ]; then
        failed=0
        ./scripts/build-queue.sh ./scripts/test-native.sh --all-reaching --timeout 180 --slowest 10 || failed=1
        report_test_node '*_tests.blood' || failed=1
        return "$failed"
    fi
    : > "$tmp/all-files"
    # Shards joined by a plus sign share one compiler run. Repository paths
    # contain no spaces.
    if [ -n "${BW_TEST_RECORD:-}" ]; then queued_blood build pairwerk.main --dev -o "$tmp/pairwerk"; fi
    failed=0
    count=0
    for group in $shards; do
        count=$((count + 1))
        names=$(echo "$group" | tr + ' ')
        if [ "$part" = early ]; then names=$(echo " $names" | sed 's/[^ ][^ ]*/&:others/g'); fi
        ./scripts/ci-shards.sh files $names > "$tmp/files"
        test -s "$tmp/files"
        cat "$tmp/files" >> "$tmp/all-files"
        if [ -z "${BW_TEST_RECORD:-}" ]; then
            ./scripts/build-queue.sh ./scripts/test-native.sh $(cat "$tmp/files") --timeout 180 --slowest 10 --self-profile || failed=1
            continue
        fi
        # The parity comparison reads the verdict of this same run. See docs/ci.md.
        echo "Testing $names"
        ./scripts/build-queue.sh ./scripts/test-native.sh $(cat "$tmp/files") --json --engine native \
            --timeout 180 --slowest 10 --self-profile > "$tmp/verdict.json" || failed=1
        "$tmp/pairwerk" save-native "$platform" "$(git rev-parse HEAD)" "$tmp/verdict.json" "$tmp/files" \
            "build/evidence/$platform/native-$BW_TEST_RECORD-$count.json" || failed=1
    done
    report_test_node $(cat "$tmp/all-files") || failed=1
    return "$failed"
}
if [ "$(uname -s)" = Darwin ]; then platform=macos; else platform=linux; fi
mkdir -p "build/evidence/$platform"
if [ "$phase" = shard ]; then
    # No release programs here. Tests that need one report a skip and run in
    # the test phase of the full workflow.
    run_tests
    check_tree
    exit 0
fi
if [ "$phase" = reference ]; then
    ./scripts/parity.sh reference
    check_tree
    exit 0
fi
bin="$PWD/build/bin"
# These tests start before the release build ends. A test that needs a program
# must fail here instead of skipping. See program_files in ci-shards.sh.
if [ "$part" = early ]; then bin="$PWD/build/no-release-programs-in-this-job"; fi
export BLOODYWERK_TEST_BIN="$bin/werk"
export BLOODYWERK_SERVER_TEST_BIN="$bin/bloodywerk-server"
export BLOODYWERK_WEB_TEST_BIN="$bin/bloodywerk-web"
export BLOODYWERK_TERMINAL_WORKER="$bin/bloodywerk-terminal"

if [ "$phase" = all ] || [ "$phase" = test ]; then
    run_tests
fi
if [ "$phase" = all ] || [ "$phase" = ui ]; then
    build/bin/verify-desktop "$BLOODYWERK_TEST_BIN"
    build/bin/werk rpc methods > build/methods.json
    build/bin/werk --help > build/cli-help.txt
    build/bin/checkwerk routes build/methods.json build/cli-help.txt
    queued_blood build desktop.ui_evidence.main --dev -o build/bin/verify-ui
    build/bin/verify-ui "$PWD/build/bin/BloodyWerk"
fi
if [ "$phase" = parity ]; then
    ./scripts/parity.sh --from-build
fi
if [ "$phase" != all ] && [ "$phase" != package ]; then
    check_tree
    exit 0
fi

if [ "$(uname -s)" = Darwin ]; then
    ./scripts/package-macos.sh --from-build
    packed="$PWD/dist/BloodyWerk.app/Contents/MacOS"
    unset BLOODYWERK_TERMINAL_WORKER
    export BLOODYWERK_TEST_BIN="$packed/werk"
    failures=
    record_failure() {
        printf 'macOS package check failed (%s)\n' "$1" >&2
        failures="$failures $1"
    }
    # Never mix a previous run's output into a fresh report. Measure the
    # signed files even when a later smoke test or regression check fails.
    rm -f build/native-macos.json build/runtime-macos*.json
    measured=no
    if queued_blood build benchwerk.main -o build/bin/benchwerk; then
        measured=yes
        if build/bin/benchwerk static native > build/native-macos.json; then
            build/bin/checkwerk budget build/native-macos.json || record_failure size-budget
        else
            record_failure static-inventory
        fi
    else
        record_failure benchmark-build
    fi
    BLOODYWERK_HOME="$tmp/packed" HOME="$tmp/home" CFFIXED_USER_HOME="$tmp/home" \
        "$packed/BloodyWerk" --project "$tmp/project" --smoke || record_failure smoke
    build/bin/verify-desktop "$packed/werk" || record_failure desktop
    ./scripts/build-queue.sh ./scripts/test-native.sh apps/cli -k 'CLI end to end' --timeout 150 || record_failure cli
    ./scripts/build-queue.sh ./scripts/test-native.sh packages/webpanel -k 'WebKit end to end' --timeout 150 || record_failure webkit
    # Keep rejected series. Restart only on incomplete observer coverage.
    attempt=1
    while [ "$measured" = yes ]; do
        if build/bin/benchwerk run native 3 > build/runtime-macos.json; then
            build/bin/benchwerk budget build/runtime-macos.json benchmarks/macos-runtime-budget.json || record_failure runtime-budget
            break
        else
            result=$?
        fi
        if [ "$result" != 3 ] || [ "$attempt" -ge 3 ]; then
            record_failure runtime-observation
            break
        fi
        mv build/runtime-macos.json "build/runtime-macos-incomplete-$attempt.json"
        echo "Incomplete observer coverage on attempt $attempt. Restarting the full series." >&2
        attempt=$((attempt + 1))
    done
    check_tree
    if [ -n "$failures" ]; then
        printf 'Failed macOS package checks%s\n' "$failures" >&2
        exit 1
    fi
else
    ./scripts/linux/package.sh --from-build
    ./scripts/upstream.sh verify
    ./scripts/upstream.sh status
    check_tree
fi

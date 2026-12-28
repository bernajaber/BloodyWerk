#!/bin/sh
# Local runs execute every phase. Hosted jobs can reuse the release build
# from the same workflow run, checkout and architecture.
set -eu
umask 022
cd "$(dirname "$0")/.."
phase=${1:-all}
case "$phase" in
    all|build|test|ui|package|parity|verify) ;;
    *) echo 'Expected all, build, test, ui, package, parity or verify.' >&2; exit 2 ;;
esac
./scripts/bootstrap.sh
export PATH="$PWD/.local/toolchain:$PATH"
unset BLOODYWERK_BUILD_MODE
if [ "$(uname -s)" = Linux ]; then
    ./scripts/linux/setup.sh
    export BLOOD_CC="$PWD/.local/linux-wgpu/bin/clang"
fi
blood pkg fetch
queued_blood() { ./scripts/build-queue.sh blood --frozen "$@"; }
check_tree() {
    git diff --exit-code -- package.lock workspace.blood
    if [ -n "${GITHUB_SHA:-}" ]; then test "$(git rev-parse HEAD)" = "$GITHUB_SHA"; fi
}
check_tree
if [ "$phase" = verify ]; then
    queued_blood check
    queued_blood lint
    ./scripts/parity.sh verify
    check_tree
    exit 0
fi
if [ "$phase" = all ]; then
    queued_blood check
    queued_blood lint
fi
if [ "$phase" = all ] || [ "$phase" = build ]; then
    ./scripts/build.sh all
    queued_blood build desktop.verify.main -o build/bin/verify-desktop
    queued_blood build checkwerk.main -o build/bin/checkwerk
    if [ "$phase" = build ]; then
        ./scripts/ci-artifact.sh save
        check_tree
        exit 0
    fi
else
    ./scripts/ci-artifact.sh restore
fi

tmp=$(mktemp -d "$PWD/build/ci.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
mkdir "$tmp/project" "$tmp/home"
export BLOOD_NO_VERDICT_CACHE=1
export BLOODYWERK_TEST_BIN="$PWD/build/bin/werk"
export BLOODYWERK_SERVER_TEST_BIN="$PWD/build/bin/bloodywerk-server"
export BLOODYWERK_WEB_TEST_BIN="$PWD/build/bin/bloodywerk-web"
export BLOODYWERK_TERMINAL_WORKER="$PWD/build/bin/bloodywerk-terminal"
export BLOODYWERK_HOME="$tmp/state"

if [ "$phase" = all ] || [ "$phase" = test ]; then
    ./scripts/build-queue.sh ./scripts/test-native.sh --all-reaching --timeout 180 --slowest 10
    build/bin/verify-desktop "$BLOODYWERK_TEST_BIN"
    build/bin/werk rpc methods > build/methods.json
    build/bin/werk --help > build/cli-help.txt
    build/bin/checkwerk routes build/methods.json build/cli-help.txt
fi
if [ "$phase" = all ] || [ "$phase" = ui ]; then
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
    BLOODYWERK_HOME="$tmp/packed" HOME="$tmp/home" CFFIXED_USER_HOME="$tmp/home" \
        "$packed/BloodyWerk" --project "$tmp/project" --smoke
    build/bin/verify-desktop "$packed/werk"
    ./scripts/build-queue.sh ./scripts/test-native.sh apps/cli -k 'CLI end to end' --timeout 150
    ./scripts/build-queue.sh ./scripts/test-native.sh packages/webpanel -k 'WebKit end to end' --timeout 150
    queued_blood build benchwerk.main -o build/bin/benchwerk
    build/bin/benchwerk static native > build/native-macos.json
    build/bin/checkwerk budget build/native-macos.json
    # Keep rejected series. Restart only on incomplete observer coverage.
    attempt=1
    while :; do
        if build/bin/benchwerk run native 3 > build/runtime-macos.json; then
            break
        else
            result=$?
        fi
        if [ "$result" != 3 ] || [ "$attempt" -ge 3 ]; then exit "$result"; fi
        mv build/runtime-macos.json "build/runtime-macos-incomplete-$attempt.json"
        echo "Incomplete observer coverage on attempt $attempt. Restarting the full series." >&2
        attempt=$((attempt + 1))
    done
    build/bin/benchwerk budget build/runtime-macos.json benchmarks/macos-runtime-budget.json
else
    ./scripts/linux/package.sh --from-build
    ./scripts/upstream.sh verify
    ./scripts/upstream.sh status
fi
check_tree

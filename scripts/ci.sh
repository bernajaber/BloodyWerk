#!/bin/sh
# The release CLI, supervisor and server used by the tests come from this checkout.
set -eu
umask 022
cd "$(dirname "$0")/.."
./scripts/bootstrap.sh
export PATH="$PWD/.local/toolchain:$PATH"
unset BLOODYWERK_BUILD_MODE
if [ "$(uname -s)" = Linux ]; then
    ./scripts/linux/setup.sh
    export BLOOD_CC="$PWD/.local/linux-wgpu/bin/clang"
fi

blood pkg fetch
blood --frozen check
blood --frozen lint
git diff --exit-code -- package.lock workspace.blood

./scripts/build.sh all
blood --frozen build desktop.verify.main -o build/bin/verify-desktop
blood --frozen build checkwerk.main -o build/bin/checkwerk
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

# Run the complete workspace, including the opt-in real-binary tests.
./scripts/test-native.sh --all-reaching --timeout 150 --slowest 10
build/bin/verify-desktop "$BLOODYWERK_TEST_BIN"
build/bin/werk rpc methods > build/methods.json
build/bin/werk --help > build/cli-help.txt
build/bin/checkwerk routes build/methods.json build/cli-help.txt

if [ "$(uname -s)" = Darwin ]; then
    ./scripts/package-macos.sh --from-build
    packed="$PWD/dist/BloodyWerk.app/Contents/MacOS"
    unset BLOODYWERK_TERMINAL_WORKER
    export BLOODYWERK_TEST_BIN="$packed/werk"
    BLOODYWERK_HOME="$tmp/packed" HOME="$tmp/home" CFFIXED_USER_HOME="$tmp/home" \
        "$packed/BloodyWerk" --project "$tmp/project" --smoke
    build/bin/verify-desktop "$packed/werk"
    ./scripts/test-native.sh apps/cli -k 'CLI end to end' --timeout 150
    ./scripts/test-native.sh packages/webpanel -k 'WebKit end to end' --timeout 150
    blood --frozen build benchwerk.main -o build/bin/benchwerk
    build/bin/benchwerk static native > build/native-macos.json
    build/bin/checkwerk budget build/native-macos.json
    # Keep the failed raw traces. Never combine partial trials or retry a
    # performance budget failure, application exit, or missing window.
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
git diff --exit-code -- package.lock workspace.blood

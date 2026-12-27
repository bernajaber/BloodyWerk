#!/bin/sh
# Build this package independently of the parent project's workspace membership.
set -eu
if [ "$#" -ne 1 ] || [ -z "$1" ]; then
    printf '%s\n' 'Run tools/benchwerk/build.sh OUTPUT_PATH | test | check | lint | smoke' >&2
    exit 2
fi
src=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
compiler=${BLOOD:-"$src/../../.local/toolchain/blood"}
if [ -z "${BLOOD:-}" ] && [ ! -x "$compiler" ]; then compiler=blood; fi
case "$compiler" in
    /*) ;;
    */*) compiler="$PWD/$compiler" ;;
esac
case "$1" in
    test|check|lint|smoke) ;;
    /*) set -- build benchwerk.main --release -o "$1" ;;
    *) set -- build benchwerk.main --release -o "$PWD/$1" ;;
esac
work=$(mktemp -d /tmp/benchwerk-build.XXXXXXXX)
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM
mkdir "$work/benchwerk" "$work/fixture"
cp "$src"/*.blood "$work/benchwerk/"
cp "$src"/fixture/*.blood "$work/fixture/"
printf '%s\n' 'Workspace { members: ["benchwerk", "fixture"], toolchain: "0.0.25" }' > "$work/workspace.blood"
cd "$work"
if [ "$1" != smoke ]; then
    "$compiler" "$@"
    exit
fi
if [ "$(uname -s)" != Darwin ]; then
    printf '%s\n' 'The smoke test requires a macOS GUI session.' >&2
    exit 1
fi
app="$work/Bench Fixture.app"
mkdir -p "$app/Contents/MacOS"
cp "$src/fixture/Info.plist" "$app/Contents/"
"$compiler" build benchwerk.main --release -o "$work/observer" >&2
"$compiler" build benchfixture.main --dev -o "$app/Contents/MacOS/Bench Fixture" >&2
# Known-length byte fixtures stand in for the two unexecuted archives.
printf 'synthetic zip\n' > "$work/test.zip"
printf 'synthetic dmg\n' > "$work/test.dmg"
set -- "$app" "$work/test.zip" "$work/test.dmg"
BENCHWERK_SENTINEL=parent-only "$work/observer" pair 2 "$@" "$@"

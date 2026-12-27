#!/bin/sh
# Run the Blood integration test against an extracted or locally built executable.
set -eu
case "$#" in
    1) ;;
    *) printf '%s\n' 'Usage: smoke-headless.sh /absolute/path/to/server' >&2; exit 2 ;;
esac
case "$1" in
    /*) binary=$1 ;;
    *) binary="$PWD/$1" ;;
esac
test -x "$binary" || { printf '%s\n' 'Expected an executable server binary.' >&2; exit 2; }
cd "$(dirname "$0")/../../.."
compiler=${BLOOD:-blood}
if test -z "${BLOOD:-}" && test -x .local/toolchain/blood; then compiler=.local/toolchain/blood; fi
export BLOOD_NO_VERDICT_CACHE=1 BLOODYWERK_SERVER_TEST_BIN="$binary"
exec "$compiler" test apps/server/headless_tests.blood --engine native

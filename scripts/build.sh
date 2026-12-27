#!/bin/sh
# Build from the lockfile. Use development mode only for local iteration.
set -eu
umask 022
cd "$(dirname "$0")/.."
./scripts/bootstrap.sh
export PATH="$PWD/.local/toolchain:$PATH"
blood pkg fetch
build() {
  echo "Building $2"
  blood --frozen build "$1" -o "build/bin/$2" ${BLOODYWERK_BUILD_MODE:+"$BLOODYWERK_BUILD_MODE"}
}
case "${BLOODYWERK_BUILD_MODE:-}" in
  ''|--dev) ;;
  *) echo 'BLOODYWERK_BUILD_MODE can be --dev or empty' >&2; exit 2 ;;
esac
mkdir -p build/bin
case "${1:-all}" in
  all|desktop)
    build desktop.main BloodyWerk
    build terminalhost.worker.main bloodywerk-terminal
    if [ "$(uname -s)" = Darwin ]; then build platform.microphone.main bloodywerk-mic; fi
    build werkcli.main werk
    if [ "${1:-all}" = all ]; then
      build server.main bloodywerk-server
      build web.main bloodywerk-web
    fi
    ;;
  cli)
    build werkcli.main werk
    build terminalhost.worker.main bloodywerk-terminal
    ;;
  server) build server.main bloodywerk-server ;;
  web) build web.main bloodywerk-web ;;
  *) echo 'Usage: scripts/build.sh [desktop|cli|server|web|all]' >&2; exit 2 ;;
esac

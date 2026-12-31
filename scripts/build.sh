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
  # The bundled helpers include their own runtimes. Full LTO on macOS
  # eliminates unused code across package boundaries in each executable.
  if [ "${BLOODYWERK_BUILD_MODE:-}" = --dev ]; then
    ./scripts/build-queue.sh blood --frozen build "$1" -o "build/bin/$2" --dev
  elif [ "$(uname -s)" = Darwin ] && [ "$1" = desktop.main ]; then
    # Distributed macOS executables omit source locations from diagnostics.
    # Development builds retain the compiler's source-level crash details.
    BLOOD_CC="${BLOOD_CC:-$PWD/scripts/clang-macos-gui}" \
      ./scripts/build-queue.sh blood --frozen build "$1" -o "build/bin/$2" --release --opt z --lto full --strip-blame
  elif [ "$(uname -s)" = Darwin ] && [ "$1" != server.main ] && [ "$1" != web.main ]; then
    ./scripts/build-queue.sh blood --frozen build "$1" -o "build/bin/$2" --release --opt z --lto full --strip-blame
  else
    ./scripts/build-queue.sh blood --frozen build "$1" -o "build/bin/$2" --release
  fi
}
case "${BLOODYWERK_BUILD_MODE:-}" in
  ''|--dev) ;;
  *) echo 'BLOODYWERK_BUILD_MODE can be --dev or empty' >&2; exit 2 ;;
esac
mkdir -p build/bin
build_app() {
  build desktop.main BloodyWerk
  if [ "$(uname -s)" = Darwin ]; then build platform.microphone.main bloodywerk-mic; fi
}
build_cli() {
  build werkcli.main werk
  build terminalhost.worker.main bloodywerk-terminal
  if [ "$(uname -s)" = Darwin ]; then build webpanel.main bloodywerk-webpanel; fi
}
case "${1:-all}" in
  app) build_app ;;
  desktop)
    build_app
    build_cli
    ;;
  all)
    build_app
    build_cli
    build server.main bloodywerk-server
    build web.main bloodywerk-web
    ;;
  cli) build_cli ;;
  server) build server.main bloodywerk-server ;;
  web) build web.main bloodywerk-web ;;
  *) echo 'Usage: scripts/build.sh [app|desktop|cli|server|web|all]' >&2; exit 2 ;;
esac

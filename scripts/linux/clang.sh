#!/bin/sh
# Installed as bin/clang beside the pinned include and lib directories.
# Blood clears compiler include-path variables. Also give temporary test
# executables a path to the renderer. Packaging replaces it with $ORIGIN.
set -eu
prefix=$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)
exec /usr/bin/clang-19 --start-no-unused-arguments \
  -DUI_LINUX_HAS_WGPU=1 -I"$prefix/include" -L"$prefix/lib" \
  -Xlinker -rpath -Xlinker "$prefix/lib" --end-no-unused-arguments "$@"

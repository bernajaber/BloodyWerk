#!/bin/sh
# Exercise the same installed siblings a user starts, in a disposable profile.
set -eu
if [ "$#" -gt 1 ]; then
  echo 'Usage: scripts/linux/smoke.sh [BIN_DIR]' >&2
  exit 2
fi
root=$(CDPATH='' cd -- "$(dirname "$0")/../.." && pwd)
bin=$(CDPATH='' cd -- "${1:-$root/build/bin}" && pwd)
[ "$(uname -s)" = Linux ] || { echo 'Run the Linux smoke check on Linux.' >&2; exit 2; }
# Ubuntu has shipped both lvp_icd.json and lvp_icd.<arch>.json.
for driver in /usr/share/vulkan/icd.d/lvp_icd*.json; do
  if [ -f "$driver" ]; then break; fi
done
[ -f "$driver" ] || { echo 'Install mesa-vulkan-drivers for lavapipe.' >&2; exit 1; }
umask 077
tmp=$(mktemp -d /tmp/bloodywerk-linux.XXXXXXXX)
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
mkdir "$tmp/home" "$tmp/runtime" "$tmp/workspace" "$tmp/tmp"
cd "$tmp/workspace"
# Drop credentials, user X11/Wayland sessions, loader overrides and CLI overrides.
isolated() {
  env -i PATH=/usr/bin:/bin SHELL=/bin/sh LC_ALL=C.UTF-8 \
    HOME="$tmp/home" TMPDIR="$tmp/tmp" XDG_RUNTIME_DIR="$tmp/runtime" \
    BLOODYWERK_HOME="$tmp/profile" VK_DRIVER_FILES="$driver" LP_NUM_THREADS=2 "$@"
}
isolated timeout 15 "$bin/werk" --version
echo 'Opening a native X11 window under Xvfb with Mesa lavapipe'
isolated xvfb-run -a -e "$tmp/xvfb.log" -s '-screen 0 1600x1000x24 -nolisten tcp' \
  timeout -k 5 60 "$bin/BloodyWerk" --project "$PWD" --smoke || {
    status=$?
    if [ -f "$tmp/xvfb.log" ]; then cat "$tmp/xvfb.log" >&2; fi
    exit "$status"
  }
echo 'Rendering the same workspace offscreen without a display'
isolated timeout -k 5 60 "$bin/BloodyWerk" --project "$PWD" --snapshot "$tmp/dark.png"
isolated timeout -k 5 60 "$bin/BloodyWerk" --project "$PWD" --light --snapshot "$tmp/light.png"
if ! pngcheck -q "$tmp/dark.png" "$tmp/light.png" > "$tmp/pngcheck.log" 2>&1; then
  cat "$tmp/pngcheck.log" >&2
  exit 1
fi
if cmp -s "$tmp/dark.png" "$tmp/light.png"; then
  echo 'Dark and light snapshots are identical.' >&2
  exit 1
fi
mkdir -p "$root/build"
install -m 644 "$tmp/dark.png" "$root/build/linux-smoke.png"
echo 'Native desktop smoke passed. Snapshot at build/linux-smoke.png'

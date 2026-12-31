#!/bin/sh
# Provision an Ubuntu 24.04 builder. Run explicitly as root on a disposable
# runner. The compiler and wgpu-native are installed separately as the user.
set -eu
if [ "$(uname -s)" != Linux ] || ! grep -Fxq 'ID=ubuntu' /etc/os-release ||
    ! grep -Fxq 'VERSION_ID="24.04"' /etc/os-release; then
  echo 'This apt setup targets Ubuntu 24.04.' >&2
  exit 2
fi
case "$(dpkg --print-architecture)" in
  amd64|arm64) ;;
  *) echo 'Expected Ubuntu amd64 or arm64.' >&2; exit 2 ;;
esac
if [ "$(id -u)" != 0 ]; then
  echo 'Install the Ubuntu packages as root. Run the remaining scripts as your build user.' >&2
  exit 2
fi
export DEBIAN_FRONTEND=noninteractive
# Rebuilding the manual index takes longer than unpacking the packages.
rm -f /var/lib/man-db/auto-update
# An optional folder keeps the signed package lists and archives between runs.
# apt still checks every archive against those lists.
cache=${1:-}
apt() {
  if [ -n "$cache" ]; then
    set -- -o "Dir::State::lists=$cache/lists" -o "Dir::Cache::archives=$cache/archives" "$@"
  fi
  apt-get -o Acquire::Retries=3 "$@"
}
install_packages() {
  apt install -y --no-install-recommends \
    ca-certificates curl git ripgrep procps unzip openssl sqlite3 bubblewrap \
    lsof netcat-openbsd libgdk-pixbuf2.0-bin \
    binutils build-essential clang-19 lld-19 pkg-config \
    libwayland-dev libxcb1-dev libxcb-randr0-dev libxkbcommon-dev \
    libfontconfig-dev libfreetype-dev libharfbuzz-dev \
    fontconfig fonts-dejavu-core libvulkan1 mesa-vulkan-drivers \
    xvfb xauth pngcheck patchelf desktop-file-utils
}
if [ -z "$cache" ]; then
  apt update
  install_packages
  exit 0
fi
case "$cache" in /*) ;; *) echo 'The package cache path must be absolute.' >&2; exit 2 ;; esac
mkdir -p "$cache/lists/partial" "$cache/archives/partial"
# Stale lists can name archives the mirror no longer has. Refresh them then.
if [ ! -f "$cache/complete" ] || ! install_packages; then
  rm -rf "$cache"
  mkdir -p "$cache/lists/partial" "$cache/archives/partial"
  apt update
  install_packages
  touch "$cache/complete"
fi
# The cache is saved by the build user, who cannot read apt's private folders.
rm -rf "$cache/lists/partial" "$cache/archives/partial"
rm -f "$cache/lists/lock" "$cache/archives/lock"

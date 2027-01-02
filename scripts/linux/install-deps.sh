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
    lsof netcat-openbsd libgdk-pixbuf2.0-bin libcap-dev meson ninja-build \
    binutils build-essential clang-19 lld-19 pkg-config \
    libwayland-dev libxcb1-dev libxcb-randr0-dev libxkbcommon-dev \
    libfontconfig-dev libfreetype-dev libharfbuzz-dev \
    fontconfig fonts-dejavu-core libvulkan1 mesa-vulkan-drivers \
    xvfb xauth pngcheck patchelf desktop-file-utils
}

# Ubuntu 24.04 ships Bubblewrap 0.9.0, which lacks --bind-fd / --ro-bind-fd.
# Replace /usr/bin/bwrap only on disposable GitHub-hosted runners or when
# BLOODYWERK_INSTALL_BWRAP=1 is explicitly set; never silently overwrite
# an Ubuntu-managed binary on developer or WSL machines.
install_bubblewrap_fd() {
  if /usr/bin/bwrap --help 2>&1 | grep -Fq -- '--bind-fd'; then
    return 0
  fi
  if [ "${BLOODYWERK_INSTALL_BWRAP:-0}" != 1 ] &&
      { [ "${GITHUB_ACTIONS:-}" != true ] || [ "${RUNNER_ENVIRONMENT:-}" != github-hosted ]; }; then
    echo 'Note: /usr/bin/bwrap lacks --bind-fd (Bubblewrap 0.10+ required for Linux desktop sandboxing). Install Bubblewrap 0.10+ or rerun with BLOODYWERK_INSTALL_BWRAP=1.' >&2
    return 0
  fi
  (
    work=$(mktemp -d)
    trap 'rm -rf "$work"' EXIT
    curl -fsSL "https://github.com/containers/bubblewrap/releases/download/v0.11.0/bubblewrap-0.11.0.tar.xz" \
      -o "$work/bubblewrap-0.11.0.tar.xz"
    printf '%s  %s\n' \
      988fd6b232dafa04b8b8198723efeaccdb3c6aa9c1c7936219d5791a8b7a8646 \
      "$work/bubblewrap-0.11.0.tar.xz" | sha256sum -c -
    tar -xJf "$work/bubblewrap-0.11.0.tar.xz" -C "$work"
    meson setup "$work/build" "$work/bubblewrap-0.11.0" --prefix=/usr -Dman=disabled -Dtests=false -Dselinux=disabled
    ninja -C "$work/build" bwrap
    install -m 0755 "$work/build/bwrap" /usr/bin/bwrap
  )
  /usr/bin/bwrap --help 2>&1 | grep -Fq -- '--bind-fd'
}
if [ -z "$cache" ]; then
  apt update
  install_packages
  install_bubblewrap_fd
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
install_bubblewrap_fd
# The cache is saved by the build user, who cannot read apt's private folders.
rm -rf "$cache/lists/partial" "$cache/archives/partial"
rm -f "$cache/lists/lock" "$cache/archives/lock"

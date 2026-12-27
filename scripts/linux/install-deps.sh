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
apt-get -o Acquire::Retries=3 update
apt-get -o Acquire::Retries=3 install -y --no-install-recommends \
  ca-certificates curl git ripgrep procps unzip openssl sqlite3 bubblewrap \
  lsof netcat-openbsd libgdk-pixbuf2.0-bin \
  binutils build-essential clang-19 lld-19 pkg-config \
  libwayland-dev libxcb1-dev libxcb-randr0-dev libxkbcommon-dev \
  libfontconfig-dev libfreetype-dev libharfbuzz-dev \
  fontconfig fonts-dejavu-core libvulkan1 mesa-vulkan-drivers \
  xvfb xauth pngcheck patchelf desktop-file-utils

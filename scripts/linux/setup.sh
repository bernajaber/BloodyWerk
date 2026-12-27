#!/bin/sh
# Install the Linux renderer beside the compiler without modifying /usr/local.
set -eu
umask 022
cd "$(dirname "$0")/../.."
version=v29.0.1.1
arch=$(uname -m)
case "$(uname -s) $arch" in
  'Linux x86_64')
    zip_sha=95a4d90c071005a98d03eab348beaa6b07e16eb00d1dcdb9f8348f75eb97ec5a
    so_sha=be0d8270dd9d78e1039eeb413ee21be8a89776a752e56d6b0f57eefbbc2d749c ;;
  'Linux aarch64')
    zip_sha=015fcdf1dbae82e614a783cc38017e5399ae0927a889fe9b69c9b664bc61b47a
    so_sha=51d8a711c9a687f824712c42a206800b69f14eff8667a88f2f86936cdef0ebd0 ;;
  *) echo 'Run on Linux x86_64 or aarch64.' >&2; exit 2 ;;
esac
if ! test -x /usr/bin/clang-19 || ! pkg-config --print-errors --exists \
    wayland-client xcb xcb-randr xkbcommon fontconfig freetype2 harfbuzz; then
  echo 'Provision the builder first with scripts/linux/install-deps.sh.' >&2
  exit 1
fi
mkdir -p .local
prefix="$PWD/.local/linux-wgpu"
# Recheck all three consumed files on reuse, including before packaging.
verify() (
  cd "$1" || exit 1
  sha256sum --quiet --check - <<EOF
a483031c3fed05ea5dd1c74082a71676c46c5b2b820ccca10da515c033efc997  include/webgpu/webgpu.h
7bd23656d394f620a804b1f174444ea17082b6d330a2fca0c0e6b1121ec4b284  include/webgpu/wgpu.h
$so_sha  lib/libwgpu_native.so
EOF
)
if [ -e "$prefix" ] || [ -L "$prefix" ]; then
  if ! verify "$prefix"; then
    echo "Unexpected wgpu-native files. Move $prefix aside, then rerun setup." >&2
    exit 1
  fi
else
  tmp=$(mktemp -d "$PWD/.local/linux-wgpu.XXXXXXXX")
  trap 'rm -rf "$tmp"' EXIT
  trap 'exit 1' HUP INT TERM
  url="https://github.com/gfx-rs/wgpu-native/releases/download/$version/wgpu-linux-$arch-release.zip"
  curl --disable --proto '=https' --proto-redir '=https' -fsSL --retry 3 "$url" -o "$tmp/wgpu.zip"
  (cd "$tmp" && printf '%s  wgpu.zip\n' "$zip_sha" | sha256sum --check -)
  unzip -q "$tmp/wgpu.zip" include/webgpu/webgpu.h include/webgpu/wgpu.h \
    lib/libwgpu_native.so -d "$tmp/install"
  verify "$tmp/install"
  mv -T "$tmp/install" "$prefix"
fi
# Blood admits external native package headers under the compiler's sibling
# include directory. The driver must be a real executable in prefix/bin.
if ! test -x "$prefix/bin/clang" || ! cmp -s scripts/linux/clang.sh "$prefix/bin/clang"; then
  install -Dm755 scripts/linux/clang.sh "$prefix/bin/clang"
fi
echo "wgpu-native $version ($arch) verified"

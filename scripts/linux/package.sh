#!/bin/sh
# Stage and test a relocatable archive before writing it to dist/.
set -eu
cd "$(dirname "$0")/../.."
case "$#:${1:-}" in
  0:|1:--from-build) ;;
  *) echo 'Usage: scripts/linux/package.sh [--from-build]' >&2; exit 2 ;;
esac
export LC_ALL=C
umask 022
epoch=${SOURCE_DATE_EPOCH:-0}
case "$epoch" in *[!0-9]*) echo 'SOURCE_DATE_EPOCH must be a Unix timestamp.' >&2; exit 2 ;; esac
./scripts/linux/setup.sh
if [ "$#" = 0 ]; then
  unset BLOODYWERK_BUILD_MODE
  BLOOD_CC="$PWD/.local/linux-wgpu/bin/clang" ./scripts/build.sh all
fi
arch=$(uname -m)
case "$arch" in
  x86_64) machine='Advanced Micro Devices X86-64' ;;
  aarch64) machine=AArch64 ;;
  *) exit 2 ;;
esac
mkdir -p build dist
tmp=$(mktemp -d "$PWD/build/linux.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
name="BloodyWerk-linux-$arch"
stage="$tmp/$name"
mkdir -p "$stage/bin" "$stage/lib" "$stage/notices" "$tmp/unpacked"
install -m 644 LICENSE NOTICE packaging/linux/README.md "$stage/"
cp -R notices/. "$stage/notices/"
install -m 644 packaging/linux/wgpu-native-MIT.txt "$stage/notices/"
./scripts/page-kit.sh "$stage/share/bloodywerk/kit"
desktop-file-validate packaging/linux/bloodywerk.desktop
install -Dm644 packaging/linux/bloodywerk.desktop "$stage/share/applications/bloodywerk.desktop"
install -Dm644 assets/icon.svg "$stage/share/icons/hicolor/scalable/apps/bloodywerk.svg"
install -m 644 ".local/linux-wgpu/lib/libwgpu_native.so" "$stage/lib/"
for exe in BloodyWerk werk bloodywerk-terminal bloodywerk-server bloodywerk-web; do
  file="$stage/bin/$exe"
  install -m 755 "build/bin/$exe" "$file"
  if ! readelf -h "$file" | grep -F "Machine:" | grep -Fq "$machine"; then
    echo "Expected a Linux $arch executable for $exe." >&2
    exit 1
  fi
  strip --strip-unneeded "$file"
  # Drop all build-time search paths, including the UI package's /usr/local/lib.
  if [ "$exe" = BloodyWerk ]; then
    patchelf --set-rpath "\$ORIGIN/../lib" "$file"
    # Blood can link headless stubs when a renderer, text or shell SDK is absent.
    patchelf --print-needed "$file" > "$tmp/needed"
    for lib in libwgpu_native.so libwayland-client.so.0 libxcb.so.1 libxkbcommon.so.0 \
        libharfbuzz.so.0 libfontconfig.so.1 libfreetype.so.6; do
      if ! grep -Fxq "$lib" "$tmp/needed"; then
        echo "Desktop lacks $lib. Rebuild with .local/linux-wgpu/bin/clang." >&2
        exit 1
      fi
    done
  else
    patchelf --remove-rpath "$file"
  fi
done
# Normalize archive metadata independently of local permissions and wall time.
archive="$name.tar.gz"
tar --sort=name --format=gnu --owner=0 --group=0 --numeric-owner --mtime="@$epoch" \
  -C "$tmp" -cf "$tmp/$name.tar" "$name"
gzip -n -9 "$tmp/$name.tar"
tar -C "$tmp/unpacked" -xzf "$tmp/$archive"
diff -r "$stage" "$tmp/unpacked/$name"
./scripts/linux/smoke.sh "$tmp/unpacked/$name/bin"
# The app must recognize its own package, or it could never replace itself.
mkdir -m 700 "$tmp/state"
BLOODYWERK_HOME="$tmp/state" "$tmp/unpacked/$name/bin/werk" rpc updateState '[]' > "$tmp/update.json"
grep -Fq '"manual":false' "$tmp/update.json" || { echo 'The package does not support self-update.' >&2; exit 1; }
(cd "$tmp" && sha256sum "$archive" > "$archive.sha256")
mv "$tmp/$archive" "$tmp/$archive.sha256" dist/
(cd dist && sha256sum --check "$archive.sha256")

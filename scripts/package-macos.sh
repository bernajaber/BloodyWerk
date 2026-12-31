#!/bin/sh
# Produces a local, ad-hoc signed preview. No identity or upload is implicit.
set -eu
cd "$(dirname "$0")/.."
test "$(uname -sm)" = "Darwin arm64" || { echo 'Run on macOS arm64.' >&2; exit 2; }
case "${1:-}" in
  '') ./scripts/build.sh desktop ;;
  --from-build) ;;
  *) echo 'Usage: scripts/package-macos.sh [--from-build]' >&2; exit 2 ;;
esac
mkdir -p dist build
tmp=$(mktemp -d "$PWD/build/macos.XXXXXXXX")
mounted=false
cleanup() {
  if [ "$mounted" = true ]; then
    hdiutil detach "$tmp/mount" -quiet || { echo "Please eject $tmp/mount before deleting $tmp." >&2; return; }
  fi
  rm -rf "$tmp"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

image="$tmp/installer"
app="$image/BloodyWerk.app"
bin="$app/Contents/MacOS"
res="$app/Contents/Resources"
icons="$tmp/AppIcon.iconset"
mkdir -p "$bin" "$res/notices" "$icons" "$tmp/extracted" "$tmp/mount"
cp apps/desktop/Info.plist "$app/Contents/"
plutil -lint "$app/Contents/Info.plist"
cp LICENSE NOTICE "$res/"
cp -R notices/. "$res/notices/"
./scripts/page-kit.sh "$res/kit"
# Rasterize only the in-repository vector asset. icns contains normal and
# Retina renditions up to 512 px. The 1024 px rendition is left out for size.
sips -s format png assets/icon.svg --out "$tmp/master.png" >/dev/null
for size in 16 32 128 256 512; do
  for scale in 1 2; do
    px=$((size * scale))
    if [ "$px" = 1024 ]; then continue; fi
    suffix=''
    if [ "$scale" = 2 ]; then suffix=@2x; fi
    sips -z "$px" "$px" "$tmp/master.png" --out "$icons/icon_${size}x${size}${suffix}.png" >/dev/null
  done
done
iconutil -c icns "$icons" -o "$res/AppIcon.icns"

for name in werk bloodywerk-terminal bloodywerk-mic bloodywerk-webpanel BloodyWerk; do
  file "build/bin/$name" | grep -q 'Mach-O 64-bit executable arm64' || exit 1
  install -m 755 "build/bin/$name" "$bin/$name"
  # The complete unstripped files stay in build/bin for debugging.
  # Keep the original link-edit layout through strip. Xcode 16 can leave a
  # gap at the end of __LINKEDIT if the signature is removed first.
  strip -S -x "$bin/$name"
  codesign --force --sign - --timestamp=none "$bin/$name"
done
codesign --force --sign - --timestamp=none "$app"
verify() {
  codesign --verify --deep --strict "$1"
  for b in BloodyWerk werk bloodywerk-terminal bloodywerk-mic bloodywerk-webpanel; do
    test -x "$1/Contents/MacOS/$b"
    cmp "$bin/$b" "$1/Contents/MacOS/$b"
  done
  diff -r "$res/kit" "$1/Contents/Resources/kit"
  test "$("$1/Contents/MacOS/werk" --version | awk '{print $NF}')" = "$(plutil -extract CFBundleShortVersionString raw -o - "$1/Contents/Info.plist")"
}
verify "$app"
ditto -c -k --norsrc --keepParent --zlibCompressionLevel 9 "$app" "$tmp/BloodyWerk.zip"
ditto -x -k "$tmp/BloodyWerk.zip" "$tmp/extracted"
verify "$tmp/extracted/BloodyWerk.app"
ln -s /Applications "$image/Applications"
# ULMO (LZMA) requires macOS 10.15 or later. The app requires macOS 15.
hdiutil create -quiet -volname BloodyWerk -srcfolder "$image" -format ULMO -fs HFS+ "$tmp/BloodyWerk.dmg"
hdiutil verify -quiet "$tmp/BloodyWerk.dmg"
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$tmp/mount" "$tmp/BloodyWerk.dmg"
mounted=true
verify "$tmp/mount/BloodyWerk.app"
test "$(readlink "$tmp/mount/Applications")" = /Applications
hdiutil detach "$tmp/mount" -quiet
mounted=false
# Publish only after both archives have passed independent verification.
if [ -e dist/BloodyWerk.app ]; then mv dist/BloodyWerk.app "$tmp/previous.app"; fi
mv "$app" dist/BloodyWerk.app
mv "$tmp/BloodyWerk.dmg" "$tmp/BloodyWerk.zip" dist/
(cd dist && shasum -a 256 BloodyWerk.zip BloodyWerk.dmg > SHA256SUMS)
cat dist/SHA256SUMS

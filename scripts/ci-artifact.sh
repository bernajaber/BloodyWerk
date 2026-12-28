#!/bin/sh
# Same-run artifact transfer only. Explicit names preserve executable mode
# without unpacking any archive paths supplied by the build.
set -eu
cd "$(dirname "$0")/.."
mode=${1:-}
case "$mode" in save|restore) ;; *) exit 2 ;; esac
test -n "${GITHUB_RUN_ID:-}"
test "$(git rev-parse HEAD)" = "$GITHUB_SHA"
test -z "$(git status --porcelain -- apps packages scripts tools parity upstream workspace.blood package.lock)"
tools='BloodyWerk werk bloodywerk-terminal bloodywerk-server bloodywerk-web verify-desktop checkwerk'
if [ "$(uname -s)" = Darwin ]; then tools="$tools bloodywerk-mic bloodywerk-webpanel"; fi
bundle=build/transfer
mkdir -p build/bin "$bundle"
record=$(mktemp build/manifest.XXXXXXXX)
trap 'rm -f "$record"' EXIT
trap 'exit 1' HUP INT TERM
printf '%s\n' "$GITHUB_RUN_ID" "$GITHUB_SHA" "$(uname -sm)" > "$record"
if [ "$mode" = save ]; then
    for tool in $tools; do
        test -x "build/bin/$tool"
        cp "build/bin/$tool" "$bundle/$tool"
    done
fi
for tool in $tools; do
    test -s "$bundle/$tool" && test ! -L "$bundle/$tool" || exit 1
    shasum -a 256 "$bundle/$tool" >> "$record"
done
if [ "$mode" = save ]; then
    mv "$record" "$bundle/manifest"
else
    cmp "$record" "$bundle/manifest"
    for tool in $tools; do install -m 755 "$bundle/$tool" "build/bin/$tool"; done
fi

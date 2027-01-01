#!/bin/sh
# Same-run artifact transfer only. Explicit names preserve executable mode
# without unpacking any archive paths supplied by the build.
#   ci-artifact.sh save|restore PART...
# The cli part is what most tests start. The app part is the rest.
set -eu
cd "$(dirname "$0")/.."
mode=${1:-}
case "$mode" in save|restore) shift ;; *) exit 2 ;; esac
[ "$#" -gt 0 ] || { echo 'Name the parts to transfer.' >&2; exit 2; }
test -n "${GITHUB_RUN_ID:-}"
test "$(git rev-parse HEAD)" = "$GITHUB_SHA"
test -z "$(git status --porcelain -- apps packages scripts tools parity upstream workspace.blood package.lock)"
mkdir -p build/bin
record=$(mktemp build/manifest.XXXXXXXX)
trap 'rm -f "$record"' EXIT
trap 'exit 1' HUP INT TERM
for part in "$@"; do
    case "$part" in
        cli)
            tools='werk bloodywerk-terminal'
            if [ "$(uname -s)" = Darwin ]; then tools="$tools bloodywerk-webpanel"; fi ;;
        app)
            tools='BloodyWerk bloodywerk-server bloodywerk-web verify-desktop checkwerk claudeloop'
            if [ "$(uname -s)" = Darwin ]; then tools="$tools bloodywerk-mic"; fi ;;
        *) echo "Unknown part $part" >&2; exit 2 ;;
    esac
    bundle="build/transfer/$part"
    mkdir -p "$bundle"
    printf '%s\n' "$GITHUB_RUN_ID" "$GITHUB_SHA" "$(uname -sm)" "$part" > "$record"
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
        cp "$record" "$bundle/manifest"
    else
        cmp "$record" "$bundle/manifest"
        for tool in $tools; do install -m 755 "$bundle/$tool" "build/bin/$tool"; done
    fi
done

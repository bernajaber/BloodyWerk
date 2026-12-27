#!/bin/sh
# Fetch the exact publisher artifacts used in the recorded comparison. This
# script does not launch the app, mount an image or alter Gatekeeper settings.
set -eu
umask 077
cd "$(dirname "$0")/../.."
[ "$(uname -sm)" = 'Darwin arm64' ] || { echo 'Use an Apple Silicon Mac.' >&2; exit 2; }
mkdir -p .local
root=.local/baseline
base=https://github.com/n8n-io/werk/releases/download/v0.1.106/n8n-Werk-0.1.106-mac
verify_reference() (
  cd "$1"
  shasum -a 256 -c - <<'DIGESTS'
e446ffbb5f1d4e2042fca61ff1094966badc5d9b1233bbc4e851f5d896bc8da8  Werk.zip
df4b9dd55d8ffda71d6ff1724a4a8a0301fb7bcdf232b085e4e14fd829bc6828  Werk.dmg
DIGESTS
)
verify_publisher() (
  app="$1/n8n Werk.app"
  [ -d "$app" ] && [ ! -L "$app" ] || exit 1
  codesign --verify --deep --strict -R='anchor apple generic and identifier "com.riqwan.rokura" and certificate leaf[subject.OU] = "GRHFXT3RL9"' "$app"
  test "$(plutil -extract CFBundleShortVersionString raw -o - "$app/Contents/Info.plist")" = 0.1.106
)
if [ -e "$root" ] || [ -L "$root" ]; then
  [ ! -L "$root" ] || { echo 'Refusing a symlinked reference directory.' >&2; exit 1; }
  verify_reference "$root"
  verify_publisher "$root"
  echo 'Existing n8n Werk v0.1.106 reference verified.'
  exit 0
fi
tmp=$(mktemp -d .local/benchmark-input.XXXXXXXX)
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
for ext in dmg zip; do
  curl --proto '=https' --proto-redir '=https' --fail --show-error --location --retry 3 "$base.$ext" --output "$tmp/Werk.$ext"
done
verify_reference "$tmp"
ditto -x -k "$tmp/Werk.zip" "$tmp"
verify_publisher "$tmp"
mv "$tmp" "$root"
echo 'Downloaded and verified n8n Werk v0.1.106.'

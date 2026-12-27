#!/bin/sh
# Install a digest-pinned, project-local compiler. No change to the login shell.
set -eu
base=$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)
v=0.0.25
case "$(uname -sm)" in
  'Darwin arm64') host=macos-arm64; digest=d480f13c805a11a829297fd5dcc9cb0cef71fbcbbacae87725dd3edaabdbe566 ;;
  'Linux x86_64') host=linux-x86_64; digest=0c5e90877eda2a174500dbe02f37b35b0c5e771a7e60919b3eb42cb517fd7e84 ;;
  'Linux aarch64') host=linux-arm64; digest=68a0dd09f4386ee8a39c4120857e015fc94afa1830ca98341bb7a0fb294b2249 ;;
  *) echo "No pinned Unix toolchain for $(uname -sm)" >&2; exit 1 ;;
esac
dest="$base/.local/toolchain"
if [ -x "$dest/blood" ] && [ -s "$dest/std-store/sysroot.k2" ] &&
    "$dest/blood" --version | grep -F "blood $v " >/dev/null; then
  "$dest/blood" --version
  exit 0
fi
mkdir -p "$base/.local"
tmp=$(mktemp -d "$base/.local/toolchain.XXXXXX")
cleanup() {
  if [ -d "$tmp" ]; then
    find "$tmp" -type d -exec chmod u+w {} +
    rm -rf "$tmp"
  fi
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
archive="blood-$v-$host.tar.gz"
curl -fsSL --retry 3 "https://github.com/anomalyco/blood/releases/download/v$v/$archive" -o "$tmp/$archive"
(
  cd "$tmp"
  printf '%s  %s\n' "$digest" "$archive" > checksum
  if command -v sha256sum >/dev/null; then sha256sum -c checksum; else shasum -a 256 -c checksum; fi
  mkdir install
  tar -xzf "$archive" -C install
  test -s install/std-store/sysroot.k2
  install/blood --version
)
if [ -e "$dest" ]; then
  echo "Move the unexpected toolchain at $dest aside before installing $v." >&2
  exit 1
fi
mv "$tmp/install" "$dest"

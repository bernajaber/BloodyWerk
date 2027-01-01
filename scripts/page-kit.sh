#!/bin/sh
# Fetch the files Werk's design kit loads (Mermaid, ELK and Inter) at the
# versions its lockfile pins, and write them to OUT_DIR as an app ships them.
# The two libraries are compressed because a page seldom draws a diagram.
set -eu
umask 022
cd "$(dirname "$0")/.."
if [ "$#" -gt 1 ]; then
  echo 'Usage: scripts/page-kit.sh [OUT_DIR]' >&2
  exit 2
fi
digest() { # bits, checksum file
  if command -v sha256sum >/dev/null; then "sha$1sum" -c "$2"; else shasum -a "$1" -c "$2"; fi
}
# Recheck every file on reuse, including before packaging.
verify() (
  cd "$1" || exit 1
  printf '%s\n' \
    '581ed7d74bd9048d0e3a91363927d72ef22942d7722546b27f7cc29e35390eb8  mermaid.min.js' \
    'b1032b7cfd2a57c54c6f0e8369d7665e19a579954f7cd20a6dae28f1912ea0d7  elk.bundled.js' \
    '3100e775e8616cd2611beecfa23a4263d7037586789b43f035236a2e6fbd4c62  inter-latin-wght-normal.woff2' |
    digest 256 - >&2
)
mkdir -p .local
prefix="$PWD/.local/page-kit"
tmp=$(mktemp -d "$PWD/.local/page-kit.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
if [ -e "$prefix" ] || [ -L "$prefix" ]; then
  if ! verify "$prefix"; then
    echo "Unexpected page kit files. Move $prefix aside, then run this again." >&2
    exit 1
  fi
else
  mkdir "$tmp/kit"
  # The SHA-512 of each archive is its integrity in Werk's pnpm-lock.yaml, in hex.
  fetch() { # package path, version, file in the package, SHA-512
    archive=$(basename "$1")
    curl --disable --proto '=https' --proto-redir '=https' -fsSL --retry 3 \
      "https://registry.npmjs.org/$1/-/$archive-$2.tgz" -o "$tmp/$archive.tgz"
    (cd "$tmp" && printf '%s  %s.tgz\n' "$4" "$archive" | digest 512 - >&2)
    tar -xzOf "$tmp/$archive.tgz" "package/$3" > "$tmp/kit/$(basename "$3")"
  }
  fetch mermaid 11.17.2 dist/mermaid.min.js \
    57a2b70bc101744b0f1595d228c25eea9a50384371b87011afd1af1d7e21878ee501b84c443f6a7f8a042bb2e869143150b31af34feab798073bbdda0a578106
  fetch elkjs 0.12.1 lib/elk.bundled.js \
    2213182871384b6bedc7442b8413f79583882837888895c1addabd306624b81f191ea86b0671cd7d25277635c57b0ad7d423caf1c870abed8d0342b4865898bb
  fetch @fontsource-variable/inter 5.3.0 files/inter-latin-wght-normal.woff2 \
    3aea4be3cbdae093687dbf7bc3a358785f52ed6fe41cd28cd04afc0de9b99ea8b88de38bad5243a04f2d644a673099ad92f35b0751083cfc0771d905e9bd6850
  verify "$tmp/kit"
  mv "$tmp/kit" "$prefix"
fi
if [ "$#" = 1 ]; then
  mkdir -p "$1"
  for name in mermaid.min.js elk.bundled.js; do
    gzip -n -9 < "$prefix/$name" > "$1/$name.gz"
    gzip -dc "$1/$name.gz" | cmp - "$prefix/$name"
  done
  install -m 644 "$prefix/inter-latin-wght-normal.woff2" "$1/"
fi

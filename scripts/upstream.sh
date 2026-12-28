#!/bin/sh
# Read Git objects and inspect temporary archives without executing upstream code.
set -eu
cd "$(dirname "$0")/.."
repo=https://github.com/n8n-io/werk.git
mirror=./.local/werk.git
base=$(cat upstream/werk.rev)
mode=${1:-verify}
target=$base
validate_sha() {
  case "$1" in *[!0-9a-f]*|'') return 1 ;; esac
  [ "${#1}" = 40 ]
}
validate_sha "$base" || { echo 'Invalid reference in upstream/werk.rev' >&2; exit 2; }
case "$mode" in
  verify) ;;
  status|review)
    target=${2:-}
    if [ -z "$target" ]; then
      target=$(git ls-remote --exit-code "$repo" refs/heads/main | cut -f1)
    fi
    ;;
  accept) target=${2:-} ;;
  *) echo 'Usage: scripts/upstream.sh [verify | status | review [commit] | accept commit]' >&2; exit 2 ;;
esac
validate_sha "$target" || { echo 'Use a complete 40-digit lower-case commit hash.' >&2; exit 2; }
if [ "$mode" = status ]; then
  echo "Pinned    $base"
  echo "Upstream  $target"
  if [ "$target" != "$base" ]; then echo 'Inspect changes with ./scripts/upstream.sh review'; fi
  exit 0
fi
if [ ! -d "$mirror" ]; then git init --quiet --bare "$mirror"; fi
fetch_upstream() {
  if ! git -C "$mirror" cat-file -e "$1^{commit}" 2>/dev/null; then
    git -C "$mirror" -c core.hooksPath=/dev/null fetch --no-tags --no-recurse-submodules --depth=1 "$repo" "$1"
  fi
  test "$(git -C "$mirror" rev-parse --verify "$1^{commit}")" = "$1"
  git -C "$mirror" update-ref "refs/bloodywerk/$1" "$1"
}
fetch_upstream "$base"
fetch_upstream "$target"
if [ "$mode" = review ]; then
  mkdir -p build/upstream
  git -C "$mirror" --no-pager diff --no-ext-diff --no-textconv --binary "$base" "$target" -- > build/upstream/werk.patch
fi
./scripts/bootstrap.sh
.local/toolchain/blood pkg fetch
./scripts/build-queue.sh .local/toolchain/blood --frozen run syncwerk.main -- "$mode" "$mirror" "$target"

if [ "$mode" = review ]; then
    snapshot=$(mktemp -d "$PWD/.local/review.XXXXXXXX")
    trap 'rm -rf "$snapshot"' EXIT
    trap 'exit 1' HUP INT TERM
    git -C "$mirror" archive "$target" > "$snapshot/source.tar"
    mkdir "$snapshot/tree"
    tar -xf "$snapshot/source.tar" -C "$snapshot/tree"
    ./scripts/build-queue.sh .local/toolchain/blood --frozen build caseindex.main --dev -o "$snapshot/caseindex"
    "$snapshot/caseindex" diff "$snapshot/tree" > "$snapshot/scenarios.tsv"
    mv "$snapshot/scenarios.tsv" build/upstream/scenarios.tsv
    head -n 2 build/upstream/scenarios.tsv
fi

#!/bin/bash
# Check scripts/ci-shards.sh against a disposable copy of the current commit.
set -euo pipefail
export LC_ALL=C
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/repo"
git archive HEAD | tar -x -C "$tmp/repo"
cp scripts/ci-shards.sh scripts/ci-shards.tsv "$tmp/repo/scripts/"
cd "$tmp/repo"
commit() {
    git add -A -f
    git -c user.name=ci -c user.email=ci@example.invalid -c commit.gpgsign=false commit -qm "$1"
}
git init -q
commit base
start=$(git rev-parse HEAD)
fail() { echo "ci-shards: $1" >&2; exit 1; }

# Every test file belongs to exactly one shard.
./scripts/ci-shards.sh all | sort > ../all
while read -r shard; do
    ./scripts/ci-shards.sh files "$shard" > ../one
    test -s ../one || fail "$shard is empty"
    cat ../one
done < ../all | sort > ../assigned
git grep -l -E '^[[:space:]]*(test|property|bench)[[:space:]]' -- '*.blood' | sort > ../expected
cmp ../assigned ../expected || fail 'the shards do not match the test files'
# Tests of release programs wait for the build. The others start without it.
# Together they are the same files, each once.
for part in programs others; do
    ./scripts/ci-shards.sh files $(sed "s/\$/:$part/" ../all) > ../one
    test -s ../one || fail "the $part part is empty"
    cat ../one
done | sort > ../assigned
cmp ../assigned ../expected || fail 'a test file is lost or repeated between the parts with and without programs'
cut -f1 scripts/ci-shards.tsv | while read -r file; do
    [ -f "$file" ] || fail "scripts/ci-shards.tsv names the missing $file"
done
cut -f2 scripts/ci-shards.tsv | sort -u | while read -r shard; do
    grep -Fxq -- "$shard" ../all || fail "scripts/ci-shards.tsv names the unknown $shard"
done

# expect all|none|some FILE: append a line to FILE and compare the selection.
expect() {
    mkdir -p "$(dirname "$2")"
    echo >> "$2"
    commit change
    ./scripts/ci-shards.sh select "$start" 2> ../reason | sort > ../selected
    git reset -q --hard "$start"
    case "$1" in
        all) cmp -s ../selected ../all ;;
        none) test ! -s ../selected ;;
        some) test -s ../selected && ! cmp -s ../selected ../all ;;
    esac || fail "$2 should select $1: $(cat ../reason)"
}
expect all package.lock
expect all .github/workflows/ci.yml
expect all packages/bw/package.blood
expect all packages/without_manifest/new.blood
expect some packages/webpanel/package.blood
expect none docs/voice.md

./scripts/ci-shards.sh select 0123456789012345678901234567890123456789 2> /dev/null | sort > ../selected
cmp -s ../selected ../all || fail 'an unavailable commit should select every shard'
echo "ci-shards: $(wc -l < ../expected | tr -d ' ') test files in $(wc -l < ../all | tr -d ' ') shards, selection checked"

#!/bin/bash
# Divide the test files into fixed shards and choose the shards a change needs.
#   ci-shards.sh all             every shard name
#   ci-shards.sh files NAME[:programs | :others]...
#                                the test files of these shards, all of them or
#                                only those that start a release program or not
#   ci-shards.sh select COMMIT   shards affected since COMMIT
# A shard always runs whole. Blood links tests in batches, and a new subset of
# files would compile most of its objects again. When a change cannot be
# attributed to packages, select prints every shard.
set -euo pipefail
export LC_ALL=C
cd "$(dirname "$0")/.."

all_shards() {
    printf '%s\n' host-1 host-2 host-3 host-4 host-5 host-6 desktop-1 desktop-2 \
        packages-1 packages-2 packages-3 packages-4 packages-5 packages-6 packages-7 tools-1
}

# Print "shard<TAB>file". scripts/ci-shards.tsv places the slow files. Every
# other file, including a new one, gets a shard from a hash of its path.
assign() {
    git grep -l -E '^[[:space:]]*(test|property|bench)[[:space:]]' -- '*.blood' |
        awk -v shards="$(all_shards | tr '\n' ' ')" '
        BEGIN {
            n = split(shards, names, " ")
            for (i = 1; i <= n; i++) { split(names[i], p, "-"); size[p[1]]++ }
            for (i = 1; i < 256; i++) code[sprintf("%c", i)] = i
            while ((getline line < "scripts/ci-shards.tsv") > 0) {
                split(line, f, "\t")
                placed[f[1]] = f[2]
            }
        }
        {
            group = "tools"
            if ($0 ~ /^packages\//) group = "packages"
            if ($0 ~ /^packages\/host\//) group = "host"
            if ($0 ~ /^apps\/desktop\//) group = "desktop"
            shard = placed[$0]
            if (shard == "") {
                h = 7
                for (i = 1; i <= length($0); i++) h = (h * 131 + code[substr($0, i, 1)]) % 1000003
                shard = group "-" (h % size[group] + 1)
            }
            print shard "\t" $0
        }'
}

# Print the test files that start a release program. Two packages do so from
# shared helpers, so their files need not name a program themselves.
program_files() {
    git grep -l -E 'BLOODYWERK_([A-Z]+_)?TEST_BIN|BLOODYWERK_TEST_WORKER|BLOODYWERK_TERMINAL_WORKER|BLOODYWERK_CLAUDELOOP_BIN' -- '*.blood' || true
    git ls-files 'apps/cli/*.blood' 'packages/terminalhost/*.blood'
}

everything() {
    echo "Every shard: $1" >&2
    all_shards
    exit 0
}

# Print "package<TAB>local dependency" from the manifests.
edges() {
    local file
    git ls-files '*package.blood' | while read -r file; do
        printf '\001%s\n' "${file%/package.blood}"
        sed 's,//.*,,' "$file"
    done | awk '
        /^\001/ { dir = substr($0, 2); dirs[++n] = dir; next }
        { text[dir] = text[dir] " " $0 }
        END {
            for (i = 1; i <= n; i++) {
                if (!match(text[dirs[i]], /Package[ ]*\{[ ]*name:[ ]*"[^"]+"/)) exit 1
                split(substr(text[dirs[i]], RSTART, RLENGTH), q, "\"")
                home[q[2]] = dirs[i]
            }
            for (i = 1; i <= n; i++) {
                rest = text[dirs[i]]
                while (match(rest, /Dep[ ]*\{[^}]*\}/)) {
                    dep = substr(rest, RSTART, RLENGTH)
                    rest = substr(rest, RSTART + RLENGTH)
                    if (dep ~ /source:/) continue
                    split(dep, q, "\"")
                    if (!(q[2] in home)) exit 1
                    print dirs[i] "\t" home[q[2]]
                }
            }
        }'
}

# Tests also read files of other packages without a declared dependency. Print
# the packages with a string that ends in this path or in a folder above it.
readers() {
    local path=$1 tail
    while [[ $path == */* ]]; do
        tail=${path#*/}
        { git grep -l -F -e "$path\"" -e "$path/\"" -e "\"../$tail\"" -e "\"../$tail/\"" -- '*.blood' || true; }
        path=${path%/*}
    done | cut -d/ -f1,2
}

# Every package that builds such a path at run time, and the repository tools.
# Their inputs are unknown, so any change affects them.
open_readers() {
    { git grep -l -E '"(\.\./)+(packages|apps|tools)/?"|"(\.\./)*(packages|apps|tools)/\$|"\.\./\$' -- '*.blood' || true; } | cut -d/ -f1,2
    git ls-files 'tools/*/package.blood' | cut -d/ -f1,2
}

select_shards() {
    local base=$1 file owner graph changed='' affected
    git cat-file -e "$base^{commit}" 2>/dev/null || everything 'the compared commit is unavailable'
    graph=$(edges | sort -u) || everything 'the package graph could not be read'
    while IFS= read -r file; do
        [ -n "$file" ] || continue
        owner=$(printf '%s\n' "$file" | cut -d/ -f1,2)
        case "$file" in
            packages/*/*|apps/*/*|tools/*/*)
                [ -f "$owner/package.blood" ] || everything "$file has no package"
                changed="$changed $owner $(readers "$file" | tr '\n' ' ')" ;;
            parity/*)
                # The inventory job always checks these files. Only the tools
                # may read them, otherwise their readers are unknown.
                if git grep -q -E '(^|[^a-z_-])parity(/[a-z]|")' -- 'packages/*.blood' 'apps/*.blood'; then
                    everything "$file may be read outside tools"
                fi
                changed="$changed tools" ;;
            docs/*.md)
                if git grep -q -F "$file" -- '*.blood'; then everything "$file is read by Blood code"; fi ;;
            *) everything "$file is outside the packages" ;;
        esac
    done < <(git diff --name-only --no-renames "$base" HEAD)
    [ -z "$changed" ] || changed="$changed $(open_readers | tr '\n' ' ')"
    affected=$(printf '%s\n' "$graph" | awk -F'\t' -v start="$changed" '
        { from[NR] = $1; to[NR] = $2 }
        END {
            n = split(start, s, " ")
            if (!n) exit
            for (i = 1; i <= n; i++) hit[s[i]] = 1
            do {
                grew = 0
                for (i = 1; i <= NR; i++)
                    if (!(from[i] in hit) && to[i] in hit) { hit[from[i]] = 1; grew = 1 }
            } while (grew)
            for (d in hit) print d
        }' | sort)
    echo "Affected packages: ${affected:-none}" | tr '\n' ' ' >&2
    echo >&2
    assign | awk -F'\t' -v affected="$(printf '%s' "$affected" | tr '\n' ' ')" '
        BEGIN { n = split(affected, a, " "); for (i = 1; i <= n; i++) hit[a[i]] = 1 }
        { split($2, p, "/"); if ((p[1] "/" p[2]) in hit) print $1 }' | sort -u
}

case "${1:-}" in
    all) all_shards ;;
    files)
        shift
        [ "$#" -gt 0 ] || { echo 'Name at least one shard.' >&2; exit 2; }
        for name in "$@"; do
            shard=${name%:programs}
            shard=${shard%:others}
            all_shards | grep -Fxq -- "$shard" || { echo "Unknown shard $name" >&2; exit 2; }
        done
        assign | awk -F'\t' -v wanted="$*" -v programs="$(program_files | tr '\n' ' ')" '
            BEGIN {
                n = split(wanted, w, " "); for (i = 1; i <= n; i++) want[w[i]] = 1
                n = split(programs, p, " "); for (i = 1; i <= n; i++) starts[p[i]] = 1
            }
            $1 in want || ($1 ($2 in starts ? ":programs" : ":others")) in want { print $2 }' ;;
    select) select_shards "${2:?Give the commit to compare with}" ;;
    *) echo 'Usage: ci-shards.sh all | files NAME[:programs | :others]... | select COMMIT' >&2; exit 2 ;;
esac

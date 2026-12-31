#!/bin/bash
# GitHub keeps 10 GB of caches for the repository and drops the least recently
# used ones. Delete the older copies of each cache of main, so new copies never
# push out one that is still in use. Names end in the number of the run.
set -euo pipefail
api="repos/$GITHUB_REPOSITORY/actions/caches"
gh api --paginate "$api?ref=refs/heads/main&per_page=100" \
    --jq '.actions_caches[] | [.created_at, .id, .size_in_bytes, .key] | @tsv' | sort -r |
    awk -F'\t' '{ name = $4; sub(/-[0-9]+$/, "", name) }
        name != $4 { print (seen[name]++ ? "old" : "keep") "\t" $2 "\t" $3 "\t" $4 }' > "$RUNNER_TEMP/caches"
awk -F'\t' '{ size[$1] += $3; n[$1]++ } END { for (k in n) printf "%s: %d caches, %.1f GB\n", k, n[k], size[k] / 1e9 }' "$RUNNER_TEMP/caches"
awk -F'\t' '$1 == "old" { print $2 }' "$RUNNER_TEMP/caches" | while read -r id; do
    # Another run may have deleted it first.
    gh api -X DELETE "$api/$id" > /dev/null || echo "Cache $id was already gone."
done

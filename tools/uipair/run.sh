#!/bin/bash
# Launch glue only. Desktop events, original test execution and comparison
# are in desktop.ui_evidence.pair. Use the same queue across isolated homes.
set -euo pipefail
umask 077
cd "$(dirname "$0")/../.."
repo=$(pwd -P)
queue=${BW_UI_PAIR_QUEUE:-"$repo/scripts/build-queue.sh"}
node=/opt/homebrew/opt/node@24/bin
path="$node:/usr/bin:/bin:/usr/sbin:/sbin"
if [[ $(uname -sm) != "Darwin arm64" || ! -x "$node/node" || ! -x "$node/corepack" || ! -x /usr/bin/sandbox-exec ]]; then
    echo 'Use macOS arm64 with Homebrew node@24, Corepack and sandbox-exec.' >&2
    exit 2
fi
queue_dir=$("$queue" --directory)

pin=81ba23b4a2e256d3b30e9b628ad0676ee753e8ae
tree=a18ea41e878b288922123218c380c0aaa392f92d
test "$(cat upstream/werk.rev)" = "$pin"
test "$(cat upstream/tree)" = "$tree"
root=$(mktemp -d /private/tmp/werk-ui.XXXXXXXX)
dest="$repo/build/ui-pair/${root##*/}"
# Apply the launch restrictions to both renderers and all of their children.
profile='(version 1)
(allow default)
(deny file-read* file-write* (subpath "/Users") (subpath "/Volumes")
    (subpath "/Library/Keychains") (subpath "/System/Library/Keychains"))
(deny process-exec (literal "/usr/bin/security") (literal "/usr/bin/open")
    (literal "/usr/bin/osascript") (literal "/usr/bin/ipcrm"))
(deny mach-lookup (global-name "com.apple.securityd")
    (global-name "com.apple.securityd.xpc") (global-name "com.apple.secd")
    (global-name "com.apple.cfprefsd.agent"))
(deny network-outbound (remote ip "*:*"))
(allow network-outbound (remote ip "localhost:*"))'
git_env=(GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0)
# The Blood driver runs werkctl cleanup on every normal exit. Also ask the
# stock launcher to stop its own task if the verifier was interrupted.
dispose() {
    if [[ -d "$root/run" && ! -e "$root/evidence/report.json" && ! -e "$dest/report.json" ]]; then
        (cd "$root/werk" && env -i PATH="$path" HOME="$root/werk-home" CFFIXED_USER_HOME="$root/werk-home" \
            TMPDIR="$root/werk-home/tmp/" "${git_env[@]}" LOOPCTL_STATE_ROOT="$root/run" \
            /usr/bin/sandbox-exec -p "$profile" "$node/node" .agents/skills/verify-werk/werkctl.mjs cleanup >/dev/null) || \
            echo 'Check the failed task for a Werk cleanup error.' >&2
    fi
    rm -rf "$root"
}
trap dispose EXIT
trap 'exit 1' HUP INT TERM
mkdir -p "$root"/{deps/tmp,compiler/tmp,bin,native-home/tmp,werk}
prep=(env -i PATH="$path" HOME="$root/deps" CFFIXED_USER_HOME="$root/deps" TMPDIR="$root/deps/tmp/" \
    "${git_env[@]}" CI=1 DO_NOT_TRACK=1 npm_config_audit=false npm_config_fund=false COREPACK_ENABLE_DOWNLOAD_PROMPT=0)
build() {
    env -i PATH="$repo/.local/toolchain:$path" HOME="$root/compiler" CFFIXED_USER_HOME="$root/compiler" \
        TMPDIR="$root/compiler/tmp/" "${git_env[@]}" BLOOD_NO_VERDICT_CACHE=1 BW_BUILD_QUEUE="$queue_dir" "$queue" "$@"
}

# Source provenance. No remote is added to either repository.
revision=$("${prep[@]}" git rev-parse --verify HEAD)
if [[ -n $("${prep[@]}" git status --porcelain --untracked-files=normal) ]]; then revision="$revision-dirty"; fi
printf '%s\n' "$revision" > "$root/revision"
cp apps/desktop/pane_layout_tests.blood "$root/pane_layout_tests.blood"
"${prep[@]}" git init -q --bare "$root/source.git"
"${prep[@]}" git -C "$root/source.git" -c core.hooksPath=/dev/null fetch --quiet --no-tags --no-recurse-submodules \
    --depth=1 https://github.com/n8n-io/werk.git "$pin"
test "$("${prep[@]}" git -C "$root/source.git" rev-parse FETCH_HEAD)" = "$pin"
test "$("${prep[@]}" git -C "$root/source.git" rev-parse "$pin^{tree}")" = "$tree"
"${prep[@]}" git -C "$root/source.git" archive "$pin" | /usr/bin/tar -xf - -C "$root/werk"

build ./scripts/bootstrap.sh
build blood pkg fetch
build blood --frozen build desktop.main --dev -o "$root/bin/BloodyWerk"
build blood --frozen build werkcli.main --dev -o "$root/bin/werk"
build blood --frozen build terminalhost.worker.main --dev -o "$root/bin/bloodywerk-terminal"
build blood --frozen build desktop.ui_evidence.pair.main --dev -o "$root/bin/pair-ui"
build blood --frozen --json test apps/desktop --engine native --timeout 90 \
    -k 'a terminal above chat does not prevent reuse of the full-height browser on the right' > "$root/native.json"

# Use the pinned package manager and lock. Only these two stock dependency
# installers are needed by the official harness on Apple Silicon.
(
    cd "$root/werk"
    "$queue" "${prep[@]}" corepack pnpm --filter @n8n-werk/desktop... --filter n8n-werk install \
        --ignore-scripts --frozen-lockfile --network-concurrency=5 --child-concurrency=1 --reporter=append-only
    "${prep[@]}" node node_modules/.pnpm/@embedded-postgres+darwin-arm64@*/node_modules/@embedded-postgres/darwin-arm64/scripts/hydrate-symlinks.js
    "${prep[@]}" node apps/desktop/node_modules/electron/install.js
)
rc=0
(
    cd "$root" || exit 2
    "$queue" env -i PATH="$path" HOME="$root/native-home" CFFIXED_USER_HOME="$root/native-home" \
        TMPDIR="$root/native-home/tmp/" BLOODYWERK_HOME="$root/native-home/profile" BLOODYWERK_TERMINAL_TIMEOUT_MS=120000 \
        "${git_env[@]}" SHELL=/bin/sh LC_ALL=C /usr/bin/sandbox-exec -p "$profile" ./bin/pair-ui
) || rc=$?
if [[ $rc -ne 0 && $rc -ne 3 ]]; then exit "$rc"; fi
test -s "$root/evidence/report.json"
mkdir -p "$repo/build/ui-pair"
test ! -e "$dest"
mv "$root/evidence" "$dest"
printf 'Review %s/README.md\n' "$dest"
exit "$rc"

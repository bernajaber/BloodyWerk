#!/bin/bash
# Launch the pinned test runners in disposable directories. The selection,
# verdict interpretation, evidence and baseline checks live in Blood.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
case "${1:-run}" in
  verify|run|incremental|reference|--from-build) mode=${1:-run} ;;
  *) echo 'Usage: ./scripts/parity.sh [verify | run | incremental | reference | --from-build]' >&2; exit 2 ;;
esac
case "$(uname -s)" in
  Darwin) platform=macos ;;
  Linux) platform=linux ;;
  *) echo 'Use a supported native test runner.' >&2; exit 2 ;;
esac
root=$(pwd -P)
pin=$(cat upstream/werk.rev)
revision=$(git rev-parse --verify HEAD)
tmp=$(mktemp -d /tmp/bw-pair.XXXXXXXX)
tmp=$(cd "$tmp" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' INT TERM HUP
export PATH="$root/.local/toolchain:$PATH"
if [ "$platform" = linux ] && [ -x "$root/.local/linux-wgpu/bin/clang" ]; then
    export BLOOD_CC="$root/.local/linux-wgpu/bin/clang"
fi

./scripts/upstream.sh verify
# Build the small tools consecutively under one queue ticket. Release the
# ticket before extracting the reference or installing dependencies.
./scripts/build-queue.sh sh -ec '
    for tool in caseindex pairwerk parityreport; do
        blood --frozen build "$tool.main" --dev -o "$1/$tool"
    done
    if [ "$2" = verify ]; then
        blood --frozen build casebook.main --dev -o "$1/casebook"
    fi
' parity-tools "$tmp" "$mode"
mkdir -p "$tmp/run" "$tmp/home" "$tmp/tmp" "$tmp/ref"
mirror="$root/.local/werk.git"
git -C "$mirror" archive "$pin" | tar -xf - -C "$tmp/ref"
# Verify the actual files the reference imports. No checkout hooks, developer
# index changes, submodules or installation scripts are needed.
reference_git() {
    GIT_INDEX_FILE="$tmp/source-index" git --git-dir="$mirror" --work-tree="$tmp/ref" \
        -c core.autocrlf=false -c core.filemode=true -c core.fsmonitor=false "$@"
}
verify_reference() {
    reference_git diff --quiet --no-ext-diff --no-textconv "$pin" --
    "$tmp/caseindex" verify "$tmp/ref"
}
reference_git read-tree "$pin"
verify_reference
"$tmp/pairwerk" plan "$tmp/run" "$platform"
if [ "$mode" = verify ]; then
    # Extraction checks the pinned blobs, produces no execution evidence,
    # and keeps upstream test values out of the public report.
    "$tmp/casebook" summary "$tmp/ref"
    exit 0
fi
check_checkout() {
    if [ "$(git rev-parse HEAD)" != "$revision" ] ||
        [ -n "$(git status --porcelain --untracked-files=normal -- apps packages tools parity scripts upstream workspace.blood package.lock)" ]; then
        echo 'Run comparisons on one committed revision. The tested sources changed or have uncommitted files.' >&2
        exit 1
    fi
}
check_checkout
node=$(command -v node)
node=$(cd "$(dirname "$node")" && pwd -P)/$(basename "$node")
"$node" --version > "$tmp/run/node.txt"
if [ "$(cat "$tmp/run/node.txt")" != v24.22.3 ]; then
    echo 'The pinned Werk runner uses Node 24.22.3.' >&2
    exit 1
fi
# Include the binary and runtime metadata. Some package managers use a
# small launcher that loads most of Node from a separate shared library.
if [ "$platform" = macos ]; then
    isolation=sandbox-exec
    otool -L "$node" | awk '$1 ~ /libnode[.]/ { print $1 }' > "$tmp/libnode"
else
    isolation=bwrap
    ldd "$node" | awk '/libnode[.]/ && $2 == "=>" { print $3 }' > "$tmp/libnode"
fi
# Give fixtures only the two non-Node commands they request outside the
# stock system PATH. On macOS use the selected Git directly so an Xcode
# launcher cannot present a developer-tools installation dialog.
mkdir "$tmp/bin"
rg_bin=$(command -v rg) || { echo 'Install ripgrep for file-search reference tests.' >&2; exit 1; }
git_bin=/usr/bin/git
if [ "$platform" = macos ]; then
    if [ -x /opt/homebrew/opt/git/bin/git ]; then git_bin=/opt/homebrew/opt/git/bin/git
    elif [ -x /Library/Developer/CommandLineTools/usr/bin/git ]; then git_bin=/Library/Developer/CommandLineTools/usr/bin/git
    fi
fi
cp "$rg_bin" "$tmp/bin/rg"
# The upstream local-box provider passes only a machine's usual shell
# environment to its subprocesses. Keep nested clones on the same isolated
# Git configuration even when those subprocesses drop the parent's flags.
ln -s "$git_bin" "$tmp/bin/git.real"
cat > "$tmp/bin/git" <<'SH'
#!/bin/sh
export GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file GIT_TERMINAL_PROMPT=0
exec "${0%/*}/git.real" "$@"
SH
chmod 700 "$tmp/bin/git"
# Script fixtures invoke node by name. Their subprocesses must use the
# same verified runtime as the test runner, including inside bubblewrap.
if [ "$platform" = linux ]; then
    ln -s /runtime/node "$tmp/bin/node"
    # initdb and Git resolve the unprivileged namespace user by ID. Do
    # not expose host accounts or any other account database.
    printf 'test:x:%s:%s:Fixture:/tmp/h:/bin/sh\n' "$(id -u)" "$(id -g)" > "$tmp/passwd"
    printf 'test:x:%s:\n' "$(id -g)" > "$tmp/group"
else
    ln -s "$node" "$tmp/bin/node"
fi
# Werk removes the Git refs of squashed turns in the background. Its snapshot
# test lists those refs at once, so the two Git processes race. Make the list
# wait for removals that already started. Hide no failure: a ref that stays
# after its removal ends is still listed, and the original assertion fails.
cat > "$tmp/bin/settle-turn-refs.mjs" <<'JS'
import childProcess from 'node:child_process';
import {syncBuiltinESMExports} from 'node:module';
import {promisify} from 'node:util';

const execFile = childProcess.execFile;
const run = execFile[promisify.custom];
const removals = new Set();
const wrapped = (...args) => execFile(...args);
wrapped[promisify.custom] = (file, args, options) => {
    const turns = file === 'git' && args.at(-1).startsWith('refs/rokura-turns/');
    if (turns && args.includes('for-each-ref')) {
        return Promise.allSettled(removals).then(() => run(file, args, options));
    }
    const result = run(file, args, options);
    if (turns && args.includes('update-ref') && args.includes('-d')) {
        removals.add(result);
        const settled = () => removals.delete(result);
        result.then(settled, settled);
    }
    return result;
};
childProcess.execFile = wrapped;
syncBuiltinESMExports();
JS
# Werk's CI starts a PostgreSQL server for the multi-host suite and gives its
# address in LOOP_TEST_PG_URL. Start the server that Werk itself ships, with
# Werk's own code, for that one test file. It is on loopback, holds no data
# and stops with the file. The original fixture still starts its own server.
cat > "$tmp/bin/postgres-server.mjs" <<'JS'
import {mkdtemp, rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {pathToFileURL} from 'node:url';

// Only the process that runs the test file needs the server.
if (process.env.NODE_TEST_CONTEXT) {
    const {after} = await import('node:test');
    const source = join(process.cwd(), 'packages/host/src/data/pg/local-pg.ts');
    const {startEmbeddedPostgres} = await import(pathToFileURL(source).href);
    const databaseDir = await mkdtemp(join(tmpdir(), 'reference-pg-'));
    const server = await startEmbeddedPostgres({databaseDir, persistent: false});
    process.env.LOOP_TEST_PG_URL = server.url;
    after(async () => {
        await server.stop();
        await rm(databaseDir, {recursive: true, force: true});
    });
}
JS
if [ "$platform" = linux ]; then helpers=/runtime/bin
else helpers="$tmp/bin"; fi
# Keep the network limited to in-process fixtures and loopback. Stock Werk's
# persistence tests require fdatasync, which Node --permission disables.
run_reference() (
    local folder=$1 source_file=$2
    shift 2
    # The original MCP replacement test creates an ordinary file and
    # expects the process default of 0644. Only this private child gets
    # that default. Its profile and output files were opened under 077.
    if [ "$source_file" = packages/mcp/test/mcp.test.ts ]; then umask 022; fi
    if [ "$platform" = macos ]; then
        env -i ${tsx_env[@]+"${tsx_env[@]}"} HOME="$folder/h" TMPDIR="$folder/t" USER=test LC_ALL=C TZ=UTC PATH="$tmp/bin:/usr/bin:/bin" \
            GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file GIT_TERMINAL_PROMPT=0 \
            /usr/bin/sandbox-exec -D BIN="$tmp/bin" -D BASE="$tmp" -D REF="$tmp/ref" -D RUN="$folder" -D NODE="$node" \
            -f "$root/scripts/reference-macos.sb" "$node" "$@"
    else
        # Bubblewrap brings up only loopback in this network namespace.
        # The runtime, pinned repository and Git are read-only. The home and
        # temporary filesystem are private even if a child clears its env.
        /usr/bin/bwrap --die-with-parent --new-session --unshare-all --unshare-user \
            --disable-userns --cap-drop ALL --clearenv --ro-bind /usr /usr \
            --ro-bind /lib /lib --ro-bind-try /lib64 /lib64 --ro-bind /bin /bin \
            --dev /dev --tmpfs /dev/shm --proc /proc --ro-bind /etc/hosts /etc/hosts \
            --ro-bind "$tmp/passwd" /etc/passwd --ro-bind "$tmp/group" /etc/group \
            --ro-bind-try /etc/nsswitch.conf /etc/nsswitch.conf --ro-bind-try /etc/ld.so.cache /etc/ld.so.cache \
            --ro-bind "$tmp/bin" /runtime/bin --ro-bind "$node" /runtime/node --ro-bind "$tmp/ref" /ref --chdir /ref \
            --bind "$folder" /tmp --setenv HOME /tmp/h --setenv TMPDIR /tmp/t \
            ${tsx_mount[@]+"${tsx_mount[@]}"} --setenv PATH /runtime/bin:/usr/bin:/bin --setenv USER test --setenv TZ UTC --setenv LC_ALL C \
            --setenv GIT_CONFIG_NOSYSTEM 1 --setenv GIT_ALLOW_PROTOCOL file --setenv GIT_TERMINAL_PROMPT 0 \
            -- /runtime/node "$@"
    fi
)
# Run the selected tools once where the fixtures will run them. A tool that
# works in the user's shell can still fail there: the sandbox hides libraries
# in /nix/store, and a relocatable Git started through git.real looks for its
# templates beside that link, so new repositories have no .git/hooks.
check_tools() {
    local folder="$tmp/tools"
    mkdir "$folder" "$folder/h" "$folder/t"
    if ! (cd "$tmp/ref" && run_reference "$folder" tools -e '
        const { spawnSync } = require("node:child_process");
        const { existsSync } = require("node:fs");
        const [platform, rg, git] = process.argv.slice(1);
        const mac = platform === "macos";
        const run = (name, args) => {
            const r = spawnSync(name, args, { encoding: "utf8" });
            const why = r.error?.message ?? r.signal ?? "exit " + r.status;
            return { ok: r.status === 0, why: (why + "\n" + (r.stderr ?? "")).trim() };
        };
        const reject = (text, why) => { console.error(text + "\n" + why); process.exitCode = 1; };
        const search = run("rg", ["--version"]);
        if (!search.ok) reject("ripgrep from " + rg + " cannot run in the reference sandbox. " + (mac
            ? "Install it with: brew install ripgrep. A Nix build does not work here. Put the new rg first in PATH."
            : "Install the ripgrep package of this distribution and put its rg first in PATH."), search.why);
        const repo = process.env.TMPDIR + "/repo";
        const init = run("git", ["init", "-q", repo]);
        if (!init.ok || !existsSync(repo + "/.git/hooks")) reject("Git from " + git + (init.ok
            ? " creates repositories without .git/hooks in the reference sandbox. "
            : " cannot run in the reference sandbox. ") + (mac
            ? "Install it with: brew install git."
            : "Reinstall the git package of this distribution, including its templates."), init.why);
    ' "$platform" "$rg_bin" "$git_bin" < /dev/null > "$folder/log" 2>&1); then
        cat "$folder/log" >&2
        echo 'The reference tools failed their check. No tests ran. See "Reference tools" in tools/pairwerk/README.md.' >&2
        exit 1
    fi
}
check_tools
runtime_info() {
        if [ "$platform" = linux ]; then printf '%s %s\n' "$(id -u)" "$(id -g)"; fi
        shasum -a 256 < "$node"
        shasum -a 256 < "$tmp/bin/git"
        shasum -a 256 < "$tmp/bin/git.real"
        shasum -a 256 < "$tmp/bin/rg"
        "$tmp/bin/git" --version
        "$tmp/bin/rg" --version
        env -i PATH="$PATH" HOME="$tmp/home" "$node" -p 'JSON.stringify(process.versions)'
        while IFS= read -r library; do
            case "$library" in
                @rpath/*|@loader_path/*|@executable_path/*) library="$(dirname "$node")/../lib/$(basename "$library")" ;;
            esac
            shasum -a 256 < "$library" || exit 1
        done < "$tmp/libnode"
}
runtime_hash=$(runtime_info | shasum -a 256 | cut -d' ' -f1)
printf '%s\t%s\t%s\t%s\t12.4.2\t%s\t%s\n' "$platform" "$(uname -m)" "$(uname -r)" \
    "$runtime_hash" "$isolation" "$(shasum -a 256 < "/usr/bin/$isolation" | cut -d' ' -f1)" > "$tmp/run/runtime.tsv"
cache=.local/reference-cache
scheduled="$tmp/run/plan.tsv"
if [ "$mode" = incremental ]; then
    "$tmp/pairwerk" cache-restore "$platform" "$tmp/run" "$cache"
    "$tmp/pairwerk" shards "$tmp/run" pending
    scheduled="$tmp/run/pending.tsv"
else
    "$tmp/pairwerk" shards "$tmp/run"
fi
if [ "$mode" != --from-build ] && [ "$mode" != reference ]; then
    if [ "$platform" = linux ]; then
        ./scripts/linux/setup.sh
        export BLOOD_CC="$root/.local/linux-wgpu/bin/clang"
    fi
    # The remote-storage burst case starts the actual server as well.
    ./scripts/build-queue.sh ./scripts/build.sh cli
    ./scripts/build-queue.sh ./scripts/build.sh server
fi
if [ "$mode" != reference ]; then
    test -x build/bin/werk
    test -x build/bin/bloodywerk-terminal
    test -x build/bin/bloodywerk-server
fi
# Do not propagate the local npm config, a CI token or the user's profile.
install_reference() {
    env -i HOME="$tmp/home" TMPDIR="$tmp/tmp" CI=true PATH="$PATH" "$@"
}
# The pinned terminal tests import node-pty eagerly. Its npm tarball has
# no Linux binary. Compile just its reviewed Unix target with the bundled
# Node headers, inside an offline namespace. No install hooks or downloads.
prepare_linux_pty() (
    local pkg="$tmp/ref/node_modules/.pnpm/node-pty@1.1.0/node_modules/node-pty"
    local napi="$tmp/ref/node_modules/.pnpm/node-addon-api@7.1.1/node_modules/node-addon-api"
    local headers
    headers=$(cd "$(dirname "$(readlink -f "$node")")/../include/node" && pwd -P)
    [ -f "$headers/node_api.h" ] && [ -f "$napi/napi.h" ] || exit 1
    cd "$pkg"
    [ "$(pwd -P)" = "$pkg" ] && [ ! -L src ] && [ ! -L src/unix ] && [ ! -L src/unix/pty.cc ] || exit 1
    printf '%s  src/unix/pty.cc\n' 5e1005d6bdcfbe97b486ee415419fe7adae99035047f07340fbad36419e0bae6 | shasum -a 256 -c -
    mkdir build build/Release
    /usr/bin/bwrap --die-with-parent --new-session --unshare-all --unshare-user \
        --disable-userns --cap-drop ALL --clearenv --setenv PATH /usr/bin:/bin \
        --ro-bind /usr /usr --ro-bind /lib /lib --ro-bind-try /lib64 /lib64 --ro-bind /bin /bin \
        --dev /dev --proc /proc --tmpfs /tmp --ro-bind "$headers" /node --ro-bind "$napi" /napi \
        --ro-bind "$pkg/src/unix" /src --bind "$pkg/build/Release" /out --chdir /tmp \
        -- /usr/bin/g++ -std=c++17 -O2 -Wall -fPIC -shared -pthread -D_FORTIFY_SOURCE=2 \
            -DNODE_GYP_MODULE_NAME=pty -DNAPI_CPP_EXCEPTIONS -I/node -I/napi /src/pty.cc -lutil -o /out/pty.node
    [ -s build/Release/pty.node ]
)
# pnpm skips lifecycle scripts. The pinned Linux archive ships its shared
# libraries without links. Prepare those links before the reference is
# mounted read-only, using only the reviewed names from pg-symlinks.json.
prepare_linux_postgres() (
    cd "$1"
    [ "$(pwd -P)" = "$1" ] && [ ! -L lib ] && [ ! -L pg-symlinks.json ] || exit 1
    printf '%s  pg-symlinks.json\n' 4d6f8c95e9e50784db1a50339a33202f6908c7f1dd71636e9315c16ed33a88ba | shasum -a 256 -c -
    cd lib
    for source in libecpg.so.6.17 libecpg_compat.so.3.17 libicudata.so.60.2 libicui18n.so.60.2 \
        libicuuc.so.60.2 libpgtypes.so.3.17 libpq.so.5.17; do
        [ -f "$source" ] && [ ! -L "$source" ] || exit 1
        for target in "${source%.*}" "${source%.*.*}"; do
            if [ -L "$target" ]; then
                [ "$(readlink "$target")" = "$source" ] || exit 1
            else
                [ ! -e "$target" ] || exit 1
                ln -s "$source" "$target"
            fi
        done
    done
)
if [ -s "$scheduled" ]; then (
    cd "$tmp"
    install_reference npm install --prefix "$tmp/pm" --ignore-scripts --no-audit --no-fund pnpm@12.4.2
    cd "$tmp/ref"
    install_reference "$tmp/pm/node_modules/.bin/pnpm" install --frozen-lockfile --ignore-scripts
); fi
if [ "$platform" = linux ]; then
    if grep -Fq $'\tapps/desktop/test/terminals.test.ts\t' "$scheduled"; then
        prepare_linux_pty
    fi
    if [ -s "$scheduled" ] && [ "$(uname -m)" = x86_64 ]; then
        prepare_linux_postgres "$tmp/ref/node_modules/.pnpm/@embedded-postgres+linux-x64@17.12.0-beta.19/node_modules/@embedded-postgres/linux-x64/native"
    fi
elif [ -s "$scheduled" ]; then
    # Werk connects to its ephemeral database over loopback. Keep initdb
    # from creating a second listener and lock file in the shared /tmp.
    # Replace the sample in this disposable installation only. pnpm may
    # hard-link package files to its content-addressed store.
    for sample in "$tmp/ref"/node_modules/.pnpm/@embedded-postgres+darwin-*/node_modules/@embedded-postgres/darwin-*/native/share/postgresql/postgresql.conf.sample; do
        [ -f "$sample" ] || continue
        cat "$sample" > "$sample.bw"
        printf "\nunix_socket_directories = ''\n" >> "$sample.bw"
        mv "$sample.bw" "$sample"
    done
fi
verify_reference

run_module() {
    local module=$1 key source pattern profile test_isolation started=$SECONDS count=0
    printf 'Starting %s reference fixtures\n' "$module"
    while IFS=$'\t' read -r key source pattern; do
        profile=$(mktemp -d "$tmp/p.XXXXXXXX")
        mkdir "$profile/h" "$profile/t"
        (
            cd "$tmp/ref"
            result=0
            # These renderer harnesses replace Electron or the host with
            # deterministic test doubles. Resolve their renderer aliases
            # from the immutable source tree only.
            set --
            test_isolation=none
            tsx_env=()
            late=()
            tsx_mount=()
            case "$source" in
                apps/desktop/test/account-manager.test.ts|apps/desktop/test/window-bounds.test.ts)
                    # The CommonJS desktop imports host canvas assets. Let
                    # Node install Werk's raw hooks in the test process.
                    # The child's namedExports deprecation would become a
                    # diagnostic TAP record on stdout. Preserve strict TAP
                    # parsing and all test names, results, plans and exits.
                    test_isolation=process
                    set -- --experimental-test-module-mocks --disable-warning=DeprecationWarning
                    ;;
                apps/desktop/test/preview.test.ts|apps/desktop/test/browser-navigation.test.ts|\
                apps/desktop/test/cli-install.test.ts|apps/desktop/test/dev-data.test.ts|apps/desktop/test/keep-awake.test.ts|apps/desktop/test/updater.test.ts)
                    set -- --experimental-test-module-mocks
                    ;;
                packages/host/test/thread-snapshots.test.ts)
                    set -- --import "$helpers/settle-turn-refs.mjs"
                    ;;
                packages/host/test/pg-multi-host.test.ts)
                    # The server helper runs only in a separate test process.
                    # It imports Werk's TypeScript, so it loads after tsx.
                    test_isolation=process
                    late=(--import "$helpers/postgres-server.mjs")
                    ;;
                apps/desktop/test/started-project.test.ts)
                    tsx_env=(TSX_TSCONFIG_PATH=apps/desktop/tsconfig.web.json)
                    tsx_mount=(--setenv TSX_TSCONFIG_PATH apps/desktop/tsconfig.web.json)
                    ;;
                apps/desktop/test/review-drafts.test.ts|apps/desktop/test/voice-realtime-clients.test.ts|\
                apps/desktop/test/voice-shortcut.test.ts|apps/desktop/test/view-cover.test.ts)
                    if [ "$source" = apps/desktop/test/view-cover.test.ts ]; then test_isolation=process; fi
                    set -- --experimental-test-module-mocks
                    tsx_env=(TSX_TSCONFIG_PATH=apps/desktop/tsconfig.web.json)
                    tsx_mount=(--setenv TSX_TSCONFIG_PATH apps/desktop/tsconfig.web.json)
                    ;;
            esac
            run_reference "$profile" "$source" "$@" --disable-warning=ExperimentalWarning --disable-warning=MODULE_TYPELESS_PACKAGE_JSON \
                --import tsx --import ./packages/host/raw-loader.mjs ${late[@]+"${late[@]}"} --test --test-timeout=30000 \
                "--test-isolation=$test_isolation" --test-reporter=tap "--test-name-pattern=$pattern" "$source" \
                < /dev/null > "$profile/result.tap" 2> "$profile/diagnostics" || result=$?
            # Node inspects its standard descriptors on startup. Keep them
            # in this sandbox until the child exits, then collect the TAP.
            mv "$profile/result.tap" "$tmp/run/$key.tap"
            printf '%s\n' "$result" > "$tmp/run/$key.exit"
            printf 'Reference exit %s  %s\n' "$result" "$source"
        )
        count=$((count + 1))
    done < "$tmp/run/$module.tsv"
    printf 'Completed %s reference fixtures (%s files, %s seconds)\n' "$module" "$count" "$((SECONDS - started))"
}
# Start the long host suite immediately. Both workers read the same
# immutable snapshot and own disjoint profiles and TAP files. Reap both
# before verifying or cleaning up the shared reference checkout.
(run_module host; run_module protocol) &
host_worker=$!
(run_module core; run_module desktop) &
core_worker=$!
failed=0
wait "$host_worker" || failed=1
wait "$core_worker" || failed=1
if [ "$failed" != 0 ]; then exit 1; fi
verify_reference
if [ "$mode" = incremental ]; then
    "$tmp/pairwerk" cache-store "$platform" "$tmp/run" "$cache"
fi

reference_exit=0
selected="$tmp/run/native.txt"
if [ "$mode" = reference ]; then
    # The test jobs of the same workflow run cover every other selected test.
    # Only this job has a disposable PostgreSQL, so its tests run here.
    records="build/evidence/$platform"
    mkdir -p "$records"
    "$tmp/pairwerk" save-reference "$platform" "$revision" "$tmp/run" "$records/reference.json" || reference_exit=$?
    # Print "FILE<TAB>NAMESPACE.TEST" for each selected test beside a fixture.
    git grep -lE '(pg_fixture|native_fixture|prepare_test_cluster)\(' -- '*_tests.blood' |
        while IFS= read -r file; do
            awk -v file="$file" '
                NR == FNR { selected[$0] = 1; next }
                /^namespace / { space = $2 }
                match($0, /^[ \t]*(test|property) "[^"]*"/) {
                    name = substr($0, RSTART, RLENGTH - 1)
                    name = space "." substr(name, index(name, "\"") + 1)
                    if (name in selected) print file "\t" name
                }' "$tmp/run/native.txt" "$file"
        done > "$tmp/database-tests"
    test -s "$tmp/database-tests"
    selected="$tmp/database-selection"
    cut -f2 "$tmp/database-tests" > "$selected"
    set -- --json --timeout 180 --engine native --exact $(cut -f1 "$tmp/database-tests" | sort -u)
else
    set -- --json --timeout 180 --engine native --exact --all-reaching
fi
while IFS= read -r name; do
    test -n "$name"
    set -- "$@" -k "$name"
done < "$selected"
export BLOOD_NO_VERDICT_CACHE=1
export BLOODYWERK_HOME="$tmp/native-profile"
if [ "$mode" != reference ]; then
    export BLOODYWERK_TEST_BIN="$root/build/bin/werk"
    export BLOODYWERK_TEST_WORKER="$BLOODYWERK_TEST_BIN"
    export BLOODYWERK_TERMINAL_WORKER="$root/build/bin/bloodywerk-terminal"
    export BLOODYWERK_SERVER_TEST_BIN="$root/build/bin/bloodywerk-server"
fi
# Do not accept a connection to an existing cluster. The two scratchpad
# groups require separate memory, file and real PostgreSQL observations.
unset BLOODYWERK_CLOUDSTORE_TEST_PSQL BLOODYWERK_CLOUDSTORE_TEST_CA BLOODYWERK_CLOUDSTORE_TEST_PASSWORD
unset BLOODYWERK_CLOUDSTORE_TEST_PORT BLOODYWERK_CLOUDSTORE_TEST_HYBRID
runner=(./scripts/test-native.sh)
if [ -n "${BLOODYWERK_HOSTSTORE_EMBEDDED_BIN:-}" ] || [ -n "${BLOODYWERK_HOSTSTORE_EMBEDDED_PSQL:-}" ]; then
    test -x "${BLOODYWERK_HOSTSTORE_EMBEDDED_BIN:?}/initdb"
    test -x "$BLOODYWERK_HOSTSTORE_EMBEDDED_BIN/postgres"
    test -x "${BLOODYWERK_HOSTSTORE_EMBEDDED_PSQL:?}"
elif [ "$platform" = macos ] && [ -x /opt/homebrew/opt/postgresql@17/bin/postgres ]; then
    export BLOODYWERK_HOSTSTORE_EMBEDDED_BIN=/opt/homebrew/opt/postgresql@17/bin
    export BLOODYWERK_HOSTSTORE_EMBEDDED_PSQL="$BLOODYWERK_HOSTSTORE_EMBEDDED_BIN/psql"
elif [ "$platform" = linux ] && [ -x /usr/lib/postgresql/17/bin/postgres ]; then
    export BLOODYWERK_HOSTSTORE_EMBEDDED_BIN=/usr/lib/postgresql/17/bin
    export BLOODYWERK_HOSTSTORE_EMBEDDED_PSQL="$BLOODYWERK_HOSTSTORE_EMBEDDED_BIN/psql"
elif command -v docker >/dev/null && command -v psql >/dev/null; then
    runner=(./packages/cloudstore/scripts/test-postgres.sh --paired-native)
else
    echo 'Missing disposable PostgreSQL 17 fixture. Paired scratchpad cases will remain incomplete.' >&2
fi
native_exit=0
./scripts/build-queue.sh "${runner[@]}" "$@" > "$tmp/run/native.json" || native_exit=$?
check_checkout
if [ "$mode" = reference ]; then
    "$tmp/pairwerk" save-native "$platform" "$revision" "$tmp/run/native.json" none "$records/native-database.json"
    # No pair selects these seven tests, and a container cannot run them.
    # Only this job has the server programs, so they must run and pass here.
    if [ -n "${BLOODYWERK_HOSTSTORE_EMBEDDED_BIN:-}" ]; then
        supervised_exit=0
        ./scripts/build-queue.sh ./scripts/test-native.sh packages/hoststore/postgres_supervised_tests.blood \
            --engine native --timeout 180 > "$tmp/supervised.log" 2>&1 || supervised_exit=$?
        cat "$tmp/supervised.log"
        if [ "$supervised_exit" != 0 ] ||
            ! grep -Eq '(^| )executed=7 passed=7 failed=0 skipped=0 refused=0( |$)' "$tmp/supervised.log"; then
            echo 'All 7 tests of the supervised PostgreSQL server must run and pass.' >&2
            native_exit=2
        fi
    else
        echo 'No PostgreSQL 17 server programs. The supervised server tests did not run.' >&2
    fi
    if [ "$native_exit" != 0 ] || [ "$reference_exit" != 0 ]; then
        echo 'A reference file or a database test failed. See the records above.' >&2
        exit 2
    fi
    exit 0
fi

# Only sanitized records are published. Keep the raw logs outside build/.
out="build/parity/$platform"
mkdir -p build/parity
if [ -e "$out" ]; then mv "$out" "$tmp/previous"; fi
comparison_exit=0
set -- compare "$platform" "$revision" "$tmp/run" "$out"
if [ "$mode" = incremental ]; then set -- "$@" "$cache"; fi
"$tmp/pairwerk" "$@" || comparison_exit=$?
"$tmp/parityreport" --platform "$platform" --revision "$revision" --evidence "$out/results.tsv" \
    --out "$out" --baseline parity/baseline.tsv
if [ "$native_exit" != 0 ] || [ "$comparison_exit" != 0 ]; then
    echo 'A reviewed pair failed or did not run. See the evidence in the report.' >&2
    exit 2
fi

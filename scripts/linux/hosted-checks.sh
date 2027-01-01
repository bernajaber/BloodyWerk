#!/bin/sh
# Only for the disposable GitHub-hosted Ubuntu VM. The local CI entry point
# never changes system policy. Keep user namespace creation private to the
# installed Bubblewrap launcher, including on Ubuntu 24.04 with AppArmor.
set -eu
cd "$(dirname "$0")/../.."
if [ "${GITHUB_ACTIONS:-}" != true ] || [ "${RUNNER_ENVIRONMENT:-}" != github-hosted ] ||
    [ "$(uname -s)" != Linux ] || [ "$(id -u)" -eq 0 ]; then
    echo 'Run scripts/ci.sh directly on local and self-hosted builders.' >&2
    exit 2
fi
probe_bubblewrap() {
    exec 3</usr
    /usr/bin/bwrap --die-with-parent --new-session --unshare-all --unshare-user \
        --disable-userns --cap-drop ALL --clearenv --ro-bind-fd 3 /usr \
        --ro-bind /lib /lib --ro-bind-try /lib64 /lib64 -- /usr/bin/true
    rc=$?
    exec 3<&-
    return "$rc"
}
if ! probe_bubblewrap; then
    test "$(cat /proc/sys/kernel/apparmor_restrict_unprivileged_userns)" = 1
    test "$(stat -c '%u:%a' /usr/bin/bwrap)" = 0:755
    profile=$(mktemp)
    trap 'rm -f "$profile"' EXIT
    cat > "$profile" <<'PROFILE'
abi <abi/4.0>,
profile bloodywerk-ci-bwrap /usr/bin/bwrap flags=(unconfined) {
    userns,
}
PROFILE
    # Add only. Never replace a system profile or change the global sysctl.
    sudo -n /usr/sbin/apparmor_parser --add "$profile"
    trap 'sudo -n /usr/sbin/apparmor_parser --remove "$profile"; rm -f "$profile"' EXIT
    trap 'exit 1' HUP INT TERM
    probe_bubblewrap
fi
export BW_TEST_REQUIRE_SANDBOX=1
export BW_TEST_BLOOD_ROOT="$PWD/.local/toolchain"
./scripts/ci.sh "$@"

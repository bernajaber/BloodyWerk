#!/bin/bash
# Cooperative launcher for concurrent local Blood builds across checkouts.
# Use scripts/build-queue.sh command [args ...] or --slots N or --directory.
set -euo pipefail
case "$(uname -s)" in
    Darwin) base=$(getconf DARWIN_USER_TEMP_DIR); type=macos ;;
    Linux) base="${XDG_RUNTIME_DIR:-/tmp}"; type=linux ;;
    *) echo 'This launcher needs macOS lockf or Linux flock.' >&2; exit 2 ;;
esac
q=${BW_BUILD_QUEUE:-"${base%/}/bloodywerk-build-$(id -u)"}
case "$q" in /*) ;; *) echo 'BW_BUILD_QUEUE must be absolute.' >&2; exit 2 ;; esac
if [ ! -d "$q" ]; then mkdir -m 700 "$q" 2>/dev/null || test -d "$q"; fi
if [ ! -O "$q" ] || [ -L "$q" ]; then echo 'Unsafe build queue directory.' >&2; exit 1; fi
chmod 700 "$q"
lock_build_file() {
    if [ "$type" = macos ]; then /usr/bin/lockf -s "$@"; else flock "$@"; fi
}
build_clock_ms() {
    if [ "$type" = macos ]; then
        /bin/zsh -f -c 'zmodload zsh/datetime; printf "%.0f\\n" "$((EPOCHREALTIME*1000))"'
    else
        date +%s%3N
    fi
}
build_pressure() {
    if [ "$type" = macos ]; then
        sysctl -n kern.memorystatus_vm_pressure_level 2>/dev/null || printf 'na'
    else
        cat /proc/pressure/memory 2>/dev/null | head -n 1 || printf 'na'
    fi
}
case "${1:-}" in
    --directory) echo "$q"; exit 0 ;;
    --slots)
        case "${2:-}" in [1-8]) ;; *) echo 'Choose 1 to 8 concurrent jobs.' >&2; exit 2 ;; esac
        printf '%s\n' "$2" > "$q/slots.$$"
        mv -f "$q/slots.$$" "$q/slots"
        exit 0 ;;
    '') echo 'Supply the compiler or test command and its arguments.' >&2; exit 2 ;;
esac
# Wrapping a whole build and its individual phases must not deadlock.
if [ "${BLOODYWERK_BUILD_ACTIVE:-}" = "$q" ]; then exec "$@"; fi
start=$(build_clock_ms)
# One waiter examines the pool. Kernel locks are released on exit, including
# interruptions. Keep the lock inodes in place across successive invocations.
exec 9>>"$q/line"
lock_build_file 9
while :; do
    slots=2
    if [ -f "$q/slots" ]; then read -r slots < "$q/slots"; fi
    case "$slots" in [1-8]) ;; *) echo 'Invalid build queue size.' >&2; exit 2 ;; esac
    for ((slot=1;slot<=slots;slot++)); do
        exec 8>>"$q/lane-$slot"
        if lock_build_file -t 0 8; then break 2; fi
        exec 8>&-
    done
    sleep 0.20
done
exec 9>&-
active=$(build_clock_ms)
pressure=$(build_pressure)
# Record no arguments, filenames, environment variables or child output.
kind=command
case "${1##*/}" in
    blood) kind=blood
        for arg in "$@"; do
            case "$arg" in build|check|lint|test|run) kind=$arg; break ;; esac
        done ;;
    test-native.sh) kind=test ;;
    ci.sh|build.sh|parity.sh) kind=${1##*/} ;;
esac
export BLOODYWERK_BUILD_ACTIVE="$q"
rc=0
"$@" 8>&- || rc=$?
end=$(build_clock_ms)
after=$(build_pressure)
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$start" "$active" "$end" "$((active-start))" "$((end-active))" "$slots" "$slot" \
    "$kind" "$rc" "$pressure" "$after" >> "$q/jobs.tsv"
exit "$rc"

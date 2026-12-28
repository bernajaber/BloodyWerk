#!/bin/bash
# Cooperative launcher for concurrent local Blood builds across checkouts.
# Use command [args ...], --slots N, --workers N, --check-slot on|off --directory or --status.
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
    local result=0
    if [ "$type" = macos ]; then
        /usr/bin/lockf -s -t 0 "$1" || result=$?
    else
        flock -n -E 75 "$1" || result=$?
    fi
    case "$result" in
        0) return 0 ;;
        75) return 1 ;;
        *) echo "Could not lock a build slot (exit $result)." >&2; exit "$result" ;;
    esac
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
    --status)
        slots=2
        workers=auto
        extra=off
        if [ -f "$q/slots" ]; then read -r slots < "$q/slots"; fi
        if [ -f "$q/workers" ]; then read -r workers < "$q/workers"; fi
        if [ -f "$q/check-slot" ]; then read -r extra < "$q/check-slot"; fi
        waiting=0
        checks=0
        for ticket in "$q"/wait-*-*; do
            pid=${ticket##*-}
            case "$pid" in ''|*[!0-9]*) continue ;; esac
            if kill -0 "$pid" 2>/dev/null; then
                waiting=$((waiting+1))
                if { read -r light < "$ticket"; } 2>/dev/null && [ "$light" = yes ]; then
                    checks=$((checks+1))
                fi
            fi
        done
        printf 'slots=%s workers=%s check-slot=%s waiting=%s light=%s pressure=%s\n' \
            "$slots" "$workers" "$extra" "$waiting" "$checks" "$(build_pressure)"
        exit 0 ;;
    --directory) echo "$q"; exit 0 ;;
    --check-slot)
        case "${2:-}" in on|off) ;; *) echo 'Choose on or off for the extra check slot.' >&2; exit 2 ;; esac
        printf '%s\n' "$2" > "$q/check-slot.$$"
        mv -f "$q/check-slot.$$" "$q/check-slot"
        exit 0 ;;
    --workers)
        case "${2:-}" in auto|[1-9]|[1-5][0-9]|6[0-4]) ;; *) echo 'Choose auto or 1 to 64 compiler workers.' >&2; exit 2 ;; esac
        printf '%s\n' "$2" > "$q/workers.$$"
        mv -f "$q/workers.$$" "$q/workers"
        exit 0 ;;
    --slots)
        case "${2:-}" in [1-8]) ;; *) echo 'Choose 1 to 8 concurrent jobs.' >&2; exit 2 ;; esac
        printf '%s\n' "$2" > "$q/slots.$$"
        mv -f "$q/slots.$$" "$q/slots"
        exit 0 ;;
    -*) echo 'Unrecognized build queue option.' >&2; exit 2 ;;
    '') echo 'Supply the compiler or test command and its arguments.' >&2; exit 2 ;;
esac
# Wrapping a whole build and its individual phases must not deadlock.
if [ "${BLOODYWERK_BUILD_ACTIVE:-}" = "$q" ]; then exec "$@"; fi
start=$(build_clock_ms)
# Blood serializes compilations within one checkout. Wait for that
# checkout before taking a machine slot, so other worktrees can run.
if [ -f workspace.blood ]; then
    case "${1##*/}" in
        blood|nice|test-native.sh|build.sh|ci.sh|parity.sh)
            if [ "$type" = macos ]; then
                workspace=$(stat -f '%d-%i' workspace.blood)
            else
                workspace=$(stat -c '%d-%i' workspace.blood)
            fi
            exec 9>>"$q/checkout-$workspace"
            until lock_build_file 9; do sleep 0.45; done
            ;;
    esac
fi
# File-descriptor lockf can spin at high CPU on macOS when blocking.
# Record no arguments, filenames, environment variables or child output.
kind=command
for arg in "$@"; do
    case "${arg##*/}" in
        blood) kind=blood ;;
        build|check|lint|test|run) kind=${arg##*/}; break ;;
        test-native.sh) kind=test; break ;;
        ci.sh|build.sh|parity.sh) kind=${arg##*/}; break ;;
    esac
done
# Give short checks a bounded head start over new builds. The oldest
# build precedes every check submitted more than two minutes later.
# Preserve the real submission time for reporting. An existing job is
# never preempted and the slot cap still applies to all commands.
order=$start
case "$kind" in check|lint) order=$((start-120000)) ;; esac
# Only admit direct compiler checks and lints to the extra slot. In particular a shell
# command or test containing the word "check" must use a normal build slot.
direct_check() {
    if [ "${1##*/}" = nice ]; then
        shift
        if [ "${1:-}" = -n ] && [ "$#" -ge 2 ]; then shift 2; fi
    fi
    [ "$#" -gt 0 ] && [ "${1##*/}" = blood ] || return 1
    shift
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --frozen|--all-errors|--offline) shift ;;
            check|lint) return 0 ;;
            *) return 1 ;;
        esac
    done
    return 1
}
normal_memory() {
    case "$(build_pressure)" in
        1|'some avg10=0.00 '*) return 0 ;;
        *) return 1 ;;
    esac
}
# Queue tickets order waiting launchers. Only the oldest probes a build slot.
# A signal or a failed command releases the descriptor lock in the kernel.
ticket="$q/wait-$order-$$"
eligible=no
if [ "${BLOOD_JOBS:-1}" = 1 ] && direct_check "$@"; then eligible=yes; fi
printf '%s\n' "$eligible" > "$ticket"
trap 'rm -f "$ticket"' EXIT
trap 'exit 1' HUP INT TERM
while :; do
    head=yes
    check_head=$eligible
    for first in "$q"/wait-*-*; do
        if [ "$first" = "$ticket" ]; then break; fi
        pid=${first##*-}
        case "$pid" in ''|*[!0-9]*) continue ;; esac
        if kill -0 "$pid" 2>/dev/null; then
            head=no
            if [ "$check_head" = no ]; then break; fi
            if { read -r earlier < "$first"; } 2>/dev/null && [ "$earlier" = yes ]; then
                check_head=no
                break
            fi
            continue
        fi
        rm -f "$first"
    done
    if [ "$head" = no ] && [ "$check_head" = no ]; then sleep 0.45; continue; fi
    slots=2
    if [ -f "$q/slots" ]; then read -r slots < "$q/slots"; fi
    case "$slots" in [1-8]) ;; *) echo 'Invalid build queue size.' >&2; exit 2 ;; esac
    if [ "$head" = yes ]; then
        for ((slot=1;slot<=slots;slot++)); do
            exec 8>>"$q/lane-$slot"
            if lock_build_file 8; then break 2; fi
            exec 8>&-
        done
    fi
    # Reuse lane 3 so a previous three-slot build or a concurrent change
    # back to three slots cannot oversubscribe the machine.
    if [ "$check_head" = yes ] && [ "$slots" = 2 ] && [ -f "$q/check-slot" ] &&
        read -r extra < "$q/check-slot" && [ "$extra" = on ]; then
        exec 8>>"$q/lane-3"
        if lock_build_file 8 && normal_memory; then
            slot=3
            export BLOOD_JOBS=1
            break
        fi
        exec 8>&-
    fi
    sleep 0.25
done
rm -f "$ticket"
trap - EXIT HUP INT TERM
active=$(build_clock_ms)
pressure=$(build_pressure)
# Limit compiler fan-out separately from the number of active invocations.
# Blood's jobserver is per machine. Do not change the task pool of the
# application under test or override an explicit compiler setting.
workers=auto
if [ -f "$q/workers" ]; then read -r workers < "$q/workers"; fi
case "$workers" in
    auto) ;;
    [1-9]|[1-5][0-9]|6[0-4])
        if [ -z "${BLOOD_JOBS:-}" ]; then
            export BLOOD_JOBS="$workers"
            cap=$((workers*slots))
            if [ "$cap" -gt 64 ]; then cap=64; fi
            export BLOOD_JOBSERVER_SLOTS="${BLOOD_JOBSERVER_SLOTS:-$cap}"
        fi ;;
    *) echo 'Invalid compiler worker count.' >&2; exit 2 ;;
esac
export BLOODYWERK_BUILD_ACTIVE="$q"
rc=0
"$@" 8>&- 9>&- || rc=$?
end=$(build_clock_ms)
after=$(build_pressure)
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$start" "$active" "$end" "$((active-start))" "$((end-active))" "$slots" "$slot" \
    "$kind" "$rc" "$pressure" "$after" "${BLOOD_JOBS:-auto}" >> "$q/jobs.tsv"
exit "$rc"

#!/bin/bash
# Some CI supervisors leave pipes open across exec. Give the tests the same
# three standard streams as the application launcher. Each sandbox fixture
# still checks every descriptor it receives and tests refusal of an open FD.
set -eu
run_blood_tests() {
    local path number
    for path in /dev/fd/[0-9]*; do
        number=${path##*/}
        case "$number" in
            ''|*[!0-9]*|0|1|2) continue ;;
        esac
        # macOS ships Bash 3.2, before variable descriptor redirection.
        # The case above permits only digits from the kernel's fd directory.
        eval "exec ${number}>&-"
    done
    exec blood --frozen test "$@"
}
run_blood_tests "$@"

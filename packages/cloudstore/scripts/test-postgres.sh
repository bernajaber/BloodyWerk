#!/bin/sh
# Offline integration gate. Provision postgres:17-alpine before invoking it.
# Every run gets new databases, a private certificate and SCRAM credentials.
set -eu
umask 077
cd "$(dirname "$0")/../../.."
case "${1:-}" in
    '') paired=false ;;
    --paired-native) paired=true; shift ;;
    *) echo 'Expected no arguments or --paired-native and the native test selection.' >&2; exit 2 ;;
esac
unset BLOODYWERK_HOSTSTORE_EMBEDDED_BIN BLOODYWERK_HOSTSTORE_EMBEDDED_PSQL
compiler=${BLOOD:-blood}
if [ -z "${BLOOD:-}" ] && [ -x .local/toolchain/blood ]; then compiler=.local/toolchain/blood; fi
command -v "$compiler" >/dev/null
command -v openssl >/dev/null
test -x /usr/bin/curl
psql=$(command -v psql) || { printf '%s\n' 'Install postgresql-client first.' >&2; exit 2; }
case "$psql" in /*) ;; *) exit 2 ;; esac
# Resolve the directory, preserving Debian's psql -> pg_wrapper basename.
client_dir=$(cd -P "$(dirname "$psql")" && pwd -P)
psql="${client_dir%/}/psql"
# Hosted Ubuntu images make /usr/share world-writable, including pg_wrapper.
# The server fixture rejects such programs, so use the versioned client itself.
case "$(readlink -f "$psql")" in
    */pg_wrapper)
        psql=$(find /usr/lib/postgresql -path '*/bin/psql' -type f | sort -V | tail -n 1)
        test -x "$psql" || { printf '%s\n' 'Install a versioned postgresql-client package first.' >&2; exit 2; }
        ;;
esac

endpoint=${DOCKER_HOST:-}
if [ -z "$endpoint" ]; then endpoint=$(docker context inspect --format '{{.Endpoints.docker.Host}}'); fi
case "$endpoint" in
    unix:///*) ;;
    *) printf '%s\n' 'The fixture requires a local Docker socket.' >&2; exit 2 ;;
esac
unset DOCKER_CONTEXT DOCKER_HOST DOCKER_TLS_VERIFY DOCKER_CERT_PATH
fixture_docker() { docker --host "$endpoint" "$@"; }
image=postgres:17-alpine
fixture_docker image inspect "$image" >/dev/null || {
    printf '%s\n' 'Provision postgres:17-alpine in the local image cache first.' >&2
    exit 2
}

# macOS commonly exports TMPDIR with a trailing slash. Supply a canonical
# certificate path to the same validation used by the server fixture.
temp_root=$(cd -P "${TMPDIR:-/tmp}" && pwd -P)
scratch=$(mktemp -d "${temp_root%/}/bloodywerk-pg.XXXXXXXX")
cleanup_fixture() {
    if [ -s "$scratch/id" ]; then
        id=$(cat "$scratch/id")
        fixture_docker rm --force "$id" >/dev/null 2>&1 || true
    fi
    rm -rf -- "$scratch"
}
trap cleanup_fixture EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

openssl req -x509 -newkey rsa:2048 -nodes -days 1 -sha256 -subj /CN=fixture.invalid \
    -addext subjectAltName=IP:127.0.0.1 -keyout "$scratch/server.key" -out "$scratch/ca.crt" 2>/dev/null
POSTGRES_PASSWORD=$(openssl rand -hex 32)
export POSTGRES_PASSWORD
fixture_docker run --detach --rm --pull=never --cidfile "$scratch/id" \
    --label org.bloodywerk.fixture=cloudstore --publish 127.0.0.1::5432 \
    --tmpfs /var/lib/postgresql/data:rw,nosuid,size=1g \
    --env POSTGRES_PASSWORD --env POSTGRES_HOST_AUTH_METHOD=scram-sha-256 \
    --env POSTGRES_INITDB_ARGS=--auth-host=scram-sha-256 "$image" >/dev/null
unset POSTGRES_PASSWORD
id=$(cat "$scratch/id")
address=$(fixture_docker port "$id" 5432/tcp)
case "$address" in 127.0.0.1:*) ;; *) exit 1 ;; esac
port=${address#127.0.0.1:}
case "$port" in ''|*[!0-9]*) exit 1 ;; esac

db_exec() { fixture_docker exec --user postgres --interactive "$id" "$@"; }
attempt=0
until db_exec pg_isready -q -h 127.0.0.1 -U postgres </dev/null; do
    attempt=$((attempt+1))
    if [ "$attempt" -ge 60 ]; then printf '%s\n' 'PostgreSQL did not start.' >&2; exit 1; fi
    sleep 1
done
db_exec sh -c 'umask 077; cat > "$PGDATA/server.key"' < "$scratch/server.key"
db_exec sh -c 'umask 077; cat > "$PGDATA/server.crt"' < "$scratch/ca.crt"
rm -f -- "$scratch/server.key"

BLOODYWERK_CLOUDSTORE_TEST_PASSWORD=$(openssl rand -hex 32)
BLOODYWERK_CLOUDSTORE_TEST_HYBRID=$(openssl rand -hex 4)
export BLOODYWERK_CLOUDSTORE_TEST_PASSWORD BLOODYWERK_CLOUDSTORE_TEST_HYBRID
hybrid="werk_cloudstore_hybrid_$BLOODYWERK_CLOUDSTORE_TEST_HYBRID"
fixture_docker exec --user postgres --interactive --env BLOODYWERK_CLOUDSTORE_TEST_PASSWORD "$id" \
    psql -X -qAt -w -U postgres -d postgres -v ON_ERROR_STOP=1 -v hybrid="$hybrid" >/dev/null <<'SQL'
\getenv pwd BLOODYWERK_CLOUDSTORE_TEST_PASSWORD
SET password_encryption = 'scram-sha-256';
CREATE ROLE werk_fixture LOGIN NOSUPERUSER NOBYPASSRLS PASSWORD :'pwd';
CREATE ROLE "werk.fixture@local.iam" LOGIN NOSUPERUSER NOBYPASSRLS PASSWORD :'pwd';
CREATE DATABASE werk_cloudstore_fixture;
CREATE DATABASE werk_hoststore_migration;
CREATE DATABASE :"hybrid";
GRANT CONNECT, TEMPORARY ON DATABASE werk_cloudstore_fixture, werk_hoststore_migration TO werk_fixture;
GRANT CONNECT, TEMPORARY, CREATE ON DATABASE :"hybrid" TO "werk.fixture@local.iam";
ALTER SYSTEM SET ssl = on;
SELECT pg_reload_conf();
SQL
# One hoststore test drops and rebuilds indexes, so it has its own database.
for name in werk_cloudstore_fixture werk_hoststore_migration; do
db_exec psql -X -q -w -U postgres -d "$name" -v ON_ERROR_STOP=1 <<'SQL'
CREATE SCHEMA bloodywerk_store_v1 AUTHORIZATION werk_fixture;
CREATE TABLE public.bloodywerk_fixture (id int PRIMARY KEY);
INSERT INTO public.bloodywerk_fixture VALUES (17);
GRANT SELECT ON public.bloodywerk_fixture TO werk_fixture;
SQL
done
db_exec psql -X -q -w -U postgres -d "$hybrid" -v ON_ERROR_STOP=1 <<'SQL'
CREATE TABLE public.bloodywerk_fixture (id int PRIMARY KEY);
INSERT INTO public.bloodywerk_fixture VALUES (17);
GRANT SELECT ON public.bloodywerk_fixture TO "werk.fixture@local.iam";
SQL

export BLOOD_NO_VERDICT_CACHE=1 BLOODYWERK_CLOUDSTORE_TEST_PSQL="$psql"
export BLOODYWERK_CLOUDSTORE_TEST_PORT="$port" BLOODYWERK_CLOUDSTORE_TEST_CA="$scratch/ca.crt"
if [ "$paired" = true ]; then
    # The original runner has already exited. Only the fixed Blood test
    # launcher runs here. Leave its JSON on stdout and clean up on exit.
    test "${1:-}" = --json
    PATH="$(dirname "$(command -v "$compiler")"):$PATH" ./scripts/test-native.sh "$@"
    exit 0
fi
fixture_suite() {
    file=$1
    expected=$2
    log="$scratch/fixture.log"
    if ! "$compiler" --frozen test "$file" --engine native --timeout 180 > "$log" 2>&1; then
        cat "$log" >&2
        exit 1
    fi
    cat "$log"
    grep -Eq "(^| )executed=$expected passed=$expected failed=0 skipped=0 refused=0( |$)" "$log" || {
        echo "All $expected disposable PostgreSQL tests in $file must run and pass." >&2
        exit 1
    }
}
fixture_suite packages/cloudstore/postgres_fixture_tests.blood 2
fixture_suite packages/knowledge/postgres_fixture_tests.blood 11
fixture_suite packages/hoststore/postgres_fixture_tests.blood 8
fixture_suite packages/hoststore/postgres_paired_tests.blood 14
fixture_suite packages/hoststore/postgres_race_tests.blood 3
fixture_suite packages/hoststore/postgres_account_tests.blood 2
fixture_suite packages/hoststore/postgres_selection_tests.blood 1
fixture_suite packages/hoststore/scratchpad_postgres_tests.blood 5
fixture_suite packages/hoststore/scratchpad_race_tests.blood 3
fixture_suite apps/server/postgres_fixture_tests.blood 1

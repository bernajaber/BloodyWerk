#!/bin/bash
# start.sh WEB_BINARY : throwaway profile, random keys, loopback ports. Prints its directory.
set -eu
umask 077
web=$1; server=$2; d=$(cd "$(mktemp -d /tmp/bw-proof.XXXXXX)" && pwd -P)
mkdir -p "$d/projects/demo"
openssl rand -hex 32 > "$d/api-key"; openssl rand -hex 32 > "$d/browser-key"
cd "$d"
env -i HOME="$d" TMPDIR="$d" PATH=/usr/bin:/bin BLOODYWERK_TOKEN_FILE="$d/api-key" BLOODYWERK_DATA_DIR="$d/state" BLOODYWERK_FOLDERS="$d/projects" BLOODYWERK_PORT=0 BLOODYWERK_SIGN_IN=pairing nohup "$server" > "$d/server.log" 2>&1 < /dev/null &
echo $! > "$d/server.pid"
for i in $(seq 100); do grep -q 'listening on' "$d/server.log" && break; sleep 0.1; done
api=$(sed -n 's/.*127\.0\.0\.1:\([0-9]*\).*/\1/p' "$d/server.log" | head -1); echo "$api" > "$d/api-port"
env -i HOME="$d" TMPDIR="$d" PATH=/usr/bin:/bin BLOODYWERK_WEB_TOKEN_FILE="$d/api-key" BLOODYWERK_WEB_ACCESS_KEY_FILE="$d/browser-key" BLOODYWERK_WEB_PORT=0 BLOODYWERK_WEB_ENDPOINT="http://127.0.0.1:$api" nohup "$web" > "$d/web.log" 2>&1 < /dev/null &
echo $! > "$d/web.pid"
for i in $(seq 100); do grep -q 'listening at' "$d/web.log" && break; sleep 0.1; done
sed -n 's/.*127\.0\.0\.1:\([0-9]*\).*/\1/p' "$d/web.log" | head -1 > "$d/web-port"
echo "$d"

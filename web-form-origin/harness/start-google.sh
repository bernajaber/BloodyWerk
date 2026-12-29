#!/bin/bash
set -eu
umask 077
web=$1; h=$(cd "$(dirname "$0")" && pwd); d=$(cd "$(mktemp -d /tmp/bw-proof.XXXXXX)" && pwd -P); cd "$d"
openssl rand -hex 32 > api-key; openssl rand -hex 32 > browser-key
openssl req -x509 -newkey rsa:2048 -nodes -keyout k.pem -out c.pem -days 1 -subj /CN=127.0.0.1 >/dev/null 2>&1
nohup /opt/homebrew/bin/node "$h/gateway.js" "$d" > gw.log 2>&1 < /dev/null & echo $! > gw.pid
for i in $(seq 100); do [ -s ports ] && break; sleep 0.1; done
read -r g e < ports || true
env -i HOME="$d" TMPDIR="$d" PATH=/usr/bin:/bin BLOODYWERK_WEB_AUTH=google BLOODYWERK_WEB_TOKEN_FILE="$d/api-key" BLOODYWERK_WEB_ACCESS_KEY_FILE="$d/browser-key" BLOODYWERK_WEB_PORT=0 BLOODYWERK_WEB_ENDPOINT="https://127.0.0.1:$g" nohup "$web" > web.log 2>&1 < /dev/null & echo $! > web.pid
for i in $(seq 100); do grep -q 'listening at' web.log && break; sleep 0.1; done
sed -n 's/.*127\.0\.0\.1:\([0-9]*\).*/\1/p' web.log | head -1 > web-port
echo "$d"

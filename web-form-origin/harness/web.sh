#!/bin/bash
# web.sh DIR PATH [--data-urlencode k=v ...] : request to the throwaway web client
d=$1; p=$2; shift 2; o="http://127.0.0.1:$(cat "$d/web-port")"
exec /usr/bin/curl --disable --noproxy '*' -s -i -b "$d/jar" -c "$d/jar" -H "Origin: $o" "$@" "$o$p"

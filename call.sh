#!/bin/bash
# call.sh DIR JSON_BODY : host call against the throwaway server
{ printf 'Authorization: Bearer '; cat "$1/api-key"; } | /usr/bin/curl --disable --noproxy '*' --silent --show-error --header @- --header 'Content-Type: application/json' --header 'X-N8N-Loop-API: 2' --data "$2" "http://127.0.0.1:$(cat "$1/api-port")/api/call"

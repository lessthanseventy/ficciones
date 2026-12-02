#!/usr/bin/env bash
# One HTTP answer on stdin/stdout (a systemd Accept=yes socket): every name under $WEB_SOCKETS as JSON.
# NAME.sock is probed at its manifest's health path, NAME.json beside it says what it is, a NAME.site directory is files.
set -euo pipefail
while IFS= read -r line && [ -n "${line%$'\r'}" ]; do :; done

manifest() {
	jq -c 'if type == "object" then . else {} end' "$1" 2>/dev/null || echo '{}'
}

probe() {
	local sock=$1 name info health code state
	name=$(basename "$sock" .sock)
	info=$(manifest "$WEB_SOCKETS/$name.json")
	health=$(jq -r '.health // "/"' <<<"$info")
	code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 1 --unix-socket "$sock" "http://$name.localhost$health") || true
	case $code in
	000) state=silent ;;
	5*) state=erroring ;;
	*) state=answering ;;
	esac
	jq -c --arg name "$name" --arg state "$state" --argjson since "$(stat -c %Y "$sock")" \
		'. + {name: $name, state: $state, since: $since}' <<<"$info"
}

out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
for sock in "$WEB_SOCKETS"/*.sock; do
	[ -S "$sock" ] && probe "$sock" >"$out/$(basename "$sock").j" &
done
for site in "$WEB_SOCKETS"/*.site; do
	[ -d "$site" ] || continue
	name=$(basename "$site" .site)
	manifest "$WEB_SOCKETS/$name.json" | jq -c --arg name "$name" --argjson since "$(stat -L -c %Y "$site")" \
		'. + {name: $name, state: "site", since: $since}' >"$out/$name.site.j"
done
wait

body=$(find "$out" -name '*.j' -exec cat {} + | jq -cs --argjson now "$(date +%s)" '{now: $now, services: .}')
printf 'HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nCache-Control: no-store\r\nContent-Length: %s\r\nConnection: close\r\n\r\n%s' \
	"$(printf %s "$body" | wc -c)" "$body"

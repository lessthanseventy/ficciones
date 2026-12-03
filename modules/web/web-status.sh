#!/usr/bin/env bash
# One HTTP answer on stdin/stdout (a systemd Accept=yes socket): every name under $WEB_SOCKETS as JSON.
# NAME.sock (or NAME.port, a loopback port) is probed at its manifest's health path, NAME.json beside it says what it is,
# a NAME.site directory is files, and a repo babylon's board tracks (a directory under $WEB_PROJECTS) with none of
# those is a project with its page.
set -euo pipefail
while IFS= read -r line && [ -n "${line%$'\r'}" ]; do :; done

manifest() {
	jq -c 'if type == "object" then . else {} end' "$1" 2>/dev/null || echo '{}'
}

probe() {
	local file=$1 name info health code state
	name=$(basename "$file" .sock)
	name=$(basename "$name" .port)
	info=$(manifest "$WEB_SOCKETS/$name.json")
	health=$(jq -r '.health // "/"' <<<"$info")
	case $file in
	*.port)
		code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 1 -H "Host: $name.localhost" "http://127.0.0.1:$(tr -d ' \n' <"$file")$health") || true
		;;
	*)
		code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 1 --unix-socket "$file" "http://$name.localhost$health") || true
		;;
	esac
	case $code in
	000) state=silent ;;
	5*) state=erroring ;;
	*) state=answering ;;
	esac
	jq -c --arg name "$name" --arg state "$state" --argjson since "$(stat -c %Y "$file")" \
		'. + {name: $name, state: $state, since: $since}' <<<"$info"
}

out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
for sock in "$WEB_SOCKETS"/*.sock; do
	[ -S "$sock" ] && probe "$sock" >"$out/$(basename "$sock").j" &
done
for port in "$WEB_SOCKETS"/*.port; do
	[ -f "$port" ] && [[ $(basename "$port" .port) =~ ^[a-z0-9-]+$ && $(tr -d ' \n' <"$port") =~ ^[0-9]{1,5}$ ]] &&
		probe "$port" >"$out/$(basename "$port").j" &
done
for site in "$WEB_SOCKETS"/*.site; do
	[ -d "$site" ] || continue
	name=$(basename "$site" .site)
	manifest "$WEB_SOCKETS/$name.json" | jq -c --arg name "$name" --argjson since "$(stat -L -c %Y "$site")" \
		'. + {name: $name, state: "site", since: $since}' >"$out/$name.site.j"
done
tracked=$(jq -r '[.projects[]?.repos[]?] | unique[]' "${WEB_BOARD:-/nonexistent}" 2>/dev/null || true)
for name in $tracked; do
	dir=${WEB_PROJECTS:-/nonexistent}/$name
	[ -d "$dir" ] || continue
	[[ $name =~ ^[A-Za-z0-9._-]+$ && $name != .* ]] || continue
	[ -e "$WEB_SOCKETS/$name.sock" ] || [ -e "$WEB_SOCKETS/$name.port" ] || [ -e "$WEB_SOCKETS/$name.site" ] && continue
	manifest "$WEB_SOCKETS/$name.json" | jq -c --arg name "$name" --argjson since "$(stat -c %Y "$dir")" \
		'. + {name: $name, state: "project", since: $since}' >"$out/$name.project.j"
done
wait

body=$(find "$out" -name '*.j' -exec cat {} + | jq -cs --argjson now "$(date +%s)" '{now: $now, services: .}')
printf 'HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nCache-Control: no-store\r\nContent-Length: %s\r\nConnection: close\r\n\r\n%s' \
	"$(printf %s "$body" | wc -c)" "$body"

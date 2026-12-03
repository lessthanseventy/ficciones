#!/usr/bin/env bash
# Write $WEB_SOCKETS/ports.caddy: a route to 127.0.0.1:PORT for each NAME.port beside the sockets. Caddy cannot read a
# file per request, so a change restarts the proxy when WEB_RESTART is set; an unchanged file touches nothing.
set -euo pipefail
dir=$WEB_SOCKETS
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
for f in "$dir"/*.port; do
	[ -f "$f" ] || continue
	name=$(basename "$f" .port)
	port=$(tr -d ' \n' <"$f")
	[[ $name =~ ^[a-z0-9-]+$ && $port =~ ^[0-9]{1,5}$ ]] || continue
	printf '@port_%s host %s.localhost\nhandle @port_%s {\n\treverse_proxy 127.0.0.1:%s\n}\n' "${name//-/_}" "$name" "${name//-/_}" "$port" >>"$tmp"
done
if ! cmp -s "$tmp" "$dir/ports.caddy"; then
	cat "$tmp" >"$dir/ports.caddy"
	[ -z "${WEB_RESTART:-}" ] || systemctl --user try-restart web-names
fi

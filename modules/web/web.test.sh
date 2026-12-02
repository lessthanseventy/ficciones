#!/usr/bin/env bash
# modules/web/Caddyfile: NAME.localhost reaches NAME.sock, a missing socket is a 502, and nothing listens beyond loopback
here=$(cd "$(dirname "$0")" && pwd)
caddy=${CADDY:-caddy}
t=$(mktemp -d)
mkdir -p "$t/web" "$t/data"
port=$((20000 + RANDOM % 20000))
pids=()
trap 'kill "${pids[@]}" 2>/dev/null; rm -rf "$t"' EXIT
export XDG_DATA_HOME=$t/data XDG_CONFIG_HOME=$t/data

cat >"$t/demo.caddy" <<CADDY
{
	admin off
	auto_https off
}
http:// {
	bind unix/$t/web/demo.sock
	respond "demo answered"
}
CADDY

"$caddy" run --config "$t/demo.caddy" --adapter caddyfile >"$t/demo.log" 2>&1 &
pids+=($!)
WEB_PORT=$port WEB_SOCKETS=$t/web "$caddy" run --config "$here/Caddyfile" --adapter caddyfile >"$t/proxy.log" 2>&1 &
pids+=($!)

for _ in $(seq 50); do
	[ -S "$t/web/demo.sock" ] && curl -s -o /dev/null "http://127.0.0.1:$port/" && break
	sleep 0.1
done

bad=0
expect() {
	local name=$1 want=$2 got
	got=$(curl -s -w ' %{http_code}' --resolve "$3:$port:127.0.0.1" "http://$3:$port/")
	if [ "$got" != "$want" ]; then
		printf 'FAIL %s: want [%s] got [%s]\n' "$name" "$want" "$got"
		bad=1
	fi
}
expect "a name reaches its socket" "demo answered 200" demo.localhost
expect "a name with no socket" " 502" nothere.localhost

if ss -Htln "sport = :$port" | awk '{print $4}' | grep -vqE '^(127\.0\.0\.1|\[::1\]):'; then
	echo "FAIL the proxy listens beyond loopback:"
	ss -Htln "sport = :$port"
	bad=1
fi

[ $bad = 0 ] || {
	sed -n '1,40p' "$t/proxy.log"
	exit 1
}
echo "web: names reach their sockets"

#!/usr/bin/env bash
# modules/web: NAME.localhost reaches NAME.sock, a project with no socket gets its show page, web-show puts a thing at its link,
# a missing socket is a 502, and nothing listens beyond loopback
here=$(cd "$(dirname "$0")" && pwd)
caddy=${CADDY:-caddy}
t=$(mktemp -d)
mkdir -p "$t/web" "$t/data" "$t/projects/demo" "$t/projects/quiet" "$t/projects/shown" "$t/theme"
echo ':root { --ground:#000; }' >"$t/theme/web.css"
port=$((20000 + RANDOM % 20000))
pids=()
trap 'kill "${pids[@]}" 2>/dev/null; rm -rf "$t"' EXIT
export XDG_DATA_HOME=$t/data XDG_CONFIG_HOME=$t/data
export WEB_PORT=$port WEB_SOCKETS=$t/web WEB_PROJECTS=$t/projects WEB_THEME=$t/theme WEB_PAGES=$here/pages WEB_SHOW=$t/show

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
"$caddy" run --config "$here/Caddyfile" --adapter caddyfile >"$t/proxy.log" 2>&1 &
pids+=($!)

for _ in $(seq 50); do
	[ -S "$t/web/demo.sock" ] && curl -s -o /dev/null "http://127.0.0.1:$port/" && break
	sleep 0.1
done

printf '<p>the report</p>' >"$t/report.html"
mkdir -p "$t/site"
printf 'site index' >"$t/site/index.html"
"$here/web-show.sh" shown "$t/site" layers >/dev/null
touch -d '1 hour ago' "$t/show/shown/layers"
link=$("$here/web-show.sh" shown "$t/report.html")

bad=0
fail() {
	printf 'FAIL %s\n' "$*"
	bad=1
}
get() { curl -s -w ' %{http_code}' --resolve "$1:$port:127.0.0.1" "http://$1:$port$2"; }
expect() {
	local name=$1 want=$2 got
	got=$(get "$3" "${4:-/}")
	[ "$got" = "$want" ] || fail "$name: want [$want] got [$got]"
}
contains() {
	local name=$1 want=$2 got
	got=$(get "$3" "$4")
	case "$got" in *"$want"*) ;; *) fail "$name: [$want] not in [${got:0:300}]" ;; esac
}

expect "a name reaches its socket" "demo answered 200" demo.localhost
expect "a name with no socket" " 502" nothere.localhost
expect "a project's root goes to its shows" " 302" quiet.localhost
contains "a project with nothing shown says so" "Nothing shown yet" quiet.localhost /show/
contains "the page wears the theme's roles" "--ground" quiet.localhost /_web/theme.css
[ "$link" = "http://shown.localhost:$port/show/report.html" ] || fail "web-show printed [$link]"
expect "web-show's link serves the thing" "<p>the report</p> 200" shown.localhost /show/report.html
expect "a shown directory serves its index" "site index 200" shown.localhost /show/layers/
page=$(get shown.localhost /show/)
case "$page" in *'href="./report.html"'*'href="./layers/"'*) ;; *) fail "shows are not listed newest first: [${page:0:600}]" ;; esac
"$here/web-show.sh" shown "$t/report.html" ../escape 2>/dev/null && fail "web-show took a name with a slash"

if ss -Htln "sport = :$port" | awk '{print $4}' | grep -vqE '^(127\.0\.0\.1|\[::1\]):'; then
	fail "the proxy listens beyond loopback: $(ss -Htln "sport = :$port")"
fi

[ $bad = 0 ] || {
	sed -n '1,40p' "$t/proxy.log"
	exit 1
}
echo "web: names reach their sockets, projects their show pages"

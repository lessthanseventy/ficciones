#!/usr/bin/env bash
# modules/web: NAME.localhost reaches NAME.sock, a project with no socket gets its show page, web-show puts a thing at its link,
# a missing socket is a 502, home.localhost names every socket with its state, a NAME.site is files,
# and nothing listens beyond loopback
here=$(cd "$(dirname "$0")" && pwd)
caddy=${CADDY:-caddy}
socat=${SOCAT:-socat}
t=$(mktemp -d)
mkdir -p "$t/web" "$t/data" "$t/projects/demo" "$t/projects/quiet" "$t/projects/shown" "$t/theme"
echo ':root { --ground:#000; }' >"$t/theme/web.css"
free_port() {
	local p
	while
		p=$((20000 + RANDOM % 20000))
		[ -n "$(ss -Htln "sport = :$p")" ]
	do :; done
	echo "$p"
}
pids=()
trap 'kill "${pids[@]}" 2>/dev/null; rm -rf "$t"' EXIT
export XDG_DATA_HOME=$t/data XDG_CONFIG_HOME=$t/data
export WEB_SOCKETS=$t/web WEB_PROJECTS=$t/projects WEB_THEME=$t/theme WEB_PAGES=$here/pages WEB_SHOW=$t/show
export WEB_STATUS=$t/status.sock WEB_PROJECT=$t/project.sock WEB_BOARD=$t/board.json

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
backend=$(free_port)
cat >"$t/ported.caddy" <<CADDY
{
	admin off
	auto_https off
}
http://:$backend {
	bind 127.0.0.1
	respond "port answered"
}
CADDY
"$caddy" run --config "$t/ported.caddy" --adapter caddyfile >"$t/ported.log" 2>&1 &
pids+=($!)
printf '%s\n' "$backend" >"$t/web/ported.port"
try_backend=$(free_port)
cat >"$t/try.caddy" <<CADDY
{
	admin off
	auto_https off
}
http://:$try_backend {
	bind 127.0.0.1
	respond "try page {path}"
}
CADDY
"$caddy" run --config "$t/try.caddy" --adapter caddyfile >"$t/try.log" 2>&1 &
pids+=($!)
export WEB_BABYLON_PORT=$try_backend
printf 'not a port' >"$t/web/junk.port"
WEB_SOCKETS=$t/web "$here/web-ports.sh"
for _ in 1 2 3 4 5; do
	port=$(free_port)
	tls=$(free_port)
	[ "$tls" != "$port" ] || continue
	export WEB_PORT=$port WEB_TLS_PORT=$tls
	"$caddy" run --config "$here/Caddyfile" --adapter caddyfile >"$t/proxy.log" 2>&1 &
	proxy=$!
	# bounded: a proxy that is up but never serves home.css fails the checks below instead of hanging the gate
	for _ in $(seq 50); do
		curl -sf --max-time 1 -o /dev/null --resolve "home.localhost:$port:127.0.0.1" "http://home.localhost:$port/_web/home.css" && break
		kill -0 "$proxy" 2>/dev/null || break
		sleep 0.1
	done
	kill -0 "$proxy" 2>/dev/null && break
done
pids+=("$proxy")
"$socat" UNIX-LISTEN:"$WEB_STATUS",fork EXEC:"$here/web-status.sh" &
pids+=($!)
cat >"$t/board.json" <<'JSON'
{"plan": {"now": [{"repo": "quiet", "ticket": 2, "short": "findings by layer", "state": "building", "session": {"state": "working", "doing": "Bash", "said": "drafting the layer-4 report"}}, {"repo": "quiet", "ticket": 7, "short": "silent one", "state": "building", "session": {"state": "working", "doing": "Read", "said": ""}}]},
 "projects": [{"name": "Quiet", "repos": ["quiet"], "sessions": [{"name": "the kept one", "state": "idle", "pane": "%4"}, {"name": "the same one", "state": "working", "pane": "%9"}]}, {"name": "Ghost", "repos": ["ghost"]}],
 "tickets": [
 {"id": 1, "kind": "epic", "repo": null, "status": "doing", "title": "report v1", "short": null, "epic_id": null},
 {"id": 2, "kind": "ticket", "repo": "quiet", "status": "doing", "title": "findings by layer", "short": null, "epic_id": 1, "claimed_by": "%9", "stage": null},
 {"id": 3, "kind": "ticket", "repo": "quiet", "status": "done", "title": "intro", "short": null, "epic_id": 1, "claimed_by": null,
  "runs": [{"stages": [{"name": "gate", "result": "ok", "detail": "Finished in 104.51s", "ended_at": "2026-12-02T10:00:00Z"}]}]},
 {"id": 5, "kind": "ticket", "repo": "quiet", "status": "try", "title": "landed, untried", "short": null, "epic_id": 1, "claimed_by": null,
  "runs": [{"stages": [{"name": "gate", "result": "ok", "detail": "Finished in 90s", "ended_at": "2026-12-02T11:00:00Z"}]}]},
 {"id": 6, "kind": "ticket", "repo": "quiet", "status": "review", "title": "gate running", "short": null, "epic_id": null, "claimed_by": null,
  "runs": [{"stages": [{"name": "gate", "result": null, "detail": null, "ended_at": null}]}]},
 {"id": 4, "kind": "ticket", "repo": "other", "status": "todo", "title": "not ours", "short": null, "epic_id": null, "claimed_by": null}
]}
JSON
"$socat" UNIX-LISTEN:"$WEB_PROJECT",fork EXEC:"$here/web-project.sh" &
pids+=($!)
cat >"$t/broken.sh" <<'SH'
#!/usr/bin/env bash
while read -r l && [ -n "${l%$'\r'}" ]; do :; done
printf 'HTTP/1.1 500 x\r\nContent-Length: 0\r\nConnection: close\r\n\r\n'
SH
chmod +x "$t/broken.sh"
"$socat" UNIX-LISTEN:"$t/web/broken.sock",fork EXEC:"$t/broken.sh" &
pids+=($!)
"$socat" UNIX-LISTEN:"$t/web/dead.sock" - </dev/null &
dead=$!

for _ in $(seq 50); do
	[ -S "$t/web/demo.sock" ] && [ -S "$t/web/broken.sock" ] && [ -S "$t/web/dead.sock" ] && [ -S "$WEB_STATUS" ] && [ -S "$WEB_PROJECT" ] &&
		curl -s -o /dev/null "http://127.0.0.1:$port/" &&
		curl -sk -o /dev/null --resolve "home.localhost:$tls:127.0.0.1" "https://home.localhost:$tls/" && break
	sleep 0.1
done
kill -9 "$dead"

printf '{"title": "the demo", "repo": "~/projects/demo"}' >"$t/web/demo.json"
printf '{"health": "/health"}' >"$t/web/broken.json"
printf 'not json' >"$t/web/dead.json"
mkdir -p "$t/web/docs.site"
printf 'docs index' >"$t/web/docs.site/index.html"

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

lacks() {
	local name=$1 bad=$2 got
	got=$(get "$3" "$4")
	case "$got" in *"$bad"*) fail "$name: [$bad] is in [${got:0:300}]" ;; esac
}

tlsgot=$(curl -sk --resolve "home.localhost:$tls:127.0.0.1" "https://home.localhost:$tls/status.json")
jq -e '.services' <<<"$tlsgot" >/dev/null 2>&1 || fail "home.localhost over https: [${tlsgot:0:300}]"
tlsgot=$(curl -sk --resolve "demo.localhost:$tls:127.0.0.1" "https://demo.localhost:$tls/")
[ "$tlsgot" = "demo answered" ] || fail "a name over https: [${tlsgot:0:300}]"

expect "a name reaches its socket" "demo answered 200" demo.localhost
expect "a name with no socket" " 502" nothere.localhost
expect "a NAME.port reaches its loopback port" "port answered 200" ported.localhost
expect "a NAME.port that is no port is no route" " 502" junk.localhost
expect "a name's /try/N is babylon's page" "try page /try/7 200" nothere.localhost /try/7
expect "a name's bare /try is babylon's page" "try page /try 200" nothere.localhost /try
contains "a project's root is its page" '/_web/project.js' quiet.localhost
contains "the page's rows are babylon's" '"open":2' quiet.localhost /_web/project.json
contains "the work row names the goal's progress, a try step counted" '"done":2,"total":3' quiet.localhost /_web/project.json
contains "the sessions row names who is working and on what" '"name":"#2 findings by layer","state":"working","said":"drafting the layer-4 report"' quiet.localhost /_web/project.json
contains "a session that has said nothing yet shows its tool" '"name":"#7 silent one","state":"working","said":"Read"' quiet.localhost /_web/project.json
lacks "a kept session on a working ticket's pane is not a second row" '"the same one"' quiet.localhost /_web/project.json
contains "the sessions row has the project's kept sessions" '"name":"the kept one","state":"idle"' quiet.localhost /_web/project.json
contains "the gate row is the last finished gate, a try ticket's" '"ticket":5,"at":"2026-12-02T11:00:00Z","result":"ok","took":"Finished in 90s"' quiet.localhost /_web/project.json
contains "another repo's tickets are not on it" '"work":{"open":1,"doing":[],"goals":[]}' other.localhost /_web/project.json
contains "a project with nothing shown says so" "Nothing shown yet" quiet.localhost /show/
contains "the page wears the theme's roles" "--ground" quiet.localhost /_web/theme.css
[ "$link" = "http://shown.localhost:$port/show/report.html" ] || fail "web-show printed [$link]"
expect "web-show's link serves the thing" "<p>the report</p> 200" shown.localhost /show/report.html
expect "a shown directory serves its index" "site index 200" shown.localhost /show/layers/
page=$(get shown.localhost /show/)
case "$page" in *'href="./report.html"'*'href="./layers/"'*) ;; *) fail "shows are not listed newest first: [${page:0:600}]" ;; esac
"$here/web-show.sh" shown "$t/report.html" ../escape 2>/dev/null && fail "web-show took a name with a slash"

contains "home.localhost is the front page" '/_web/home.js' home.localhost /
contains "bare localhost is the front page" '/_web/home.js' localhost /
contains "the front page's script is served" 'status.json' home.localhost /_web/home.js
expect "a NAME.site directory is served as files" "docs index 200" docs.localhost
status=$(curl -s --resolve "home.localhost:$port:127.0.0.1" "http://home.localhost:$port/status.json")
states=$(jq -cS '[.services[] | {(.name): .state}] | add' <<<"$status" 2>/dev/null)
[ "$states" = '{"broken":"erroring","dead":"silent","demo":"answering","docs":"site","ported":"answering","quiet":"project"}' ] ||
	fail "status names each socket's state: [$states] from [${status:0:600}]"
mkdir "$t/none"
none=$(printf 'GET / HTTP/1.0\r\n\r\n' | WEB_SOCKETS=$t/none WEB_PROJECTS=$t/none "$here/web-status.sh" | tail -1)
jq -e '.services == []' <<<"$none" >/dev/null 2>&1 || fail "status with no names: [$none]"
jq -e '.services[] | select(.name == "demo") | .title == "the demo" and .repo == "~/projects/demo" and (.since | type) == "number"' \
	<<<"$status" >/dev/null 2>&1 || fail "status carries the manifest and since: [${status:0:600}]"

if ss -Htln "sport = :$port" | awk '{print $4}' | grep -vqE '^(127\.0\.0\.1|\[::1\]):'; then
	fail "the proxy listens beyond loopback: $(ss -Htln "sport = :$port")"
fi

[ $bad = 0 ] || {
	sed -n '1,40p' "$t/proxy.log"
	exit 1
}
echo "web: names reach their sockets, projects their show pages, home.localhost every name"

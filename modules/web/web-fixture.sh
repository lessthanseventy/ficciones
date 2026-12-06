#!/usr/bin/env bash
# Sourced by web.test.sh and a11y.test.sh: the proxy on free ports ($port, $tls) in front of a demo, a broken and a dead
# socket, the status and project services, a board, and one project with shows. The caller sets $here first and
# gets $t, $port, $tls and $link.
# shellcheck disable=SC2154 # $here is the caller's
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
# bounded: a stub that never answers fails here, with its log, instead of as a 502 in a later check;
# a stub that died (its port taken between free_port and the bind) fails at once, not on whatever else answers there
wait_up() {
	for _ in $(seq 100); do
		kill -0 "$3" 2>/dev/null || break
		curl -s --max-time 1 -o /dev/null "http://127.0.0.1:$1/" && kill -0 "$3" 2>/dev/null && return 0
		sleep 0.1
	done
	echo "web-fixture: nothing answered on 127.0.0.1:$1 ($2)" >&2
	cat "$t/$2.log" >&2
	exit 1
}
pids=()
trap 'kill "${pids[@]}" 2>/dev/null; rm -rf "$t"' EXIT
# mise keeps its tools under XDG_DATA_HOME: pinned first, or it builds Erlang from source into $t on every run
export MISE_DATA_DIR=${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}
export MISE_CONFIG_DIR=${MISE_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/mise}
export MISE_CACHE_DIR=${MISE_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/mise}
export MISE_STATE_DIR=${MISE_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/mise}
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
wait_up "$backend" ported "$!"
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
wait_up "$try_backend" try "$!"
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
# shellcheck disable=SC2034 # read by the caller
link=$("$here/web-show.sh" shown "$t/report.html")

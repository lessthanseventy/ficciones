#!/usr/bin/env bash
# modules/agents/session-sweep.sh removes a dead session's files and a live or recent one's stay
sweep="$(cd "$(dirname "$0")" && pwd)/session-sweep.sh"
t=$(mktemp -d)
trap 'chmod -R u+w "$t"; rm -rf "$t"' EXIT
mkdir -p "$t/bin" "$t/run/sessions" "$t/run/statusline-kitty"
cat >"$t/bin/tmux" <<'EOF2'
#!/usr/bin/env bash
[ "$2 $6" = "/s %1" ]
EOF2
chmod +x "$t/bin/tmux"
export PATH="$t/bin:$PATH" XDG_RUNTIME_DIR="$t/run"
s=$t/run/sessions
old() { : >"$1" && touch -d '-3 days' "$1"; }
session() { # id pane: its files, all old
	jq -n --arg p "$2" '{pane: $p, socket: "/s"}' >"$s/$1.json"
	touch -d "-3 days" "$s/$1.json"
	for e in meter tokens checkpoint nudged; do old "$s/$1.$e"; done
	old "$s/.$1.lock"
}
session dead %9
session parked %1
session recent %9
touch "$s/recent.tokens"
old "$s/orphan.tokens"
mkdir "$t/run/statusline-kitty"/{dead,recent}
old "$t/run/statusline-kitty/dead/term"
touch "$t/run/statusline-kitty/recent/term"

u=$t/tmp/claude-1/-proj
mkdir -p "$u"/{11111111-1111-1111-1111-111111111111,22222222-2222-2222-2222-222222222222,33333333-3333-3333-3333-333333333333,55555555-5555-5555-5555-555555555555} "$t/tmp/claude-1/bash-edit-diff/x"
old "$u/11111111-1111-1111-1111-111111111111/f"
touch -d "-3 days" "$u/11111111-1111-1111-1111-111111111111"
chmod 555 "$u/11111111-1111-1111-1111-111111111111"
touch "$u/22222222-2222-2222-2222-222222222222/f"
old "$u/33333333-3333-3333-3333-333333333333/f"
touch -d "-3 days" "$u/33333333-3333-3333-3333-333333333333"
old "$t/tmp/claude-1/bash-edit-diff/x/f"
session 33333333-3333-3333-3333-333333333333 %1

SESSION_SWEEP_TMP="$t/tmp/claude-1" bash "$sweep" >/dev/null
bad=0
expect() {
	local want=$1 f=$2 got=gone
	[ -e "$f" ] && got=kept
	if [ "$got" = "$want" ]; then echo "ok    $want ${f#"$t/run/"}"; else
		echo "WRONG ${f#"$t/run/"}: $got, want $want"
		bad=1
	fi
}
for e in json meter tokens checkpoint nudged; do
	expect gone "$s/dead.$e"
	expect kept "$s/parked.$e"
	expect kept "$s/recent.$e"
done
expect gone "$s/.dead.lock"
expect kept "$s/.parked.lock"
expect gone "$s/orphan.tokens"
expect gone "$t/run/statusline-kitty/dead"
expect kept "$t/run/statusline-kitty/recent"
expect gone "$u/11111111-1111-1111-1111-111111111111"
expect kept "$u/22222222-2222-2222-2222-222222222222"
expect kept "$u/33333333-3333-3333-3333-333333333333"
expect kept "$u/55555555-5555-5555-5555-555555555555"
expect kept "$t/tmp/claude-1/bash-edit-diff/x/f"
exit $bad

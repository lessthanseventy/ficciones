#!/usr/bin/env bash
# The private desktop, end to end: the companion window opens by its binding and is found in the
# picture's window list and in the accessibility tree; a spinner's frames strip holds at least two
# different frames; the live babylon node and the live accessibility socket are untouched.
# Starts a compositor, the shell and a babylon: it stays out of `mise run check` and runs on demand.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
S=scripts/desktop-look.sh
out="$(mktemp -d)"
bad=0
fail() {
	echo "WRONG  $*"
	bad=1
}

live_node() { systemctl --user show babylon.service -p MainPID -p ActiveEnterTimestampMonotonic; }
live_a11y() { stat -c '%i %Y' "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/at-spi/bus_0"; }
node_before="$(live_node)"
case "$node_before" in *MainPID=0*)
	echo "WRONG  the live babylon is not running: nothing to compare"
	exit 1
	;;
esac
a11y_before="$(live_a11y)"

# shellcheck disable=SC2329  # the EXIT trap
cleanup() {
	$S down >/dev/null 2>&1
	rm -rf "$out"
}
trap cleanup EXIT

$S up >/dev/null || {
	echo "WRONG  the private desktop did not come up"
	exit 1
}

# the tray always labels itself "funes"; the panel's own title is FUNES, and only the tree is read
panel_in_tree() { $S tree | grep -q FUNES; }
panel_in_tree && fail "the companion is in the tree before it was opened"
$S keys super+m
$S wait-for layer:hub --timeout 15 || fail "the home's layer never appeared after Super+M"
seen=""
for _ in $(seq 50); do
	panel_in_tree && seen=1 && break
	sleep 0.2
done
[ -n "$seen" ] || fail "the companion panel is not in the accessibility tree"
$S shot "$out/funes.png" >/dev/null
jq -e '[.layers[].namespace] | any(test("hub"))' "$out/funes.json" >/dev/null || fail "the picture's window list has no hub layer"
# Super+M on an open home only focuses the chat; Super+N closes it, so the keys below reach arena's kitty
$S keys super+n
$S wait-for text:never-there --timeout 1 2>/dev/null && fail "wait-for found text that is not there"

# a spinner of our own, in a terminal window of the private desktop
run="$(cat "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/desktop-look.ptr")"

# keys sent in separate calls while arena opens its menu all land, and wait-for sees arena's screen in kitty
$S wait-for text:'⌃space menu' --timeout 30 || fail "wait-for text did not see arena's screen in kitty"
$S keys Escape
$S keys ctrl+space --then-wait 'Go to anything' --timeout 10 || fail "the menu did not open on ctrl+space"
$S keys text:w --then-wait 'Search history' --timeout 10 || fail "the window group did not open after w"
$S keys text:t
closed=""
for _ in $(seq 50); do
	screen="$(kitty @ --to "unix:$run/kitty.sock" get-text 2>/dev/null)" && [ -n "$screen" ] &&
		! grep -qF 'Search history' <<<"$screen" && {
		closed=1
		break
	}
	sleep 0.2
done
[ -n "$closed" ] || fail "the key after the group opened was lost: the menu is still open"
node_pid="$(cat "$run/babylon.pid")"
grep -q "^export BABYLON_URL=http://127.0.0.1:4050" "$run/look.env" && fail "arena and the shell are pointed at the live babylon port"
grep -q "^export BABYLON_URL=" "$run/look.env" || fail "no private babylon address for arena and the shell"
# the live shell matches the same name: only the one on this private runtime dir is ours
shell_pid=""
for p in $(pgrep -f "[a]stal-shell-wrapped"); do
	tr "\0" "\n" <"/proc/$p/environ" 2>/dev/null | grep -qx "XDG_RUNTIME_DIR=$run" && shell_pid="$p" && break
done
[ -n "$shell_pid" ] || fail "no shell of the private desktop found to read its address"
tr "\0" "\n" <"/proc/$shell_pid/environ" 2>/dev/null | grep -qx "BABYLON_URL=$(sed -n 's/^export BABYLON_URL=//p' "$run/look.env")" || fail "the shell does not run with the private babylon address"
# shellcheck disable=SC2016  # the loop is the terminal's own shell
spin='while :; do for c in "|" "/" "-" "\\"; do printf "\r\n   %s   \n" "$c"; sleep 0.05; done; done'
(
	# shellcheck disable=SC1091
	. "$run/look.env"
	env -u CLAUDECODE -u AGENT_WORK kitty --class spinner-look sh -c "$spin" >/dev/null 2>&1 &
)
$S wait-for window:spinner-look --timeout 15 || fail "the spinner window never mapped"
$S frames "$out/spin.png" --every 100ms --for 2s --window spinner-look >"$out/frames.txt"
distinct="$(sed -n 's/^distinct: //p' "$out/frames.txt")"
[ "${distinct:-0}" -ge 2 ] || fail "the spinner's frames are all the same ($distinct distinct)"
[ -s "$out/spin.png" ] && [ -s "$out/spin.gif" ] || fail "frames wrote no strip or gif"

$S down >/dev/null
[ "$node_before" = "$(live_node)" ] || fail "the live babylon node changed"
! kill -0 "$node_pid" 2>/dev/null || fail "the private babylon node outlived the desktop"
[ "$a11y_before" = "$(live_a11y)" ] || fail "the live accessibility socket changed"
[ "$bad" = 0 ] && echo "ok  funes opens by Super+M and is found in the picture and the tree; the spinner moves; the live babylon and bus are untouched"
exit "$bad"

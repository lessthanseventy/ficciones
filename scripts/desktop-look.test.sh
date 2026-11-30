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

$S keys super+m
$S wait-for layer:funes --timeout 15 || fail "the companion layer never appeared after Super+M"
$S wait-for text:FUNES --timeout 15 || fail "the companion is not in the accessibility tree"
$S shot "$out/funes.png" >/dev/null
jq -e '[.layers[].namespace] | any(test("funes"))' "$out/funes.json" >/dev/null || fail "the picture's window list has no funes layer"
# shellcheck disable=SC2016
$S tree | jq -e '[.. | strings] | any(test("funes"; "i"))' >/dev/null || fail "the tree has no funes"
$S keys super+m
$S wait-for text:never-there --timeout 1 2>/dev/null && fail "wait-for found text that is not there"

# a spinner of our own, in a terminal window of the private desktop
run="$(cat "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/desktop-look.ptr")"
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
[ -z "$(pgrep -f "beam.smp.*-sname look" || true)" ] || fail "the private babylon node outlived the desktop"
[ "$a11y_before" = "$(live_a11y)" ] || fail "the live accessibility socket changed"
[ "$bad" = 0 ] && echo "ok  funes opens by Super+M and is found in the picture and the tree; the spinner moves; the live babylon and bus are untouched"
exit "$bad"

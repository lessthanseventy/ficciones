#!/usr/bin/env bash
# Annotating with the F12 dropdown open: the window active just before satty's is the dropdown, not a
# normal window, and once satty is closed the dropdown has the focus again. A fake slurp stands in
# for the picker and, as the real layer does on exit, leaves the focus on a normal window. The focus
# changes are read from the compositor's event socket, so none is missed between samples. Runs THIS
# checkout's shell in the private desktop (starts a compositor; on demand, not in `mise run check`).
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
root=$PWD
S=$root/scripts/desktop-look.sh
tmp="$(mktemp -d)"
cleanup() {
	[ -z "${events_pid:-}" ] || kill "$events_pid" 2>/dev/null
	$S down >/dev/null 2>&1
	rm -rf "$tmp"
}
trap cleanup EXIT
fail() {
	echo "WRONG  $*"
	[ ! -f "$tmp/events" ] || sed 's/^/       /' "$tmp/events"
	exit 1
}

mkdir "$tmp/bin"
cat >"$tmp/bin/slurp" <<'SH'
#!/bin/sh
hyprctl dispatch 'hl.dsp.focus({window="class:arena-look"})' >/dev/null
echo "200,200 600x400"
SH
chmod +x "$tmp/bin/slurp"

PATH="$tmp/bin:$PATH" $S up >/dev/null || fail "the private desktop did not come up"
look="$(cat "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/desktop-look.ptr")/look.env"

# a command in the private desktop's environment
priv() (
	# shellcheck disable=SC1090
	. "$look"
	export XDG_RUNTIME_DIR HOME WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE DBUS_SESSION_BUS_ADDRESS
	"$@"
)
swap_shell() {
	local p
	for p in $(pgrep -x gjs); do
		tr '\0' '\n' <"/proc/$p/environ" | grep -qx "XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR" && kill "$p"
	done
	cd "$root/modules/desktop/shell" || exit 1
	unset CLAUDECODE AGENT_WORK
	PATH="$tmp/bin:$PATH" ASTAL_SHELL_DEV=1 setsid ags run app.tsx >"$tmp/shell.log" 2>&1 &
}
watch_events() {
	exec socat -u "UNIX-CONNECT:$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket2.sock" - >"$tmp/events"
}

# the focused window's class, one per change, from the event log
classes() { sed -n 's/^activewindow>>\([^,]*\),.*/\1/p' "$tmp/events" | uniq; }
last_class() { classes | tail -n 1; }
# wait for the event log to end on CLASS, at most 20 s
until_last() {
	local end=$((SECONDS + 20))
	while [ "$(last_class)" != "$1" ]; do
		[ "$SECONDS" -lt "$end" ] || fail "timed out waiting for $1 to take the focus"
		sleep 0.1
	done
}

priv watch_events &
events_pid=$!
priv swap_shell
$S wait-for layer:astal-shell-bar --timeout 60 >/dev/null || fail "the shell did not come up"
$S keys F12 >/dev/null
$S wait-for window:ficciones.quake --timeout 30 >/dev/null || fail "the dropdown never opened"
until_last ficciones.quake

priv astal-shell -i astal-shell capture annotate region >/dev/null
$S wait-for window:com.gabm.satty --timeout 30 >/dev/null || fail "satty never opened"
until_last com.gabm.satty
before_satty="$(classes | awk '$0 == "com.gabm.satty" { print prev; exit } { prev = $0 }')"
[ "$before_satty" = ficciones.quake ] || fail "the window before satty's was '$before_satty', not the dropdown"

priv hyprctl dispatch 'hl.dsp.window.close({window="class:com.gabm.satty"})' >/dev/null
until_last ficciones.quake
echo "ok: $(classes | paste -sd' ')"

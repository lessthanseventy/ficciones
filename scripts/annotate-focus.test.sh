#!/usr/bin/env bash
# Annotating with the F12 dropdown open: the window active just before satty's is the dropdown, not a
# normal window. A fake slurp stands in for the picker and, as the real layer does on exit, leaves
# the focus on a normal window. Runs THIS checkout's shell in the private desktop (starts a
# compositor; on demand, not in `mise run check`).
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
root=$PWD
S=$root/scripts/desktop-look.sh
tmp="$(mktemp -d)"
cleanup() {
	$S down >/dev/null 2>&1
	rm -rf "$tmp"
}
trap cleanup EXIT

mkdir "$tmp/bin"
cat >"$tmp/bin/slurp" <<'SH'
#!/bin/sh
sleep 0.5
hyprctl dispatch 'hl.dsp.focus({window="class:arena-look"})' >/dev/null
sleep 0.1
echo "200,200 600x400"
SH
chmod +x "$tmp/bin/slurp"

PATH="$tmp/bin:$PATH" $S up >/dev/null || {
	echo "WRONG  the private desktop did not come up"
	exit 1
}
ptr="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/desktop-look.ptr"
look="$(cat "$ptr")/look.env"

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
		tr '\0' '\n' <"/proc/$p/environ" | grep -qx "XDG_RUNTIME_DIR=$(dirname "$look")" && kill "$p"
	done
	sleep 2
	cd "$root/modules/desktop/shell" || exit 1
	unset CLAUDECODE AGENT_WORK
	PATH="$tmp/bin:$PATH" ASTAL_SHELL_DEV=1 setsid ags run app.tsx >"$tmp/shell.log" 2>&1 &
	for _ in $(seq 60); do
		hyprctl layers -j | grep -q astal-shell-bar && break
		sleep 0.5
	done
	sleep 3
}
active() { hyprctl activewindow -j | jq -r '.class // "none"'; }
sample() {
	for _ in $(seq 40); do
		active
		sleep 0.25
	done
}

priv swap_shell
$S keys F12 >/dev/null
sleep 2
[ "$(priv active)" = ficciones.quake ] || {
	echo "WRONG  the dropdown did not take the focus"
	exit 1
}
priv astal-shell -i astal-shell capture annotate region >/dev/null
seen="$(priv sample | uniq | paste -sd' ')"
echo "active windows: $seen"
case "$seen" in
*"ficciones.quake com.gabm.satty") ;;
*)
	echo "WRONG  the window before satty's should be the dropdown"
	exit 1
	;;
esac
echo "ok"

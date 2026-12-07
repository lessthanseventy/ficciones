#!/usr/bin/env bash
# try:test — boot this checkout's guest headless and wait for the shell's bar; check no unit
# failed and the terminal, lock, sound, network, plugins and theme work; copy a picture of it out. Up, checks and down in one call: an agent's Bash cannot reach a guest a later call started.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
vm="$here/try-vm.sh"
timeout="${TRY_TEST_TIMEOUT:-300}"
out="${TRY_TEST_SHOT:-${XDG_RUNTIME_DIR:-/tmp}/try-vm-bar.png}"

state="$("$vm" state)"
red() {
	echo "try:test: $*" >&2
	echo "── qemu ──" >&2
	tail -n 20 "$state/qemu.out" >&2 || true
	echo "── console log (tail) ──" >&2
	tail -n 40 "$state/console.log" >&2 || true
	echo "── guest journalctl --user -b (tail) ──" >&2
	"$vm" ssh journalctl --user -b --no-pager -n 60 >&2 || true
	exit 1
}
trap '"$vm" down >/dev/null' EXIT

host_db="$HOME/.local/state/babylon/babylon.db"

"$vm" up --headless || red "the guest did not come up"
started="$(cat "$state/started")"

bar=0
for _ in $(seq "$((timeout / 3))"); do
	# shellcheck disable=SC2016 # expanded in the guest
	if "$vm" ssh 'systemctl --user is-active -q astal-shell &&
		HYPRLAND_INSTANCE_SIGNATURE=$(ls "$XDG_RUNTIME_DIR/hypr" | head -1) \
		~/.nix-profile/bin/hyprctl layers -j | grep -q "\"namespace\": *\"astal-shell-bar\""' 2>/dev/null; then
		bar=1
		break
	fi
	sleep 3
done
[ "$bar" = 1 ] || red "no astal-shell-bar layer within ${timeout}s"
echo "try:test: the bar is up, $(($(date +%s) - started))s from up"

"$vm" ssh systemctl is-active -q home-manager-andrew || red "home-manager's activation did not finish"
# shellcheck disable=SC2016 # expanded in the guest
errors="$("$vm" ssh 'HYPRLAND_INSTANCE_SIGNATURE=$(ls "$XDG_RUNTIME_DIR/hypr" | head -1) ~/.nix-profile/bin/hyprctl configerrors')"
[ -z "$(printf %s "$errors" | tr -d '[:space:]')" ] || red "Hyprland's config has errors: $errors"

# What every guest command starts with: hyprctl pointing at the running Hyprland.
# shellcheck disable=SC2016 # expanded in the guest
prelude='export HYPRLAND_INSTANCE_SIGNATURE=$(ls "$XDG_RUNTIME_DIR/hypr" | head -1); hyprctl() { ~/.nix-profile/bin/hyprctl "$@"; };'
# in_guest CMD: run CMD in the guest after the prelude
in_guest() { "$vm" ssh "$prelude $1"; }
# wait_for WHAT CMD: CMD succeeds in the guest within the timeout
wait_for() {
	for _ in $(seq "$((timeout / 3))"); do
		in_guest "$2" >/dev/null 2>&1 && return 0
		sleep 3
	done
	red "$1 did not happen within ${timeout}s"
}

failed="$(
	"$vm" ssh systemctl --user --failed --no-legend
	"$vm" ssh systemctl --failed --no-legend
)"
[ -z "$(printf %s "$failed" | tr -d '[:space:]')" ] || red "failed units: $failed"

[ "$(in_guest "hyprctl dispatch 'hl.dsp.exec_cmd(\"kitty\")'")" = ok ] || red "the kitty dispatch was refused"
wait_for "a kitty window" 'hyprctl clients -j | grep -q "\"class\": \"kitty\""'

"$vm" ssh sudo loginctl lock-sessions
# hyprlock is a session lock, not a layer; logind's unlock does not end it, its SIGUSR1 does
wait_for "the lock" 'pgrep -x hyprlock'
"$vm" ssh pkill -USR1 -x hyprlock
wait_for "the unlock" '! pgrep -x hyprlock'

# fails when there is no default sink; a starred line in `wpctl status` could be a default source
wait_for "a default sink" 'wpctl inspect @DEFAULT_AUDIO_SINK@'
wait_for "a connected network" 'nmcli -t general | grep -q "^connected"'

plugins="$(in_guest 'hyprctl plugin list')"
for p in hyprexpo HyprWindowShade; do
	printf %s "$plugins" | grep -q "$p" || red "plugin $p is not loaded: $plugins"
done

"$vm" ssh 'test -d /run/current-system/sw/share/themes/catppuccin-mocha-yellow-standard+default' ||
	red "the GTK theme directory is missing"

# the board: babylon on the copy writes board.json, and arena shows a goal from it
# shellcheck disable=SC2016 # expanded in the guest
wait_for "the board's board.json" 'jq -e . "$XDG_RUNTIME_DIR/babylon/board.json"'
# from the guest's own board.json: the live board moves while this runs.
# Any goal will do: arena opens on Want, whose backlog panel names each goal that holds a backlog ticket, in its own order.
# The host's board is copied, so what it holds decides which names exist.
# shellcheck disable=SC2016 # expanded in the guest
names="$(in_guest 'jq -r ".plan.goals[].short // empty | .[0:10]" "$XDG_RUNTIME_DIR/babylon/board.json"' | grep -v "'" || true)"
# A board with no goals (all landed) still draws the backlog panel's "everything" line.
[ -n "$names" ] || names=everything
patterns=""
while IFS= read -r name; do patterns+=" -e '$name'"; done <<<"$names"
# shellcheck disable=SC2016 # expanded in the guest
[ "$(in_guest 'hyprctl dispatch "hl.dsp.exec_cmd(\"kitty --class arena-try -o allow_remote_control=socket-only --listen-on unix:$XDG_RUNTIME_DIR/arena-try.sock arena\")"')" = ok ] ||
	red "the arena dispatch was refused"
wait_for "an arena window" 'hyprctl clients -j | grep -q "\"class\": *\"arena-try\""'
# shellcheck disable=SC2016 # expanded in the guest
wait_for "a goal's name on arena's screen" "kitty @ --to unix:\$XDG_RUNTIME_DIR/arena-try.sock get-text | grep -qF$patterns"
# once, not waited for: a retry would pass as soon as a real claude happened to exit
in_guest '! pgrep -f "(^|/)claude( |\$)"' || red "a claude is running in the guest"
# the host's babylon writes its board while this runs, so its mtime proves nothing: the guest must hold a file of its own
[ "$(stat -Lc %i "$state/share/stack/babylon.db")" != "$(stat -Lc %i "$host_db")" ] || red "the guest's board is the host's file, not a copy"

# give the bar a moment to paint its first frame before the picture
sleep 3
# shellcheck disable=SC2016 # expanded in the guest
"$vm" ssh 'WAYLAND_DISPLAY=$(cd "$XDG_RUNTIME_DIR" && ls -d wayland-[0-9] | head -1) ~/.nix-profile/bin/grim -t png -' >"$out" ||
	red "grim failed in the guest"
echo "try:test: green; picture at $out"

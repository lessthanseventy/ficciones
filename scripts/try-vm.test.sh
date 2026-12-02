#!/usr/bin/env bash
# try:test — boot this checkout's guest headless and wait for the shell's bar; copy a picture of
# it out. Up, checks and down in one call: an agent's Bash cannot reach a guest a later call started.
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

# give the bar a moment to paint its first frame before the picture
sleep 3
# shellcheck disable=SC2016 # expanded in the guest
"$vm" ssh 'WAYLAND_DISPLAY=$(cd "$XDG_RUNTIME_DIR" && ls -d wayland-[0-9] | head -1) ~/.nix-profile/bin/grim -t png -' >"$out" ||
	red "grim failed in the guest"
echo "try:test: green; picture at $out"

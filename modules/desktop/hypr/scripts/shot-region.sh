#!/usr/bin/env bash
# Screenshot with flameshot (select, annotate, copy/save — Andrew, 2026-09-07). With two monitors
# flameshot 15 on Wayland opens a monitor picker first and cannot be told to skip it, so this
# answers it for the user: the monitor under the pointer (the focused one if the pointer is
# nowhere), by sending that monitor's number to the picker window alone. The overlay then opens
# on that monitor; the flameshot-overlay rule in hyprland.lua floats it fullscreen.
#   shot-region.sh          select freely
#   shot-region.sh repeat   flameshot's last region pre-selected
# The capture comes out --raw and goes to wl-copy: flameshot (Qt6/Wayland) exits on copy and a
# Wayland selection dies with its owner, so the clipboard stayed empty. wl-copy forks
# and holds it; cliphist's watcher stores it as usual.
set -euo pipefail
args=(gui --raw)
[[ "${1:-}" == "repeat" ]] && args+=(--last-region)
tmp=$(mktemp --suffix=.png)
trap 'rm -f "$tmp"' EXIT

# The picker's number for a monitor is its position in hyprctl's list, from 1.
monitors=$(hyprctl monitors -j)
if [[ $(jq length <<<"$monitors") -gt 1 ]]; then
	read -r px py < <(hyprctl cursorpos -j | jq -r '"\(.x) \(.y)"')
	pick=$(jq -r --argjson x "$px" --argjson y "$py" '
		(to_entries | map(select(.value.x <= $x and $x < .value.x + .value.width / .value.scale
			and .value.y <= $y and $y < .value.y + .value.height / .value.scale))[0].key
		// (to_entries | map(select(.value.focused))[0].key)) + 1' <<<"$monitors")
	flameshot "${args[@]}" >"$tmp" &
	flame=$!
	for _ in $(seq 40); do
		addr=$(hyprctl clients -j | jq -r 'map(select(.title == "flameshot"))[0].address // empty')
		[[ -n "$addr" ]] && break
		sleep 0.1
	done
	[[ -n "${addr:-}" ]] && hyprctl dispatch "hl.dsp.send_shortcut({ mods = '', key = '$pick', window = 'address:$addr' })" >/dev/null || true
	wait "$flame" || true
else
	flameshot "${args[@]}" >"$tmp" || true
fi
[[ -s "$tmp" ]] && wl-copy --type image/png <"$tmp" # Esc → empty file → clipboard untouched

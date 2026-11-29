#!/usr/bin/env bash
# Hyprland CPU with each decoration option off in turn, on the live compositor. Leave the desktop
# untouched while it runs: every sample is only as quiet as the desktop is. Options are set with
# `hyprctl eval` (the Lua config has no `keyword`) and restored on exit.
set -euo pipefail

secs=${1:-10}
pid=$(pgrep -x Hyprland | head -1) || true
[[ -n $pid ]] || { echo "no Hyprland running" >&2; exit 1; }
hz=$(getconf CLK_TCK)

ticks() { awk '{print $14 + $15}' "/proc/$pid/stat"; }
sample() {
	local a b
	a=$(ticks)
	sleep "$secs"
	b=$(ticks)
	awk -v d=$((b - a)) -v hz="$hz" -v s="$secs" 'BEGIN { printf "%.1f%%", 100 * d / (hz * s) }'
}
val() { hyprctl getoption "$1" | awk -F': ' '/^(bool|float|int):/ {print $2; exit}'; }

# "decoration:shadow:enabled" false -> hl.config({decoration={shadow={enabled=false}}})
setopt() {
	local IFS=: parts lua close="" p
	read -ra parts <<<"$1"
	lua="hl.config({"
	for p in "${parts[@]:0:${#parts[@]}-1}"; do
		lua+="$p={"
		close+="}"
	done
	lua+="${parts[-1]}=$2$close})"
	hyprctl eval "$lua" >/dev/null
}

# name | options | value while off
cases=(
	"shadow|decoration:shadow:enabled|false"
	"glow|decoration:glow:enabled|false"
	"wobble|decoration:wobble:enabled|false"
	"glass|decoration:active_opacity decoration:inactive_opacity|1.0"
	"dim_inactive|decoration:dim_inactive|false"
)

declare -A saved
for c in "${cases[@]}"; do
	IFS='|' read -r _ opts _ <<<"$c"
	for o in $opts; do
		saved[$o]=$(val "$o")
		[[ -n ${saved[$o]} ]] || { echo "cannot read $o; nothing changed" >&2; exit 1; }
	done
done
# one failed restore must not leave the rest off
restore() { for o in "${!saved[@]}"; do setopt "$o" "${saved[$o]}" || echo "could not restore $o=${saved[$o]}" >&2; done; }
trap restore EXIT

echo "load: $(cut -d' ' -f1-3 /proc/loadavg)   sample: ${secs}s   pid: $pid"
echo "glass now: active_opacity=${saved[decoration:active_opacity]} (1.0 means glass is off, so its row is a no-op)"
echo "baseline        $(sample)"
for c in "${cases[@]}"; do
	IFS='|' read -r name opts off <<<"$c"
	for o in $opts; do setopt "$o" "$off"; done
	echo "$(printf '%-15s' "$name off") $(sample)"
	restore
done
for c in "${cases[@]}"; do
	IFS='|' read -r _ opts off <<<"$c"
	for o in $opts; do setopt "$o" "$off"; done
done
echo "all off         $(sample)"
restore
echo "baseline again  $(sample)"

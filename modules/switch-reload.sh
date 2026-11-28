#!/usr/bin/env bash
# switch-reload OLD-GEN NEW-GEN: reload each running program whose files differ between two
# home-manager generations, then say what still needs a new terminal, Claude session or login.
# OLD-GEN may be empty (a first switch: everything counts as changed). SWITCH_RELOAD_DRY=1
# prints the plan without touching anything. TMUX_BIN and HYPRCTL name the binaries to use;
# Hyprland's is the profile's, whose hyprctl speaks to the running compositor.
set -uo pipefail

old=${1:-}
new=$2
dry=${SWITCH_RELOAD_DRY:-}
if [ -z "${HYPRCTL:-}" ]; then
	for c in "$(command -v hyprctl 2>/dev/null)" "$HOME/.nix-profile/bin/hyprctl"; do
		[ -x "$c" ] && HYPRCTL=$c && break
	done
fi

# home-files paths, or home-path/… for the profile; a directory compares as a tree
changed() {
	local p
	for p in "$@"; do
		case $p in home-path/*) ;; *) p=home-files/$p ;; esac
		[ -e "$old/$p" ] || [ -e "$new/$p" ] || continue
		[ -n "$old" ] && diff -rq "$old/$p" "$new/$p" >/dev/null 2>&1 || return 0
	done
	return 1
}

reloaded=() failed=() terminal=() claude=() login=()

attempt() {
	local name=$1
	shift
	if [ -n "$dry" ] || "$@" >/dev/null 2>&1; then reloaded+=("$name"); else failed+=("$name"); fi
}

hypr_reload() {
	local inst ok=1
	for inst in "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"/hypr/*/; do
		[ -S "$inst.socket.sock" ] || continue
		HYPRLAND_INSTANCE_SIGNATURE=$(basename "$inst") "$HYPRCTL" reload || ok=0
	done
	[ "$ok" = 1 ]
}

ghostty_reload() {
	pkill -USR2 -x ghostty || return 1
	[ ! -x "$HOME/.local/bin/ficciones-recolor" ] || "$HOME/.local/bin/ficciones-recolor"
}

hypr_running() {
	[ -n "$dry" ] && return 0
	[ -n "${HYPRCTL:-}" ] && compgen -G "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr/*/.socket.sock" >/dev/null
}

if changed .config/tmux/tmux.conf && { [ -n "$dry" ] || "${TMUX_BIN:-tmux}" has-session 2>/dev/null; }; then
	attempt tmux "${TMUX_BIN:-tmux}" source-file "$HOME/.config/tmux/tmux.conf"
fi
# the theme files Hyprland and ghostty read are links into ~/.config/ficciones/theme, so a palette
# change shows in the generation only under ficciones/themes
if changed .config/hypr/hyprland.lua .config/hypr/host.lua .config/hypr/scripts .config/hypr/shaders .config/ficciones/themes && hypr_running; then
	attempt Hyprland hypr_reload
fi
# SIGUSR2 is ghostty's reload_config on Linux only; open surfaces keep their colours until recoloured
if changed .config/ghostty .config/ficciones/themes && { [ -n "$dry" ] || { [ "$(uname)" = Linux ] && pgrep -x ghostty >/dev/null; }; }; then
	attempt ghostty ghostty_reload
fi

units=()
d=.config/systemd/user
for f in $( (
	ls "$old/home-files/$d" 2>/dev/null
	ls "$new/home-files/$d" 2>/dev/null
) | sort -u); do
	case $f in *.wants) continue ;; esac
	changed "$d/$f" && units+=("${f%.*}")
done

changed .zshrc && terminal+=(zsh)
changed .claude/CLAUDE.md && claude+=(CLAUDE.md)
changed .claude/skills && claude+=(skills)
changed .config/environment.d home-path/etc/profile.d/hm-session-vars.sh && login+=("session variables")

say() {
	local head=$1 list
	shift
	[ $# -gt 0 ] || return 0
	list=$(printf '%s, ' "$@")
	echo "$head ${list%, }"
}
say "switch: reloaded" "${reloaded[@]}"
say "switch: did not reload (run it by hand)" "${failed[@]}"
say "switch: systemd restarted the running units among" "${units[@]}"
say "switch: needs a new terminal for" "${terminal[@]}"
say "switch: needs a new Claude session for" "${claude[@]}"
say "switch: needs a new login for" "${login[@]}"
[ ${#reloaded[@]} -eq 0 ] && [ ${#failed[@]} -eq 0 ] && [ ${#units[@]} -eq 0 ] &&
	[ ${#terminal[@]} -eq 0 ] && [ ${#claude[@]} -eq 0 ] && [ ${#login[@]} -eq 0 ] &&
	echo "switch: nothing running needs a reload"
[ ${#failed[@]} -eq 0 ]

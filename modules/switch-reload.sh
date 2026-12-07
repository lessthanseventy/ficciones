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
if [ -z "${HYPRCTL+set}" ]; then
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

reloaded=() failed=() terminal=() claude=() login=() waiting=()

attempt() {
	local name=$1
	shift
	if [ -n "$dry" ] || "$@" >/dev/null 2>&1; then reloaded+=("$name"); else failed+=("$name"); fi
}

# a dead instance leaves its socket behind: only one that answers is running
hypr_live() {
	local inst sig
	for inst in "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"/hypr/*/; do
		[ -e "$inst.socket.sock" ] || continue
		sig=$(basename "$inst")
		HYPRLAND_INSTANCE_SIGNATURE=$sig "$HYPRCTL" version >/dev/null 2>&1 && echo "$sig"
	done
}

# a clean config answers "no errors" or nothing at all (scripts/try-vm.test.sh reads blank as clean)
hypr_errors() {
	local e
	e=$(HYPRLAND_INSTANCE_SIGNATURE=$1 "$HYPRCTL" configerrors 2>&1)
	[ "$e" = "no errors" ] || [ -z "${e//[[:space:]]/}" ] || echo "$e"
}

# A reload that errors leaves a banner up until the next one. Retried once, and its words
# kept for the summary, so a banner always leaves a trace in the switch's output.
hypr_cleared=() hypr_stuck=()
hypr_reload() {
	local sig ok=1 e after
	for sig in "$@"; do
		HYPRLAND_INSTANCE_SIGNATURE=$sig "$HYPRCTL" reload || ok=0
		e=$(hypr_errors "$sig")
		[ -n "$e" ] || continue
		sleep "${SWITCH_RELOAD_PAUSE:-1}"
		HYPRLAND_INSTANCE_SIGNATURE=$sig "$HYPRCTL" reload || ok=0
		after=$(hypr_errors "$sig")
		if [ -z "$after" ]; then
			hypr_cleared+=("$e")
		else
			hypr_stuck+=("$after")
			ok=0
		fi
	done
	[ "$ok" = 1 ]
}

kitty_reload() {
	pkill -USR1 -x kitty || return 1
	[ ! -x "$HOME/.local/bin/ficciones-recolor" ] || "$HOME/.local/bin/ficciones-recolor"
}

if changed .config/tmux/tmux.conf && { [ -n "$dry" ] || "${TMUX_BIN:-tmux}" has-session 2>/dev/null; }; then
	attempt tmux "${TMUX_BIN:-tmux}" source-file "$HOME/.config/tmux/tmux.conf"
fi
# the theme files Hyprland and kitty read are links into ~/.config/ficciones/theme, so a palette
# change shows in the generation only under ficciones/themes
if changed .config/hypr/hyprland.lua .config/hypr/host.lua .config/hypr/scripts .config/hypr/shaders .config/ficciones/themes; then
	if [ -n "$dry" ]; then
		attempt Hyprland true
	elif compgen -G "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr/*/.socket.sock" >/dev/null; then
		if [ -z "${HYPRCTL:-}" ]; then
			failed+=("Hyprland (no hyprctl found)")
		else
			mapfile -t live < <(hypr_live)
			[ ${#live[@]} -eq 0 ] || attempt Hyprland hypr_reload "${live[@]}"
		fi
	fi
fi
# SIGUSR1 is kitty's reload of its config, and of the theme that includes; windows already open
# keep their colours until recoloured over the sockets
if changed .config/kitty .config/ficciones/themes && { [ -n "$dry" ] || pgrep -x kitty >/dev/null; }; then
	attempt kitty kitty_reload
fi

units=()
d=.config/systemd/user
for f in $( (
	ls "$old/home-files/$d" 2>/dev/null
	ls "$new/home-files/$d" 2>/dev/null
) | sort -u); do
	case $f in *.wants) continue ;; esac
	changed "$d/$f" || continue
	# keep-old: the switch left it on the old build, to move when the human is away
	if grep -qs "^X-SwitchMethod=keep-old" "$new/home-files/$d/$f" && [[ $f == *.service ]]; then
		waiting+=("${f%.*}")
	else
		units+=("${f%.*}")
	fi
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
[ ${#hypr_cleared[@]} -eq 0 ] || printf "switch: Hyprland's reload raised a config error, and a second reload cleared it:\n%s\n" "${hypr_cleared[@]}"
[ ${#hypr_stuck[@]} -eq 0 ] || printf "switch: Hyprland's config errors after two reloads:\n%s\n" "${hypr_stuck[@]}"
say "switch: systemd restarted the running units among" "${units[@]}"
say "switch: waiting to move to the new build (on idle, or mise run shell:restart):" "${waiting[@]}"
[ ${#waiting[@]} -eq 0 ] || [ -n "$dry" ] || "${PENDING_BIN:-$HOME/.local/bin/ficciones-restart-pending}" add "${waiting[@]}" || true
say "switch: needs a new terminal for" "${terminal[@]}"
say "switch: needs a new Claude session for" "${claude[@]}"
say "switch: needs a new login for" "${login[@]}"
[ ${#reloaded[@]} -eq 0 ] && [ ${#failed[@]} -eq 0 ] && [ ${#units[@]} -eq 0 ] && [ ${#waiting[@]} -eq 0 ] &&
	[ ${#terminal[@]} -eq 0 ] && [ ${#claude[@]} -eq 0 ] && [ ${#login[@]} -eq 0 ] &&
	echo "switch: nothing running needs a reload"
[ ${#failed[@]} -eq 0 ]

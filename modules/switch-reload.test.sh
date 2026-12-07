#!/usr/bin/env bash
# modules/switch-reload.sh: a generation diff yields the right reload list and summary
reload="$(cd "$(dirname "$0")" && pwd)/switch-reload.sh"
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT

put() { mkdir -p "$(dirname "$1")" && printf '%s\n' "$2" >"$1"; }
gen() {
	local g=$t/$1
	put "$g/home-files/.config/tmux/tmux.conf" "set -g mouse on"
	put "$g/home-files/.config/hypr/hyprland.lua" "-- hypr"
	put "$g/home-files/.config/hypr/hypridle.conf" "general {}"
	put "$g/home-files/.config/kitty/kitty.conf" "font_size 14"
	put "$g/home-files/.config/ficciones/themes/uqbar/hypr-theme.lua" "-- amber"
	put "$g/home-files/.config/systemd/user/astal-shell.service" "[Service]"
	put "$g/home-files/.config/systemd/user/hypridle.service" "[Service]"
	mkdir -p "$g/home-files/.config/systemd/user/default.target.wants"
	put "$g/home-files/.zshrc" "# zsh"
	put "$g/home-files/.claude/CLAUDE.md" "# rules"
	put "$g/home-path/etc/profile.d/hm-session-vars.sh" "export A=1"
}

bad=0
expect() {
	local name=$1 want=$2 got
	got=$(SWITCH_RELOAD_DRY=1 bash "$reload" "$t/old" "$t/new")
	if [ "$got" != "$want" ]; then
		printf 'FAIL %s\n--- want\n%s\n--- got\n%s\n' "$name" "$want" "$got"
		bad=1
	fi
}
reset() { rm -rf "$t/old" "$t/new" && gen old && gen new; }

reset
expect "no change" "switch: nothing running needs a reload"

reset
put "$t/new/home-files/.config/tmux/tmux.conf" "set -g mouse off"
expect "tmux.conf" "switch: reloaded tmux"

reset
put "$t/new/home-files/.config/ficciones/themes/uqbar/hypr-theme.lua" "-- violet"
expect "a palette" "switch: reloaded Hyprland, kitty"

reset
put "$t/new/home-files/.config/hypr/hypridle.conf" "general { lock_cmd = x }"
put "$t/new/home-files/.config/systemd/user/hypridle.service" "[Service]
X-Restart-Triggers=new"
expect "hypridle is the unit's, not Hyprland's" "switch: systemd restarted the running units among hypridle"

reset
put "$t/new/home-files/.config/systemd/user/tmux-save.timer" "[Timer]"
rm "$t/new/home-files/.config/systemd/user/astal-shell.service"
expect "units added and removed" "switch: systemd restarted the running units among astal-shell, tmux-save"

reset
put "$t/new/home-files/.config/systemd/user/astal-shell.service" "[Unit]
X-SwitchMethod=keep-old"
put "$t/new/home-files/.config/systemd/user/hypridle.service" "[Service]
X-Restart-Triggers=new"
expect "keep-old units wait for idle" "switch: systemd restarted the running units among hypridle
switch: waiting to move to the new build (on idle, or mise run shell:restart): astal-shell"

reset
put "$t/new/home-files/.zshrc" "# zsh 2"
put "$t/new/home-files/.claude/CLAUDE.md" "# rules 2"
put "$t/new/home-path/etc/profile.d/hm-session-vars.sh" "export A=2"
expect "start-only" "switch: needs a new terminal for zsh
switch: needs a new Claude session for CLAUDE.md
switch: needs a new login for session variables"

reset
rm -rf "$t/old"
got=$(SWITCH_RELOAD_DRY=1 bash "$reload" "" "$t/new")
case $got in *"reloaded tmux, Hyprland, kitty"*"new login for session variables"*) ;; *)
	printf 'FAIL first switch\n%s\n' "$got"
	bad=1
	;;
esac

reset
put "$t/new/home-files/.config/tmux/tmux.conf" "set -g mouse off"
got=$(TMUX_BIN=false bash "$reload" "$t/old" "$t/new")
[ "$got" = "switch: nothing running needs a reload" ] || {
	printf 'FAIL no tmux server: %s\n' "$got"
	bad=1
}

hypr() {
	local want=$1 got
	shift
	got=$(env "$@" XDG_RUNTIME_DIR="$t/run" TMUX_BIN=false bash "$reload" "$t/old" "$t/new")
	[ "$got" = "$want" ] || {
		printf 'FAIL hyprland %s\n--- want\n%s\n--- got\n%s\n' "$*" "$want" "$got"
		bad=1
	}
}
reset
put "$t/new/home-files/.config/hypr/hyprland.lua" "-- hypr 2"
put "$t/run/hypr/live/.socket.sock" ""
put "$t/run/hypr/dead/.socket.sock" ""
cat >"$t/hyprctl" <<'SH'
#!/bin/sh
[ "$HYPRLAND_INSTANCE_SIGNATURE" = live ] || exit 1
[ "$1" = reload ] && echo "$HYPRLAND_INSTANCE_SIGNATURE" >>"$(dirname "$0")/reloads"
exit 0
SH
chmod +x "$t/hyprctl"
hypr "switch: reloaded Hyprland" HYPRCTL="$t/hyprctl"
[ "$(cat "$t/reloads")" = live ] || {
	printf 'FAIL hyprland reloads: %s\n' "$(cat "$t/reloads")"
	bad=1
}
hypr "switch: did not reload (run it by hand) Hyprland (no hyprctl found)" HYPRCTL=

# configerrors answers the next line of $t/errors per query, "no errors" once they run out
cat >"$t/hyprctl-errs" <<'SH'
#!/bin/sh
d=$(dirname "$0")
[ "$HYPRLAND_INSTANCE_SIGNATURE" = live ] || exit 1
case $1 in
reload) echo x >>"$d/reloads" ;;
configerrors)
	n=$(($(cat "$d/queries" 2>/dev/null || echo 0) + 1))
	echo "$n" >"$d/queries"
	line=$(sed -n "${n}p" "$d/errors")
	[ -n "$line" ] && printf '%s\nstack traceback:\n' "$line" || printf '%s\n' "${HYPR_CLEAN-no errors}"
	;;
esac
exit 0
SH
chmod +x "$t/hyprctl-errs"
put "$t/run/hypr/live/.socket.sock" ""
rm -f "$t/reloads" "$t/queries"
put "$t/errors" "cannot open theme.lua"
hypr "switch: reloaded Hyprland
switch: Hyprland's reload raised a config error, and a second reload cleared it:
cannot open theme.lua
stack traceback:" HYPRCTL="$t/hyprctl-errs" SWITCH_RELOAD_PAUSE=0
[ "$(wc -l <"$t/reloads")" = 2 ] || {
	printf 'FAIL hyprland retry: %s reloads, not 2\n' "$(wc -l <"$t/reloads")"
	bad=1
}
rm -f "$t/reloads" "$t/queries"
put "$t/errors" "unknown config key 'nope'
unknown config key 'nope'"
hypr "switch: did not reload (run it by hand) Hyprland
switch: Hyprland's config errors after two reloads:
unknown config key 'nope'
stack traceback:" HYPRCTL="$t/hyprctl-errs" SWITCH_RELOAD_PAUSE=0
rm -f "$t/reloads" "$t/queries" "$t/errors"
touch "$t/errors"
hypr "switch: reloaded Hyprland" HYPRCTL="$t/hyprctl-errs" SWITCH_RELOAD_PAUSE=0
[ "$(wc -l <"$t/reloads")" = 1 ] || {
	printf 'FAIL hyprland clean reload retried: %s reloads\n' "$(wc -l <"$t/reloads")"
	bad=1
}
# a clean config may answer a blank line instead of "no errors"
rm -f "$t/reloads" "$t/queries"
hypr "switch: reloaded Hyprland" HYPRCTL="$t/hyprctl-errs" SWITCH_RELOAD_PAUSE=0 HYPR_CLEAN=
[ "$(wc -l <"$t/reloads")" = 1 ] || {
	printf 'FAIL hyprland blank configerrors retried: %s reloads\n' "$(wc -l <"$t/reloads")"
	bad=1
}
rm -r "$t/run/hypr/live"
hypr "switch: nothing running needs a reload" HYPRCTL="$t/hyprctl"

[ "$bad" = 0 ] && echo "switch-reload: ok"
exit "$bad"

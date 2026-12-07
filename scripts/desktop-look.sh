#!/usr/bin/env bash
# A private copy of the desktop a session can look at and drive: headless Hyprland on its own
# runtime dir and buses (scripts/headless-desktop.sh), the shell, a terminal running arena, and a
# babylon of its own on a COPY of the live database. It opens nothing on the human's screen and
# takes no focus: Hyprland nests in the live one for its protocols (no headless host has xdg_wm_base 6),
# its window is the live config's hidden special:agents one, and every output of it is a headless one.
#
#   up | down | status
#   shot OUT.png [--window REGEX]      PNG of the screen or one window/layer; OUT.json lists windows and layers
#   keys KEY… [--then-wait STR [--timeout S]]   real key events: super+m ctrl+shift+a Return, text:hello;
#                                      --then-wait returns once STR is on screen, so the next call's keys are not lost to a menu still opening
#   click X Y [right]                  pointer move + click, output coordinates
#   wait-for window:RE|layer:RE|text:STR|role:ROLE [--timeout S]
#   frames OUT.png [--every 100ms] [--for 2s] [--window REGEX]   strip of N frames in OUT.png, OUT.gif beside it
#   tree                               the accessibility tree as JSON
#
# babylon here is never the node `babylon` and never has the live cookie; it is stopped by its pid.
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
ptr="${XDG_RUNTIME_DIR:-/tmp}/desktop-look.ptr"
real_home="${DESKTOP_LOOK_HOME:-$HOME}"
live_db="$real_home/.local/state/babylon/babylon.db"
live_rel="$real_home/.local/share/babylon/rel/bin/babylon"

die() {
	echo "desktop-look: $*" >&2
	exit 1
}

# The private session's env, written by `up` once everything is running.
load() {
	[ -f "$ptr" ] || die "no private desktop running (mise run desktop:look)"
	run="$(cat "$ptr")"
	[ -f "$run/look.env" ] || die "the private desktop is not ready"
	# shellcheck disable=SC1091
	. "$run/look.env"
	# shellcheck disable=SC2154  # from look.env
	kill -0 "$session_pid" 2>/dev/null || die "the private desktop is gone (stale $ptr)"
	# these verbs send input and the live desktop has a socket of the same name: only ever the private one
	case "$XDG_RUNTIME_DIR" in /tmp/hd.*) ;; *) die "refusing: $XDG_RUNTIME_DIR is not a private runtime dir" ;; esac
	[ -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ] || die "no socket $WAYLAND_DISPLAY in the private runtime dir"
}

h() { HYPRLAND_INSTANCE_SIGNATURE="$sig" timeout 15 hyprctl "$@"; }

# ---------------------------------------------------------------------------------------------
session() {
	run="$XDG_RUNTIME_DIR"
	mkdir -p "$run/bin" "$run/tmux" "$run/hypr-conf" "$run/shots"
	export TMUX_TMPDIR="$run/tmux"
	unset TMUX TMUX_PANE
	pids=()
	# every process this session started, by pid: nothing is stopped by name
	trap 'for p in "${pids[@]}"; do kill -9 -- -"$p" 2>/dev/null || kill -9 "$p" 2>/dev/null || true; done; tmux -L look kill-server 2>/dev/null || true' EXIT
	trap 'exit 143' TERM INT HUP

	# fonts and the theme the shell reads, as the human has them
	mkdir -p "$HOME/.config/ficciones"
	ln -s "$real_home/.nix-profile" "$HOME/.nix-profile"
	ln -s "$real_home/.config/fontconfig" "$HOME/.config/fontconfig"
	ln -s "$real_home/.config/ficciones/theme" "$HOME/.config/ficciones/theme"
	ln -s "$real_home/.local/share/fonts" "$HOME/.local/share/fonts" 2>/dev/null || true

	# stubs first on PATH: nothing here reaches the human's systemd user manager or starts a Claude
	printf '#!/bin/sh\ncase "$*" in *-environment*) exit 0 ;; esac\nexec %s "$@"\n' "$(command -v systemctl)" >"$run/bin/systemctl"
	printf '#!/bin/sh\nexit 0\n' >"$run/bin/dbus-update-activation-environment"
	printf '#!/bin/sh\nexit 0\n' >"$run/bin/claude"
	chmod +x "$run/bin/"*
	export PATH="$run/bin:$PATH"

	export XDG_STATE_HOME="$run/state" XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_CACHE_HOME="$HOME/.cache"
	# `babylon` falls back to the live node's port: point arena and the shell at a dead one unless a private one starts
	export BABYLON_URL="http://127.0.0.1:9/"
	babylon_up

	# Hyprland: the repo's own config, autostart off, host.lua with no monitors
	local hd="$run/hypr-conf"
	: >"$hd/host.lua"
	(cd "$here" && nix eval --raw --impure --expr \
		'(import ./modules/desktop/theme/render.nix { lib = (builtins.getFlake (toString ./.)).inputs.nixpkgs.lib; }).hyprlandThemeLua') >"$hd/theme.lua"
	cp -r "$here/modules/desktop/hypr/scripts" "$hd/scripts"
	local launch=(Hyprland)
	command -v start-hyprland >/dev/null && launch=(start-hyprland --)
	env WAYLAND_DISPLAY="$DESKTOP_LOOK_HOST" FICCIONES_HYPRDIR="$hd" FICCIONES_HYPR_NO_AUTOSTART=1 \
		HYPRLAND_NO_SD_VARS=1 HYPRLAND_NO_SD_TARGET=1 \
		setsid "${launch[@]}" --config "$here/modules/desktop/hypr/hyprland.lua" >"$run/hyprland.log" 2>&1 &
	pids+=($!)
	sig=""
	for _ in $(seq 80); do
		sleep 0.25
		sig="$(find "$run/hypr" -mindepth 1 -maxdepth 1 -printf "%f\n" 2>/dev/null | head -1 || true)"
		[ -n "$sig" ] && [ -S "$run/hypr/$sig/.socket.sock" ] && h version >/dev/null 2>&1 && break
		sig=""
	done
	[ -n "$sig" ] || {
		tail -q -n 25 "$run/hyprland.log" "$run"/hypr/*/hyprland.log "$HOME"/.cache/hyprland/*.txt >&2
		die "Hyprland never came up"
	}
	h output create headless >/dev/null
	h output remove WAYLAND-1 >/dev/null
	# one logical pixel per pixel of the picture, so a click at the coordinates of a shot lands there
	h eval 'hl.monitor({ output = "HEADLESS-1", mode = "1920x1080@60", position = "0x0", scale = 1 })' >/dev/null
	wl="$(h instances -j | jq -r --arg i "$sig" '.[] | select(.instance == $i) | .wl_socket')"
	[ -n "$wl" ] && [ "$wl" != null ] || die "no wayland socket for $sig"
	export WAYLAND_DISPLAY="$wl" HYPRLAND_INSTANCE_SIGNATURE="$sig"
	output="$(h monitors -j | jq -r '.[0].name')"

	a11y_up
	# hyprland.lua hides a window whose process carries an agent's marks; these are for looking at
	unset CLAUDECODE AGENT_WORK
	# the shell, then a terminal with arena in it
	setsid astal-shell >"$run/shell.log" 2>&1 &
	pids+=($!)
	setsid kitty --class arena-look -o allow_remote_control=socket-only --listen-on "unix:$run/kitty.sock" \
		-o font_size=11 sh -c "arena -L look" >"$run/kitty.log" 2>&1 &
	pids+=($!)

	# up returns when the desktop can be looked at: the shell's layers and the terminal are there
	for _ in $(seq 240); do
		h layers -j | jq -e 'any(.[].levels[][]; .namespace == "astal-shell-bar")' >/dev/null 2>&1 &&
			h clients -j | jq -e 'any(.[]; .class == "arena-look" and .mapped)' >/dev/null 2>&1 && break
		sleep 0.25
	done
	{
		printf 'session_pid=%q\nsig=%q\nwl=%q\noutput=%q\nXDG_RUNTIME_DIR=%q\n' "$$" "$sig" "$wl" "$output" "$run"
		printf 'DBUS_SESSION_BUS_ADDRESS=%q\nHOME=%q\nTMUX_TMPDIR=%q\n' "$DBUS_SESSION_BUS_ADDRESS" "$HOME" "$TMUX_TMPDIR"
		printf 'export XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS HOME TMUX_TMPDIR\n'
		printf 'export BABYLON_URL=%q\n' "$BABYLON_URL"
		printf 'export WAYLAND_DISPLAY=%q HYPRLAND_INSTANCE_SIGNATURE=%q\n' "$wl" "$sig"
	} >"$run/look.env"
	echo "$run" >"$DESKTOP_LOOK_PTR"
	# stay up until killed: the trap reaps what was started
	while kill -0 "${pids[0]}" 2>/dev/null; do sleep 1; done
}

# The accessibility bus starts on demand but its registry does not under a private runtime dir
# (the activation asks the live systemd), and apps only register once the bus says it is enabled.
a11y_up() {
	local at addr
	at="$(nix build --no-link --print-out-paths nixpkgs#at-spi2-core | head -1)"
	addr="$(gdbus call --session -d org.a11y.Bus -o /org/a11y/bus -m org.a11y.Bus.GetAddress | sed "s/^('//; s/',)\$//")"
	AT_SPI_BUS_ADDRESS="$addr" setsid "$at/libexec/at-spi2-registryd" --use-gnome-session >"$run/atspi-registry.log" 2>&1 &
	pids+=($!)
	gdbus call --session -d org.a11y.Bus -o /org/a11y/bus -m org.freedesktop.DBus.Properties.Set org.a11y.Status IsEnabled '<true>' >/dev/null
}

# By the pid the release forked, read once from our own node's name: never `stop` or `rpc`, which
# name a node and may name another.
stop_node() {
	local pid
	pid="$(cat "$run/babylon.pid" 2>/dev/null)" || return 0
	kill -TERM "$pid" 2>/dev/null || return 0
	for _ in $(seq 60); do
		kill -0 "$pid" 2>/dev/null || return 0
		sleep 0.5
	done
	kill -KILL "$pid" 2>/dev/null || true
}

# A babylon of its own: the live release, a scratch node name and cookie and port, a COPY of the
# database, nothing offered to push, and a `claude` that starts nothing.
babylon_up() {
	[ -x "$live_rel" ] && [ -f "$live_db" ] || {
		echo "desktop-look: no babylon release or database to copy; running without one" >&2
		return 0
	}
	local node="look$$" port=$((20000 + RANDOM % 20000))
	mkdir -p "$XDG_STATE_HOME/babylon" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_CACHE_HOME" "$run/projects"
	sqlite3 "$live_db" ".backup '$XDG_STATE_HOME/babylon/babylon.db'"
	env -i HOME="$HOME" PATH="$PATH" XDG_RUNTIME_DIR="$run" XDG_STATE_HOME="$XDG_STATE_HOME" XDG_CONFIG_HOME="$XDG_CONFIG_HOME" \
		XDG_DATA_HOME="$XDG_DATA_HOME" XDG_CACHE_HOME="$XDG_CACHE_HOME" TMUX_TMPDIR="$TMUX_TMPDIR" \
		RELEASE_NODE="$node" RELEASE_DISTRIBUTION=sname RELEASE_COOKIE="$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9')" \
		BABYLON_PORT="$port" BABYLON_URL="http://127.0.0.1:$port/" BABYLON_SERVE=1 BABYLON_PROJECTS="$run/projects" \
		setsid "$live_rel" start >"$run/babylon.log" 2>&1 &
	pids+=($!)
	# the release forks the beam: its pid, found by our own node name, is what is stopped
	for _ in $(seq 120); do
		# no match yet is pgrep's exit 1, which pipefail would turn into the session's silent end
		{ pgrep -f -- "beam.smp.*-sname $node( |\$)" || true; } | head -1 >"$run/babylon.pid"
		[ -s "$run/babylon.pid" ] && break
		sleep 0.25
	done
	export BABYLON_URL="http://127.0.0.1:$port/" BABYLON_PORT="$port"
	trap 'stop_node; for p in "${pids[@]}"; do kill -9 -- -"$p" 2>/dev/null || kill -9 "$p" 2>/dev/null || true; done; tmux -L look kill-server 2>/dev/null || true' EXIT
	for _ in $(seq 120); do
		[ -f "$run/babylon/board.json" ] && return 0
		sleep 0.5
	done
	echo "desktop-look: babylon never wrote its board; see $run/babylon.log" >&2
}

# ---------------------------------------------------------------------------------------------
up() {
	if [ -f "$ptr" ] && [ -f "$(cat "$ptr")/look.env" ]; then
		(
			load
			echo "already up: $run"
		)
		return 0
	fi
	rm -f "$ptr"
	local log pid
	log="$(mktemp /tmp/desktop-look-up.XXXXXX)"
	env -u CLAUDECODE -u AGENT_WORK DESKTOP_LOOK_HOST="${XDG_RUNTIME_DIR:?}/${WAYLAND_DISPLAY:?}" DESKTOP_LOOK_HOME="$HOME" DESKTOP_LOOK_PTR="$ptr" setsid "$here/scripts/headless-desktop.sh" bash "$here/scripts/desktop-look.sh" __session >"$log" 2>&1 &
	pid=$!
	for _ in $(seq 360); do
		if [ -f "$ptr" ]; then
			echo "up: $(cat "$ptr") (shot, keys, click, wait-for, frames, tree; down when done)"
			rm -f "$log"
			return 0
		fi
		kill -0 "$pid" 2>/dev/null || break
		sleep 0.5
	done
	cat "$log" >&2
	die "the private desktop did not come up"
}

down() {
	load
	kill -TERM "$session_pid" 2>/dev/null || true
	for _ in $(seq 60); do
		kill -0 "$session_pid" 2>/dev/null || break
		sleep 0.5
	done
	rm -f "$ptr"
	echo "down"
}

geometry() { # REGEX -> "X,Y WxH" of the first matching mapped window, else layer
	local re="$1" g
	g="$(h clients -j | jq -r --arg re "$re" '[.[] | select(.mapped and ((.class | test($re; "i")) or (.title | test($re; "i"))))][0] | select(.) | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"')"
	[ -n "$g" ] || g="$(h layers -j | jq -r --arg re "$re" '[.[].levels[][] | select(.namespace | test($re; "i"))][0] | select(.) | "\(.x),\(.y) \(.w)x\(.h)"')"
	[ -n "$g" ] || return 1
	echo "$g"
}

shot() {
	local out="${1:?usage: shot OUT.png [--window REGEX]}" g=()
	shift
	if [ "${1:-}" = --window ]; then
		g=(-g "$(geometry "${2:?--window REGEX}")") || die "no window or layer matches $2"
	fi
	grim "${g[@]}" "$out"
	jq -n --argjson c "$(h clients -j)" --argjson l "$(h layers -j)" \
		'{windows: [$c[] | select(.mapped) | {class, title, at, size}], layers: [$l[].levels[][] | {namespace, x, y, w, h}]}' >"${out%.*}.json"
	echo "$out"
}

# wtype builds a keymap of its own and Hyprland reads its keys as other keys, so no bind fires;
# desktop-keys sends the evdev codes of the standard layout. Built once into the cache.
keys_bin() {
	local src="$here/scripts/desktop-keys" bin="${XDG_CACHE_HOME:-$real_home/.cache}/ficciones/desktop-keys/desktop-keys"
	if [ ! -x "$bin" ] || [ "$src/desktop-keys.c" -nt "$bin" ]; then
		local out pc="" p
		mkdir -p "$(dirname "$bin")"
		for p in wayland.dev libxkbcommon.dev; do
			out="$(nix build --no-link --print-out-paths "nixpkgs#$p" | head -1)"
			pc="$pc$out/lib/pkgconfig:$out/share/pkgconfig:"
		done
		(
			cd "$src"
			export PKG_CONFIG_PATH="$pc"
			# shellcheck disable=SC2016  # expanded by the inner bash
			nix shell nixpkgs#gcc nixpkgs#pkg-config nixpkgs#wayland-scanner -c bash -c '
				o="$(mktemp -d)"
				wayland-scanner client-header virtual-keyboard-unstable-v1.xml "$o/virtual-keyboard-unstable-v1-client-protocol.h"
				wayland-scanner private-code virtual-keyboard-unstable-v1.xml "$o/vk.c"
				gcc -Wall -I"$o" desktop-keys.c "$o/vk.c" -o "$1" $(pkg-config --cflags --libs wayland-client xkbcommon)
				rm -rf "$o"' _ "$bin"
		) >&2 || die "could not build desktop-keys"
	fi
	echo "$bin"
}

keys() {
	local args=() then="" to=()
	while [ $# -gt 0 ]; do
		case "$1" in
		--then-wait) then="${2:?--then-wait STR}"; shift 2 ;;
		--timeout) to=(--timeout "${2:?--timeout S}"); shift 2 ;;
		*) args+=("$1"); shift ;;
		esac
	done
	"$(keys_bin)" "${args[@]}" || return
	[ -z "$then" ] || wait_for "text:$then" "${to[@]}"
}

click() {
	local x="${1:?click X Y}" y="${2:?click X Y}" btn="${3:-left}"
	h dispatch "hl.dsp.cursor.move({ x = $x, y = $y })" >/dev/null
	nix shell nixpkgs#wlrctl -c wlrctl pointer click "$btn"
}

# Every window the accessibility bus knows, each with its tree. A terminal's text is not in it;
# `wait-for text:` reads kitty's own screen too.
tree_json() {
	local ids id out="[]"
	ids="$(agent-desktop list-windows | jq -r '.data[]? | .id')"
	for id in $ids; do
		out="$(jq -c --argjson t "$(agent-desktop snapshot --window-id "$id" --include-bounds 2>/dev/null || echo '{}')" --arg id "$id" '. + [{window: $id, tree: $t}]' <<<"$out")"
	done
	echo "$out"
}

wait_for() {
	local spec="${1:?wait-for KIND:VALUE}" to=10 kind val
	shift
	[ "${1:-}" = --timeout ] && to="${2:?--timeout S}"
	kind="${spec%%:*}"
	val="${spec#*:}"
	local end=$((SECONDS + to))
	while :; do
		case "$kind" in
		window) h clients -j | jq -e --arg re "$val" 'any(.[]; .mapped and ((.class | test($re; "i")) or (.title | test($re; "i"))))' >/dev/null && return 0 ;;
		layer) h layers -j | jq -e --arg re "$val" 'any(.[].levels[][]; .namespace | test($re; "i"))' >/dev/null && return 0 ;;
		text)
			kitty @ --to "unix:$run/kitty.sock" get-text 2>/dev/null | grep -qF -- "$val" && return 0
			tree_json | grep -qF -- "$val" && return 0
			;;
		role) tree_json | jq -e --arg r "$val" '[.. | objects | select(.role? == $r)] | length > 0' >/dev/null 2>&1 && return 0 ;;
		*) die "wait-for kind is window, layer, text or role" ;;
		esac
		[ "$SECONDS" -lt "$end" ] || die "timed out after ${to}s waiting for $spec"
		sleep 0.1
	done
}

ms() { case "$1" in *ms) echo "${1%ms}" ;; *s) awk "BEGIN{print ${1%s}*1000}" ;; *) echo "$1" ;; esac }

frames() {
	local out="${1:?usage: frames OUT.png [--every 100ms] [--for 2s] [--window REGEX]}" every=100 dur=2000 g=()
	shift
	while [ $# -gt 0 ]; do
		case "$1" in
		--every) every="$(ms "$2")" ;;
		--for) dur="$(ms "$2")" ;;
		--window) g=(-g "$(geometry "$2")") || die "no window or layer matches $2" ;;
		esac
		shift 2
	done
	local dir n i start t
	dir="$(mktemp -d "$run/frames.XXXXXX")"
	n=$((dur / every))
	start=$(date +%s%N)
	for ((i = 0; i < n; i++)); do
		grim -t ppm "${g[@]}" "$dir/$(printf %03d "$i").ppm"
		t=$(((i + 1) * every -($(date +%s%N) - start) / 1000000))
		[ "$t" -le 0 ] || sleep "$(awk "BEGIN{print $t/1000}")"
	done
	local took=$((($(date +%s%N) - start) / 1000000))
	magick montage "$dir"/*.ppm -tile 5x -geometry 384x216+2+2 -background '#333' "$out"
	magick -delay "$((every / 10))" -loop 0 "$dir"/*.ppm -resize 640x "${out%.*}.gif"
	echo "$n frames captured over $took ms: $out ${out%.*}.gif"
	echo "distinct: $(md5sum "$dir"/*.ppm | cut -d' ' -f1 | sort -u | wc -l)"
	rm -rf "$dir"
}

cmd="${1:-}"
[ $# -eq 0 ] || shift
case "$cmd" in
__session) session ;;
up) up ;;
down) down ;;
status) load && echo "up: $run (output $output, hyprland $sig)" ;;
shot | keys | click | wait-for | frames | tree)
	load
	case "$cmd" in
	shot) shot "$@" ;;
	keys) keys "$@" ;;
	click) click "$@" ;;
	wait-for) wait_for "$@" ;;
	frames) frames "$@" ;;
	tree) tree_json ;;
	esac
	;;
*) sed -n '2,15p' "$0" | sed 's/^# \?//' ;;
esac

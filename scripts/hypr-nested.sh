# shellcheck shell=bash disable=SC2154,SC2034  # $scratch is the caller's; $nested_wl is for it
# Sourced, from the repo root: start a nested Hyprland on the repo's hyprland.lua with autostart
# off, and SIGKILL it whenever the sourcing script exits — a failed step must not leave it
# running. It is never on the live screen: the live hyprland.lua opens its window on the hidden
# special:agents workspace, and that window is closed once a headless output has taken its place.
#   nested_start [host]   sets $nested (its instance signature) and $nested_wl (its WAYLAND_DISPLAY)
#   n ARGS…               hyprctl into it
# Needs $scratch: the theme.lua / host.lua the config reads are written there.

nested_start() {
	local host="${1:-ivysaur}" before launch
	rm -rf "$scratch"
	mkdir -p "$scratch"
	cp "modules/desktop/hypr/hosts/$host.lua" "$scratch/host.lua"
	nix eval --raw --impure --expr \
		'(import ./modules/desktop/theme/render.nix { lib = (builtins.getFlake (toString ./.)).inputs.nixpkgs.lib; }).hyprlandThemeLua' \
		>"$scratch/theme.lua"
	cp -r modules/desktop/hypr/scripts "$scratch/scripts"
	# Hyprland's exec-once launcher imports its display into the systemd/dbus user env whatever
	# HYPRLAND_NO_SD_VARS says, which points the live shell at a socket gone once this exits.
	# It calls these by name, so stubs first on its PATH swallow exactly those writes.
	mkdir -p "$scratch/bin"
	printf '#!/bin/sh\ncase "$*" in *-environment*) exit 0 ;; esac\nexec %s "$@"\n' "$(command -v systemctl)" >"$scratch/bin/systemctl"
	printf '#!/bin/sh\nexit 0\n' >"$scratch/bin/dbus-update-activation-environment"
	chmod +x "$scratch/bin/systemctl" "$scratch/bin/dbus-update-activation-environment"

	before="$(ls "$XDG_RUNTIME_DIR/hypr")"
	# start-hyprland (0.56+) is the launcher Hyprland asks for; bare `Hyprland` puts a warning on
	# its error overlay.
	launch=(Hyprland)
	command -v start-hyprland >/dev/null && launch=(start-hyprland --)
	# NO_SD_*: Hyprland 0.57 imports its display into the systemd user env at start and stops
	# graphical-session.target at exit, even nested — which takes the live session's shell,
	# portals and a11y bus down with it. setsid: the launcher and the compositor share one
	# process group, so the trap kills both.
	PATH="$scratch/bin:$PATH" FICCIONES_HYPRDIR="$scratch" FICCIONES_HYPR_NO_AUTOSTART=1 HYPRLAND_NO_SD_VARS=1 HYPRLAND_NO_SD_TARGET=1 \
		setsid "${launch[@]}" --config "$PWD/modules/desktop/hypr/hyprland.lua" >"$scratch/hyprland.log" 2>&1 &
	nested_pid=$!
	trap 'kill -9 -- -"$nested_pid" 2>/dev/null' EXIT

	nested=""
	for _ in $(seq 1 40); do
		sleep 0.5
		nested="$(comm -13 <(echo "$before") <(ls "$XDG_RUNTIME_DIR/hypr") | head -1 || true)"
		[ -n "$nested" ] && [ -S "$XDG_RUNTIME_DIR/hypr/$nested/.socket.sock" ] && break
	done
	if [ -z "$nested" ]; then
		echo "nested Hyprland never came up; log: $scratch/hyprland.log" >&2
		return 1
	fi
	# The socket exists before the instance answers on it.
	nested_wait || return 1
	# The hidden window gets no frames from the live compositor, so nothing on it is ever drawn.
	nested_step "output create headless" n output create headless || return 1
	nested_step "output remove WAYLAND-1" n output remove WAYLAND-1 || return 1
	nested_wl="$(n instances -j | jq -r --arg i "$nested" '.[] | select(.instance == $i) | .wl_socket')"
}

n() { HYPRLAND_INSTANCE_SIGNATURE="$nested" timeout 15 hyprctl "$@"; }

# Polls a cheap query until the instance answers: ${nested_tries:-40} tries, ${nested_pause:-0.5}s apart.
nested_wait() {
	local i
	for ((i = 0; i < ${nested_tries:-40}; i++)); do
		n version >/dev/null 2>&1 && return 0
		sleep "${nested_pause:-0.5}"
	done
	echo "nested Hyprland never answered hyprctl; log: $scratch/hyprland.log" >&2
	return 1
}

# nested_step NAME CMD…: runs CMD; on failure says NAME and the command's own output on stderr.
nested_step() {
	local name="$1" out
	shift
	out="$("$@" 2>&1)" && return 0
	echo "nested step failed: $name (exit $?): $out" >&2
	return 1
}

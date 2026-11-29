#!/usr/bin/env bash
# shader-host on a headless Sway, off the real screen, with no Xwayland: every shader compiles,
# draws, and keeps to its frame cap; a grab of the output is not black. mise run check:shader-host.
set -euo pipefail
if ! command -v nix >/dev/null || ! [ -e /run/opengl-driver ] || ! ls /dev/dri/renderD* >/dev/null 2>&1; then
	echo "SKIPPED shader-host — needs nix, /run/opengl-driver and a GPU render node"
	[ -n "${CHECK_ALLOW_SKIP:-}" ]
	exit
fi
here=$(cd "$(dirname "$0")" && pwd)
host=$(nix build --no-link --print-out-paths "$here/../../..#shader-host")
sway=$(nix build --no-link --print-out-paths nixpkgs#sway)/bin/sway
grim=$(nix build --no-link --print-out-paths nixpkgs#grim)/bin/grim
run=$(mktemp -d -p "${TMPDIR:-/tmp}" shader-host-XXXXXX)
chmod 700 "$run"
trap 'kill $(jobs -p) 2>/dev/null || true; rm -rf "$run"' EXIT
printf 'output HEADLESS-1 resolution 640x400\nxwayland disable\n' >"$run/config"
env -u WAYLAND_DISPLAY -u DISPLAY XDG_RUNTIME_DIR="$run" WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 \
	"$sway" -c "$run/config" >"$run/sway.log" 2>&1 &
for _ in $(seq 50); do
	[ -S "$run/wayland-1" ] && break
	sleep 0.1
done
[ -S "$run/wayland-1" ] || {
	cat "$run/sway.log" >&2
	exit 1
}
export XDG_RUNTIME_DIR="$run" WAYLAND_DISPLAY=wayland-1
fail=0
for f in "$host"/share/shader-host/*.frag; do
	name=$(basename "$f" .frag)
	SHADER_HOST_STATS=1 "$host/bin/shader-host" HEADLESS-1 "$f" 10 1 2>"$run/$name.log" &
	pid=$!
	sleep 3
	"$grim" -t ppm "$run/$name.ppm" 2>/dev/null || true
	kill "$pid" 2>/dev/null || echo "$name: shader-host was gone before the end" >&2
	wait "$pid" 2>/dev/null || true
	frames=$(grep -c '^shader-host: frame' "$run/$name.log" || true)
	# the grab's pixels after its three-line header: any byte not zero is something drawn
	lit=$( (tail -c +16 "$run/$name.ppm" 2>/dev/null || true) | tr -d "\0" | wc -c)
	echo "$name: $frames frames in 3 s, $lit lit bytes"
	if grep -v '^shader-host: frame' "$run/$name.log" | grep -q .; then
		cat "$run/$name.log" >&2
		fail=1
	fi
	{ [ "$frames" -ge 15 ] && [ "$frames" -le 35 ]; } || {
		echo "$name: not drawing at its 10 Hz cap" >&2
		fail=1
	}
	[ "$lit" -gt 0 ] || {
		echo "$name: the output is black" >&2
		fail=1
	}
done
exit $fail

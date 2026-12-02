#!/usr/bin/env bash
# try-vm up --headless|try|down|ssh [cmd...]|status|state — this checkout's desktop in a throwaway NixOS guest
# (modules/try-vm). State (disk, pid, console log, key, port) is per checkout under
# $XDG_RUNTIME_DIR/try-vm, and `down` removes all of it. `try` is the human's: a window, in the
# foreground, state removed when it ends; log beside the state, kept after a failure. While it is up, the
# guest's babylon answers at try-babylon.localhost (a socket under $XDG_RUNTIME_DIR/web).
# TRY_VM_BUILD (an executable printing the guest's store path) and TRY_VM_QUICK (seconds) are for the test.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
# a hash of the checkout's path, not its name: virtiofsd's sockets live here and must fit sun_path
state="${XDG_RUNTIME_DIR:-/tmp}/try-vm/$(printf %s "$root" | sha1sum | cut -c1-8)"

running() { [ -f "$state/pid" ] && kill -0 "$(cat "$state/pid" 2>/dev/null)" 2>/dev/null; }

# The guest's babylon listens on the guest's loopback, which QEMU's hostfwd cannot reach: the web proxy's
# socket for try-babylon.localhost tunnels through ssh to it.
sock="${XDG_RUNTIME_DIR:-/tmp}/web/try-babylon.sock"

expose() {
	mkdir -p "$(dirname "$sock")"
	printf '#!/bin/sh\nexec ssh -i %s -p %s -o BatchMode=yes -o LogLevel=ERROR -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -W 127.0.0.1:4050 andrew@127.0.0.1\n' \
		"$state/key" "$(cat "$state/port")" >"$state/tunnel"
	chmod +x "$state/tunnel"
	setsid socat "UNIX-LISTEN:$sock,fork,unlink-early,mode=600" "EXEC:$state/tunnel" >/dev/null 2>&1 &
	echo $! >"$state/socat.pid"
}

unexpose() {
	[ -f "$state/socat.pid" ] || return 0
	kill "$(cat "$state/socat.pid")" 2>/dev/null || true
	rm -f "$sock" "$state/socat.pid"
}

guest() {
	ssh -i "$state/key" -p "$(cat "$state/port")" \
		-o BatchMode=yes -o ConnectTimeout=3 -o LogLevel=ERROR \
		-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
		andrew@127.0.0.1 "$@"
}

# a loopback port nothing listens on; kept in the state, so the gate's guest and the human's differ
free_port() {
	local p
	for _ in $(seq 50); do
		p=$((20000 + RANDOM % 20000))
		[ -z "$(ss -Htln "sport = :$p")" ] && echo "$p" && return
	done
	echo "try-vm: no free port found" >&2
	return 1
}

gpu=()
build() {
	if [ -n "${TRY_VM_BUILD:-}" ]; then
		"$TRY_VM_BUILD"
	else
		nix build --no-link --print-out-paths "$root#nixosConfigurations.try.config.system.build.vm"
	fi
}

# The agent stack for the guest: a COPY of the live board (never a cp of a live SQLite file) and the
# installed builds of babylon, arena and babylon's CLI. The copy holds real ticket text, so it lives
# in the state directory, which `down` removes, and never in the store.
stack_share() {
	local db="$HOME/.local/state/babylon/babylon.db" rel="$HOME/.local/share/babylon/rel"
	local arena="$HOME/.local/share/arena/bin/arena" cli="$HOME/projects/babylon/bin/babylon"
	[ -f "$db" ] && [ -x "$rel/bin/babylon" ] && [ -x "$arena" ] && [ -x "$cli" ] && [ -e /usr/lib/libcrypto.so.4 ] || {
		echo "try-vm: no babylon database, release, arena, CLI or OpenSSL 4 to copy; the guest starts without them" >&2
		return 0
	}
	mkdir -p "$state/share/stack"
	sqlite3 "$db" ".backup '$state/share/stack/babylon.db'"
	cp -a "$rel" "$state/share/stack/rel"
	cp -a "$arena" "$state/share/stack/arena"
	cp -a "$cli" "$state/share/stack/babylon"
	mkdir -p "$state/share/stack/lib"
	cp -aL /usr/lib/libcrypto.so.4 "$state/share/stack/lib/"
}

# fresh state: disk beside it, a key the guest trusts, a free ssh port
prepare() {
	rm -rf "$state"
	mkdir -p "$state/share"
	ssh-keygen -q -t ed25519 -N '' -C try-vm -f "$state/key"
	cp "$state/key.pub" "$state/share/authorized_keys"
	free_port >"$state/port"
	stack_share
}

# launch VM DISPLAY_OPTS... — qemu in its own process group, pid in the state
launch() {
	local vm=$1 e_cores pin=()
	shift
	e_cores="$(cat /sys/devices/cpu_atom/cpus 2>/dev/null || true)"
	[ -z "$e_cores" ] || pin=(taskset -c "$e_cores")
	pin+=("${gpu[@]}")
	NIX_DISK_IMAGE="$state/disk.qcow2" TMPDIR="$state" SHARED_DIR="$state/share" \
		QEMU_NET_OPTS="hostfwd=tcp:127.0.0.1:$(cat "$state/port")-:22" \
		QEMU_OPTS="$*" \
		setsid "${pin[@]}" "$vm"/bin/run-try-vm >>"$log" 2>&1 &
	echo $! >"$state/pid"
	date +%s >"$state/started"
}

notice() {
	echo "try-vm: $1"
	[ -t 1 ] || notify-send -a try-vm "try-vm" "$1" || true
}

# true when pid dies within TRY_VM_QUICK seconds
dies_quick() {
	local i
	for ((i = 0; i < ${TRY_VM_QUICK:-5} * 5; i++)); do
		kill -0 "$1" 2>/dev/null || return 0
		sleep 0.2
	done
	return 1
}

case "${1:-}" in
try)
	log="$state.log"
	if running; then
		notice "already up for $root (pid $(cat "$state/pid"))"
		exit 0
	fi
	mkdir -p "$state"
	: >"$log"
	[ -t 1 ] || exec >>"$log" 2>&1
	echo $$ >"$state/pid"
	# the group of qemu, never of this script: the pid file holds this script's own pid until qemu starts
	# shellcheck disable=SC2329 # run by the trap
	cleanup() {
		trap - EXIT INT TERM HUP
		local pid
		unexpose
		pid="$(cat "$state/pid" 2>/dev/null || true)"
		if [ -n "$pid" ] && [ "$pid" != "$$" ]; then
			kill -- "-$pid" 2>/dev/null || true
			dies_quick "$pid" || kill -9 -- "-$pid" 2>/dev/null || true
		fi
		rm -rf "$state"
		[ -n "${keep:-}" ] || rm -f "$log"
	}
	trap cleanup EXIT
	trap 'exit 143' INT TERM HUP
	notice "building the desktop from $root"
	vm="$(build)" || {
		keep=1
		notice "the desktop did not build; log: $log"
		exit 1
	}
	prepare
	echo $$ >"$state/pid"
	branch="$(git -C "$root" branch --show-current 2>/dev/null || true)"
	# no spaces or commas: the run script splits QEMU_OPTS on words and -name on commas
	title="$(printf %s "try:$(basename "$root")(${branch:-detached})_Ctrl+Alt+G_hands_the_keyboard_back" | tr -c 'A-Za-z0-9:()+_./-' _)"
	dev=(-vga none)
	attempts=(soft)
	[ "${TRY_VM_GL:-1}" = 0 ] || attempts=(gl soft)
	for mode in "${attempts[@]}"; do
		if [ "$mode" = gl ]; then
			# the store qemu finds the host's mesa through nix-gpu
			gpu=()
			! command -v nix-gpu >/dev/null || gpu=(nix-gpu)
			launch "$vm" "${dev[@]}" -device virtio-vga-gl -display "gtk,gl=on,grab-on-hover=on" -name "$title" -serial "file:$state/console.log"
		else
			gpu=()
			launch "$vm" "${dev[@]}" -device virtio-vga -display "gtk,grab-on-hover=on" -name "$title" -serial "file:$state/console.log"
		fi
		pid="$(cat "$state/pid")"
		if dies_quick "$pid"; then
			echo "try-vm: the $mode window exited at once"
			continue
		fi
		expose
		wait "$pid" || true
		exit 0
	done
	keep=1
	notice "the desktop's window did not stay open; log: $log"
	exit 1
	;;
up)
	[ "${2:-}" = --headless ] || {
		echo "usage: try-vm up --headless" >&2
		exit 2
	}
	if running; then
		echo "try-vm: already up (pid $(cat "$state/pid"), port $(cat "$state/port"))"
		exit 0
	fi
	if [ -n "$(git -C "$root" status --porcelain)" ]; then
		echo "try-vm: the tree is dirty; building it as it stands (untracked files are not in a flake build)" >&2
	fi
	vm="$(build)"
	prepare
	log="$state/qemu.out"
	launch "$vm" -vga none -device virtio-vga -display none -serial "file:$state/console.log"
	for _ in $(seq 120); do
		if guest true 2>/dev/null; then
			echo "try-vm: up on port $(cat "$state/port") — scripts/try-vm.sh ssh"
			exit 0
		fi
		running || {
			echo "try-vm: qemu exited; see $state/qemu.out and $state/console.log" >&2
			exit 1
		}
		sleep 2
	done
	echo "try-vm: no ssh after 240s; see $state/console.log" >&2
	exit 1
	;;
down)
	unexpose
	if running; then
		pid="$(cat "$state/pid")"
		kill -- "-$pid" 2>/dev/null || kill "$pid" 2>/dev/null || true
		for _ in $(seq 20); do
			running || break
			sleep 0.5
		done
		running && kill -9 -- "-$pid" 2>/dev/null
	fi
	rm -rf "$state"
	echo "try-vm: down"
	;;
ssh)
	shift
	running || {
		echo "try-vm: not up" >&2
		exit 1
	}
	guest "$@"
	;;
state)
	echo "$state"
	;;
status)
	if running; then echo "try-vm: up (pid $(cat "$state/pid"), port $(cat "$state/port"))"; else echo "try-vm: down"; fi
	;;
*)
	echo "usage: try-vm up --headless|try|down|ssh [cmd...]|status|state" >&2
	exit 2
	;;
esac

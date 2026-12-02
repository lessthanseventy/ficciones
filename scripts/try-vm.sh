#!/usr/bin/env bash
# try-vm up --headless|down|ssh [cmd...]|status|state — this checkout's desktop in a throwaway NixOS guest
# (modules/try-vm). State (disk, pid, console log, key, port) is per checkout under
# $XDG_RUNTIME_DIR/try-vm, and `down` removes all of it.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
# a hash of the checkout's path, not its name: virtiofsd's sockets live here and must fit sun_path
state="${XDG_RUNTIME_DIR:-/tmp}/try-vm/$(printf %s "$root" | sha1sum | cut -c1-8)"

running() { [ -f "$state/pid" ] && kill -0 "$(cat "$state/pid")" 2>/dev/null; }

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

case "${1:-}" in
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
	vm="$(nix build --no-link --print-out-paths "$root#nixosConfigurations.try.config.system.build.vm")"
	rm -rf "$state"
	mkdir -p "$state/share"
	ssh-keygen -q -t ed25519 -N '' -C try-vm -f "$state/key"
	cp "$state/key.pub" "$state/share/authorized_keys"
	free_port >"$state/port"
	e_cores="$(cat /sys/devices/cpu_atom/cpus 2>/dev/null || true)"
	pin=()
	[ -z "$e_cores" ] || pin=(taskset -c "$e_cores")
	NIX_DISK_IMAGE="$state/disk.qcow2" TMPDIR="$state" SHARED_DIR="$state/share" \
		QEMU_NET_OPTS="hostfwd=tcp:127.0.0.1:$(cat "$state/port")-:22" \
		QEMU_OPTS="-display none -serial file:$state/console.log" \
		setsid "${pin[@]}" "$vm"/bin/run-try-vm >"$state/qemu.out" 2>&1 &
	echo $! >"$state/pid"
	date +%s >"$state/started"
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
	echo "usage: try-vm up --headless|down|ssh [cmd...]|status|state" >&2
	exit 2
	;;
esac

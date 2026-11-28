#!/usr/bin/env bash
# runner-vm up|down|ssh|status — the throwaway runner VM (modules/runner-vm). Headless: qemu runs
# with no display and the serial console goes to a log; state lives under $XDG_RUNTIME_DIR and
# `down` removes all of it.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
state="${XDG_RUNTIME_DIR:-/tmp}/runner-vm"
keys=/tmp/runner-vm-keys

running() { [ -f "$state/pid" ] && kill -0 "$(cat "$state/pid")" 2>/dev/null; }

case "${1:-}" in
up)
	if running; then
		echo "runner-vm: already up (pid $(cat "$state/pid"))"
		exit 0
	fi
	vm="$(nix build --no-link --print-out-paths "$root#nixosConfigurations.runner.config.system.build.vm")"
	mkdir -p "$state" "$keys"
	# $keys is a fixed /tmp path and the cookie goes there: refuse a dir another user made.
	[ -O "$keys" ] || {
		echo "runner-vm: $keys is not yours; remove it" >&2
		exit 1
	}
	cat ~/.ssh/id_ed25519.pub >"$keys/authorized_keys"
	cookie=~/.config/babylon/runner.cookie
	if [ ! -f "$cookie" ]; then
		mkdir -p "$(dirname "$cookie")"
		(umask 077 && head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n' >"$cookie")
	fi
	cp "$cookie" "$keys/runner.cookie"
	e_cores="$(cat /sys/devices/cpu_atom/cpus 2>/dev/null || true)"
	pin=()
	[ -z "$e_cores" ] || pin=(taskset -c "$e_cores")
	NIX_DISK_IMAGE="$state/disk.qcow2" TMPDIR="$state" QEMU_OPTS="-display none -serial file:$state/console.log" \
		setsid "${pin[@]}" "$vm"/bin/run-runner-vm >"$state/qemu.out" 2>&1 &
	echo $! >"$state/pid"
	for _ in $(seq 120); do
		if ssh -o ConnectTimeout=2 -o BatchMode=yes runner.local true 2>/dev/null; then
			echo "runner-vm: up — mise run runner-vm:ssh"
			exit 0
		fi
		running || {
			echo "runner-vm: qemu exited; see $state/qemu.out and $state/console.log" >&2
			exit 1
		}
		sleep 2
	done
	echo "runner-vm: no ssh after 240s; see $state/console.log" >&2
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
		running && kill -9 "$pid"
	fi
	rm -rf "$state" "$keys"
	echo "runner-vm: down"
	;;
ssh)
	shift
	exec ssh runner.local "$@"
	;;
status)
	if running; then echo "runner-vm: up (pid $(cat "$state/pid"))"; else echo "runner-vm: down"; fi
	;;
*)
	echo "usage: runner-vm up|down|ssh [cmd...]|status" >&2
	exit 2
	;;
esac

#!/usr/bin/env bash
# sandbox-vm DIR [--otp 27|28|29] [--elixir 1.18] [--mem 2G] [--cmd script.sh] [--timeout S] [--out DIR]
# Run DIR's script in a clean, throwaway guest (modules/sandbox-vm) and put what it did in a results
# directory. The guest gets DIR as a read-only disk, no shared directory and no network but the
# allowlisting proxy (scripts/sandbox-proxy.sh); the disks and the guest are gone when this ends.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
usage() {
	echo "usage: sandbox-vm DIR [--otp 27|28|29] [--elixir 1.18] [--mem 2G] [--cmd script.sh] [--timeout S] [--out DIR]" >&2
	exit 2
}

dir="" otp=28 elixir="" mem=4G cmd=run.sh timeout_s=600 out=""
while [ $# -gt 0 ]; do
	case "$1" in
	--otp)
		otp="${2:?}"
		shift 2
		;;
	--elixir)
		elixir="${2:?}"
		shift 2
		;;
	--mem)
		mem="${2:?}"
		shift 2
		;;
	--cmd)
		cmd="${2:?}"
		shift 2
		;;
	--timeout)
		timeout_s="${2:?}"
		shift 2
		;;
	--out)
		out="${2:?}"
		shift 2
		;;
	-*) usage ;;
	*)
		[ -z "$dir" ] || usage
		dir="$1"
		shift
		;;
	esac
done
[ -d "$dir" ] || usage
dir="$(cd "$dir" && pwd)"
[ -f "$dir/$cmd" ] || {
	echo "sandbox-vm: no $cmd in $dir" >&2
	exit 2
}
[[ "$otp" =~ ^[0-9]+$ ]] || usage
[[ "$mem" =~ ^[0-9]+[MG]$ ]] || {
	echo "sandbox-vm: --mem is like 2G or 512M" >&2
	exit 2
}
case "$mem" in *G) mem_mib=$((${mem%G} * 1024)) ;; *) mem_mib=${mem%M} ;; esac
[ -n "$out" ] || out="$PWD/.logs/sandbox/$(basename "$dir")-$(date +%Y%m%dT%H%M%S)"

# on disk: the guest's store image and disk are gigabytes, and the runtime tmpfs is small and shared
state="$(mktemp -d "${SANDBOX_STATE_DIR:-/var/tmp}/sandbox-vm.XXXXXX")"
qpid=""
# shellcheck disable=SC2329 # run by the trap
cleanup() {
	trap - EXIT INT TERM HUP
	[ -z "$qpid" ] || kill -- "-$qpid" 2>/dev/null || true
	rm -rf "$state"
}
trap cleanup EXIT
trap 'exit 143' INT TERM HUP

expr="let f = builtins.getFlake \"git+file://$root\"; in f.lib.sandboxGuest { otp = \"$otp\"; memMiB = $mem_mib; $([ -z "$elixir" ] || printf 'elixir = "%s";' "$elixir") }"
echo "sandbox-vm: building the guest (OTP $otp${elixir:+, Elixir $elixir})" >&2
vm="$(nix build --no-link --print-out-paths --impure --expr "$expr")"

printf '%s\n' "$cmd" >"$state/.sandbox-script"
tar -C "$dir" -cf "$state/in.tar" .
tar -C "$state" -rf "$state/in.tar" .sandbox-script
truncate -s %512 "$state/in.tar"
truncate -s 512M "$state/out.img"

mkdir -p "$out"
: >"$state/proxy.log"
echo "sandbox-vm: running $cmd of $dir in a ${mem} guest" >&2
start=$(date +%s)
NIX_DISK_IMAGE="$state/disk.qcow2" TMPDIR="$state" \
	SANDBOX_IN="$state/in.tar" SANDBOX_OUT="$state/out.img" SANDBOX_PROXY_LOG="$state/proxy.log" \
	QEMU_NET_OPTS="guestfwd=tcp:10.0.2.100:3128-cmd:$root/scripts/sandbox-proxy.sh" \
	QEMU_OPTS="-nographic -serial file:$state/console.log" \
	setsid "$vm"/bin/run-sandbox-vm >"$state/qemu.out" 2>&1 &
qpid=$!

timed_out=0
while kill -0 "$qpid" 2>/dev/null; do
	if [ $(($(date +%s) - start)) -ge "$timeout_s" ]; then
		timed_out=1
		kill -- "-$qpid" 2>/dev/null || true
		break
	fi
	sleep 1
done
wait "$qpid" 2>/dev/null || true
wall=$(($(date +%s) - start))
qpid=""

cp "$state/console.log" "$out/console.log" 2>/dev/null || true
cp "$state/qemu.out" "$out/qemu.out"
cp "$state/proxy.log" "$out/proxy.log"
if [ "$timed_out" = 1 ]; then
	echo "sandbox-vm: no result in ${timeout_s}s; the guest was killed; see $out/console.log" >&2
	exit 124
fi
tar -xf "$state/out.img" -C "$out" 2>/dev/null || {
	echo "sandbox-vm: the guest returned no results; see $out/console.log and $out/qemu.out" >&2
	exit 1
}
[ -d "$out/steps/script" ] || {
	echo "sandbox-vm: the job never ran; see $out/console.log and $out/job.log" >&2
	exit 1
}
cp "$out/steps/script/stdout" "$out/stdout"
cp "$out/steps/script/stderr" "$out/stderr"

read -r wall_s user_s sys_s rss_kb < <(tail -n1 "$out/steps/script/time")
{
	echo "exit:         $(cat "$out/steps/script/exit")"
	echo "wall (guest): ${wall_s}s, cpu ${user_s}s user + ${sys_s}s sys, peak rss ${rss_kb} kB"
	echo "peak memory:  $(($(cat "$out/peak-memory-bytes" 2>/dev/null || echo 0) / 1048576)) MiB (user session cgroup)"
	echo "guest RAM:    $(cat "$out/guest-memory"), swap lines: $(cat "$out/swap-lines")"
	echo "oom lines:    $(wc -l <"$out/oom.txt")"
	echo "total wall:   ${wall}s"
	echo "results:      $out"
} | tee "$out/summary.txt"
exit "$(cat "$out/steps/script/exit")"

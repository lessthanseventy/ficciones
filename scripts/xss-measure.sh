#!/usr/bin/env bash
# Measure every xscreensaver hack Live could rotate, and write modules/desktop/xss-safe.tsv:
# name, CPU % of one core at the capped frame rate, /dev/dri fds seen, crashed, safe.
# Each hack runs on a headless Xvfb (xss-host --preview), in a systemd scope whose cgroup counts the
# X server and every child; nothing touches the screen. Safe: under 5 % of a core, no /dev/dri fd,
# alive for the whole run. JOBS hacks run at once, each niced and on one thread.
#   scripts/xss-measure.sh [--check] [HACK…]   SECS=60 FPS=10 W=960 H=600 JOBS=4
# --check only compares the file's xscreensaver version with the flake's (exit 1 when stale).
set -u
cd "$(dirname "$0")/.." || exit 1
out=modules/desktop/xss-safe.tsv
secs=${SECS:-60} fps=${FPS:-10} w=${W:-960} h=${H:-600} jobs=${JOBS:-4} warm=5 limit=5

command -v nix >/dev/null || {
	echo "SKIPPED xss-measure — no nix on PATH"
	[ -n "${CHECK_ALLOW_SKIP:-}" ]
	exit
}
version=$(nix eval --raw .#homeConfigurations.personalbox.pkgs.xscreensaver.version) || exit 1

if [ "${1:-}" = --check ]; then
	have=$(sed -n 's/^# xscreensaver \([^ ]*\).*/\1/p' "$out" | head -1)
	[ "$have" = "$version" ] && exit 0
	echo "xss-safe.tsv was measured on xscreensaver ${have:-nothing}, the flake has $version: run mise run xss-safe:measure"
	exit 1
fi

command -v xss-host >/dev/null || {
	echo "xss-measure: no xss-host on PATH (home:switch installs it)" >&2
	exit 1
}

if [ $# -gt 0 ]; then hacks=("$@"); else mapfile -t hacks < <(xss-host --list); fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

dri_fds() { # pids in the cgroup holding a /dev/dri fd
	local p f n=0
	while read -r p; do
		for f in "/proc/$p"/fd/*; do
			case $(readlink "$f" 2>/dev/null) in /dev/dri/*) n=$((n + 1)) ;; esac
		done
	done <"$1/cgroup.procs"
	echo $n
}

# measure HACK DISPLAY: one row into $work/HACK.row
measure() {
	local hack=$1 d=$2 dir="$work/$2" unit="xss-measure-$$-$2" pid cg u0 u1 t0 t1 now dri crashed cpu safe
	mkdir "$dir"
	systemd-run --user --scope --quiet --unit="$unit" -- xss-host --preview "$d" "$dir" "$w" "$h" "$hack" "$fps" &
	pid=$!
	cg=
	for _ in $(seq 50); do
		cg=/sys/fs/cgroup$(sed -n "s/^0:://p" "/proc/$pid/cgroup" 2>/dev/null)
		[ -r "$cg/cpu.stat" ] && grep -q "$unit" <<<"$cg" && break
		sleep 0.1
	done
	if ! grep -q "$unit" <<<"$cg"; then
		echo "$hack: no scope" >&2
		kill "$pid" 2>/dev/null
		wait "$pid" 2>/dev/null
		return
	fi
	sleep "$warm"
	u0=$(sed -n 's/^usage_usec //p' "$cg/cpu.stat") t0=$(date +%s.%N) dri=0 crashed=no
	while :; do
		now=$(date +%s.%N)
		awk -v n="$now" -v t="$t0" -v s="$secs" 'BEGIN { exit !(n - t < s) }' || break
		kill -0 "$pid" 2>/dev/null || {
			crashed=yes
			break
		}
		dri=$((dri + $(dri_fds "$cg")))
		sleep 2
	done
	u1=$(sed -n 's/^usage_usec //p' "$cg/cpu.stat") t1=$(date +%s.%N)
	cpu=$(awk -v a="$u0" -v b="$u1" -v s="$t0" -v e="$t1" 'BEGIN { printf "%.1f", (b - a) / 1e6 / (e - s) * 100 }')
	systemctl --user stop "$unit.scope" 2>/dev/null
	wait "$pid" 2>/dev/null
	rm -rf "$dir"
	safe=$(awk -v c="$cpu" -v l="$limit" -v d="$dri" -v x="$crashed" 'BEGIN { print (c < l && d == 0 && x == "no") ? "yes" : "no" }')
	printf '%s\t%s\t%s\t%s\t%s\n' "$hack" "$cpu" "$dri" "$crashed" "$safe" | tee "$work/$hack.row"
}

i=0
for hack in "${hacks[@]}"; do
	while [ "$(jobs -rp | wc -l)" -ge "$jobs" ]; do wait -n; done
	i=$((i + 1))
	measure "$hack" $((100 + i)) &
done
wait

[ $# -gt 0 ] && exit 0
{
	echo "# xscreensaver $version — scripts/xss-measure.sh: ${secs}s each on Xvfb, ${w}x${h} capped at ${fps} fps; safe is under ${limit}% of a core, no /dev/dri fd, no crash"
	printf '# name\tcpu%%\tdri-fds\tcrashed\tsafe\n'
	cat "$work"/*.row | sort
} >"$out"
echo "wrote $out: $(awk -F'\t' '!/^#/ && $5 == "yes"' "$out" | wc -l) safe of $(grep -vc '^#' "$out")"

#!/usr/bin/env bash
# job-slot CMD [ARG…]: runs CMD once it holds one of the machine's job slots, so only a few heavy
# runs (builds, suites, gates, installs) overlap however many Claudes are open.
# job-slot --status: one line, slots= busy= waiting= temp= load=.
# Slots are flock'd files; a lock dies with its holder, so a killed run never strands one.
dir=${JOB_SLOT_DIR:-${XDG_RUNTIME_DIR:-/tmp}/job-slots}
max=${JOB_SLOTS:-3}
mkdir -p "$dir"

temp_file=${JOB_SLOT_TEMP:-$(grep -lx x86_pkg_temp /sys/class/thermal/thermal_zone*/type 2>/dev/null | head -1 | sed 's/type$/temp/')}
loadavg_file=${JOB_SLOT_LOADAVG:-/proc/loadavg}

temp() { [ -r "$temp_file" ] && echo $(($(cat "$temp_file") / 1000)) || echo 0; }
load() { cut -d' ' -f1 "$loadavg_file" | cut -d. -f1; }

slots() {
	local n=$max
	[ "$(temp)" -ge 95 ] && n=$((n - 1))
	[ "$(load)" -gt "$(nproc --all)" ] && n=$((n - 1))
	[ "$n" -ge 1 ] || n=1
	echo "$n"
}

busy() {
	local i b=0
	for ((i = 0; i < max; i++)); do
		flock -n "$dir/slot-$i" true 2>/dev/null || b=$((b + 1))
	done
	echo "$b"
}

waiting() {
	local f w=0
	for f in "$dir"/wait-*; do
		[ -e "$f" ] || continue
		if kill -0 "${f##*wait-}" 2>/dev/null; then w=$((w + 1)); else rm -f "$f"; fi
	done
	echo "$w"
}

if [ "$1" = --status ]; then
	echo "slots=$(slots) busy=$(busy) waiting=$(waiting) temp=$(temp) load=$(load)"
	exit 0
fi
[ $# -gt 0 ] || {
	echo "usage: job-slot CMD [ARG…] | job-slot --status" >&2
	exit 2
}

# A run inside a slot already (a gate's own suite) must not wait on the pool it is holding.
[ -n "$JOB_SLOT" ] && exec "$@"

trap 'rm -f "$dir/wait-$$"' EXIT
start=$SECONDS
said=
while :; do
	n=$(slots)
	for ((i = 0; i < n; i++)); do
		exec 9>"$dir/slot-$i"
		if flock -n 9; then
			rm -f "$dir/wait-$$"
			[ -n "$said" ] && echo "job-slot: got slot $i after $((SECONDS - start))s" >&2
			# 9>&- keeps the lock off the command, so a daemon it leaves running never holds a slot.
			JOB_SLOT=$i "$@" 9>&-
			exit $?
		fi
		exec 9>&-
	done
	if [ -z "$said" ]; then
		: >"$dir/wait-$$"
		echo "job-slot: all $n slots busy, waiting" >&2
		said=1
	fi
	sleep 1
done

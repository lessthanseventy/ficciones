#!/usr/bin/env bash
# job-slot CMD [ARG…]: runs CMD once it holds one of the machine's job slots, so only a few heavy
# runs (builds, suites, gates, installs) overlap however many Claudes are open.
# job-slot --status: one line, slots= busy= waiting= temp= load=.
# Slots are flock'd files; a lock dies with its holder, so a killed run never strands one.
# A run in a slot is pinned to heavy_cpus (below); nice and io class are the caller's.
# JOB_SLOT_WEIGHT=N makes a run hold N slots (capped at the open slot count) for its whole length.
dir=${JOB_SLOT_DIR:-${XDG_RUNTIME_DIR:-/tmp}/job-slots}
max=${JOB_SLOTS:-3}
mkdir -p "$dir"

temp_file=${JOB_SLOT_TEMP:-$(grep -lx x86_pkg_temp /sys/class/thermal/thermal_zone*/type 2>/dev/null | head -1 | sed 's/type$/temp/')}
loadavg_file=${JOB_SLOT_LOADAVG:-/proc/loadavg}

# The CPUs a run in a slot may use: the E-cores and the P-cores but the first JOB_SLOT_KEEP (two
# cores, four threads), which the desktop always has. Empty where the machine has no E-cores.
heavy_cpus() {
	local sys=${CPU_SYSFS:-/sys/devices} p e cpus=() c
	e=$(cat "$sys/cpu_atom/cpus" 2>/dev/null)
	[ -n "$e" ] || return 0
	p=$(cat "$sys/cpu_core/cpus" 2>/dev/null)
	for c in ${p//,/ }; do
		if [[ $c == *-* ]]; then mapfile -t -O "${#cpus[@]}" cpus < <(seq "${c%-*}" "${c#*-}"); else cpus+=("$c"); fi
	done
	cpus=("${cpus[@]:${JOB_SLOT_KEEP:-4}}")
	cpus+=("$e")
	(
		IFS=,
		echo "${cpus[*]}"
	)
}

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
want=${JOB_SLOT_WEIGHT:-1}
case $want in '' | *[!0-9]* | 0) want=1 ;; esac
start=$SECONDS
said=
while :; do
	n=$(slots)
	w=$want
	[ "$w" -le "$n" ] || w=$n
	# All w files or none: a run that waits holds nothing, so two heavy runs never each hold part.
	fds=()
	got=()
	for ((i = 0; i < n && ${#got[@]} < w; i++)); do
		exec {fd}>"$dir/slot-$i"
		if flock -n "$fd"; then
			fds+=("$fd")
			got+=("$i")
		else
			exec {fd}>&-
		fi
	done
	if [ "${#got[@]}" -eq "$w" ]; then
		rm -f "$dir/wait-$$"
		[ -n "$said" ] && echo "job-slot: got slot ${got[*]} after $((SECONDS - start))s" >&2
		# The command gets no copy of the lock fds, so a daemon it leaves running never holds a slot.
		(
			for fd in "${fds[@]}"; do exec {fd}>&-; done
			# A session's plain commands stay on the E-cores; a run in a slot gets the fast ones too.
			pin=$(heavy_cpus)
			[ -z "$pin" ] || set -- taskset -c "$pin" "$@"
			JOB_SLOT=${got[0]} exec "$@"
		)
		exit $?
	fi
	for fd in "${fds[@]}"; do exec {fd}>&-; done
	if [ -z "$said" ]; then
		: >"$dir/wait-$$"
		if [ "$w" -gt 1 ]; then
			echo "job-slot: fewer than $w of $n slots free, waiting" >&2
		else
			echo "job-slot: all $n slots busy, waiting" >&2
		fi
		said=1
	fi
	sleep 1
done

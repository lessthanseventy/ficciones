#!/usr/bin/env bash
# job-slot CMD [ARG…]: runs CMD once it holds one of the machine's job slots, so only a few heavy
# runs (builds, suites, gates, installs) overlap however many Claudes are open.
# job-slot --status: one line, slots= busy= waiting= temp= load=; a pool cut below its size says
# which lines cut it (slots=2 of 4: heat).
# The pool is one slot per ~4 CPUs a slotted run may use (JOB_SLOTS overrides), one fewer when
# hot (>=95°C), when MemAvailable is under JOB_SLOT_MEM_FLOOR_KB (8 GB; one slot under half of
# it), and when the load is above those CPUs.
# Slots are flock'd files; a lock dies with its holder, so a killed run never strands one.
# A run in a slot is pinned to its share of heavy_cpus (below): slot i owns the i-th of the pool's full-size equal
# slices, so two runs never ask for more CPUs than the machine has. A run holding several slots gets
# their slices together. nice and io class are the caller's.
# JOB_SLOT_WEIGHT=N makes a run hold N slots (capped at the open slot count) for its whole length.
dir=${JOB_SLOT_DIR:-${XDG_RUNTIME_DIR:-/tmp}/job-slots}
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

# The CPUs of the slots in $@: each slot's equal share of heavy_cpus, the last one taking the
# remainder. Empty where heavy_cpus is.
slot_cpus() {
	local all=() per i s out=() c
	for c in $(heavy_cpus | tr , ' '); do
		if [[ $c == *-* ]]; then mapfile -t -O "${#all[@]}" all < <(seq "${c%-*}" "${c#*-}"); else all+=("$c"); fi
	done
	[ "${#all[@]}" -gt 0 ] || return 0
	per=$((${#all[@]} / max))
	[ "$per" -ge 1 ] || per=1
	for s in "$@"; do
		if [ "$s" -eq $((max - 1)) ]; then out+=("${all[@]:$((s * per))}"); else out+=("${all[@]:$((s * per)):per}"); fi
	done
	# More slots than CPUs (a JOB_SLOTS override) leaves a high slot no slice: it shares the whole
	# set rather than run unpinned.
	[ "${#out[@]}" -gt 0 ] || out=("${all[@]}")
	(
		IFS=,
		echo "${out[*]}"
	)
}

temp() { [ -r "$temp_file" ] && echo $(($(cat "$temp_file") / 1000)) || echo 0; }
load() { cut -d' ' -f1 "$loadavg_file" | cut -d. -f1; }
mem_kb() { awk '/^MemAvailable:/ {print $2}' "${JOB_SLOT_MEMINFO:-/proc/meminfo}"; }

# CPUs a slotted run may use: its pin, else every CPU.
cores() {
	local pin n=0 r
	pin=$(heavy_cpus)
	[ -n "$pin" ] || {
		nproc --all
		return
	}
	for r in ${pin//,/ }; do
		if [[ $r == *-* ]]; then n=$((n + ${r#*-} - ${r%-*} + 1)); else n=$((n + 1)); fi
	done
	echo "$n"
}

ncores=$(cores)
# About four CPUs a slot; JOB_SLOTS overrides.
max=${JOB_SLOTS:-$((ncores / 4))}
[ "$max" -ge 1 ] || max=1

# Sets n (the pool now) and cut (the lines that shrank it, "heat", "memory", "load").
size() {
	local mem floor=${JOB_SLOT_MEM_FLOOR_KB:-8388608}
	n=$max cut=
	[ "$(temp)" -ge 95 ] && n=$((n - 1)) cut+=" heat"
	mem=$(mem_kb)
	if [ -n "$mem" ] && [ "$mem" -lt $((floor / 2)) ]; then
		n=1 cut+=" memory"
	elif [ -n "$mem" ] && [ "$mem" -lt "$floor" ]; then
		n=$((n - 1)) cut+=" memory"
	fi
	[ "$(load)" -gt "$ncores" ] && n=$((n - 1)) cut+=" load"
	[ "$n" -ge 1 ] || n=1
	cut=${cut# }
	cut=${cut// /, }
}

slots() {
	local n cut
	size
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
	size
	of='' why=''
	[ "$n" -eq "$max" ] || { of=" of $max" why=": $cut"; }
	echo "slots=$n$of$why busy=$(busy) waiting=$(waiting) temp=$(temp) load=$(load)"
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
			# A session's plain commands stay on the E-cores; a run in a slot gets the fast ones too,
			# but only its own slice of them.
			pin=$(slot_cpus "${got[@]}")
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

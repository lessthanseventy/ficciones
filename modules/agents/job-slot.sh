#!/usr/bin/env bash
# job-slot CMD [ARG…]: runs CMD once it holds one of the machine's job slots, so only a few heavy
# runs (builds, suites, gates, installs) overlap however many Claudes are open.
# job-slot --status: one line, slots= busy= waiting= temp= cpu= mem= (some avg10 pressure, %), busy= followed by
# " (babylon N)" while babylon holds units (they are in busy's count); a pool cut below its size
# says which line cut it (slots=4 of 8: memory); " hold=pressure" ends the line while runs are held.
# A run is admitted unless /proc/pressure cpu some avg10 is over JOB_SLOT_PSI_CPU (40) or memory over
# JOB_SLOT_PSI_MEM (10), or whenever no slot is busy: pressure from work outside the slots must not
# starve every run. It waits otherwise: this is the machine's one governor of CPU work.
# Load is no input: it counts waiting tasks, not a CPU short of time. Heat is no cut: at 100°C the CPU slows itself, which shows as slower work, not fewer runs.
# The pool (one slot per CPU up to 8, JOB_SLOTS overrides) is the ceiling and the weight unit; under
# JOB_SLOT_MEM_FLOOR_KB of MemAvailable (8 GB) it is halved, under half of that one slot. Pressure lags, so
# admissions are JOB_SLOT_STAGGER seconds apart (default 2).
# Slots are flock'd files; a lock dies with its holder, so a killed run never strands one.
# babylon's own heavy units (its `babylon` file in the pool dir: units=N pid=P at=T, fresh within 120s, pid alive)
# count as busy here, so a hand run waits on them; they never wait on this: babylon governs them through its own pool.
# The runs running split heavy_cpus (below) by weight, and every start and end of a run re-pins
# them all live (a lone run gets the whole set, two get halves). nice and io class are the caller's.
# JOB_SLOT_WEIGHT=N makes a run hold N slots (capped at the open slot count) for its whole length.
# A run's NIX_CONFIG gets `cores = <its CPUs at start>`, so nix-daemon's builds for it stay that wide,
# and `eval-cache = false`, so runs evaluating at once never meet on the shared eval-cache SQLite.
dir=${JOB_SLOT_DIR:-${XDG_RUNTIME_DIR:-/tmp}/job-slots}
mkdir -p "$dir"

temp_file=${JOB_SLOT_TEMP:-$(grep -lx x86_pkg_temp /sys/class/thermal/thermal_zone*/type 2>/dev/null | head -1 | sed 's/type$/temp/')}
psi_dir=${JOB_SLOT_PSI:-/proc/pressure}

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

# $1 and its descendants, each pinned to CPU list $2 before its children are listed: a fork after
# the pin inherits it, one before is listed.
pin_tree() {
	local p
	taskset -a -p -c "$2" "$1" >/dev/null 2>&1
	for p in $(pgrep -P "$1"); do pin_tree "$p" "$2"; done
}

# Re-splits heavy_cpus among the live runs (files run-<start>-<job-slot pid> holding
# "job-slot-pid command-pid weight"), oldest first, by weight, and pins each one's process tree.
# A run left no CPU (more runs than CPUs) shares the whole set. Call with the lock held.
resplit() {
	local all=() c f jpid cpid w total=0 cum=0 lo hi cpus=() pids=() ws=() i
	for c in $(heavy_cpus | tr , ' '); do
		if [[ $c == *-* ]]; then mapfile -t -O "${#all[@]}" all < <(seq "${c%-*}" "${c#*-}"); else all+=("$c"); fi
	done
	[ "${#all[@]}" -gt 0 ] || return 0
	for f in "$dir"/run-*; do
		[ -e "$f" ] || continue
		read -r jpid cpid w <"$f"
		if kill -0 "$jpid" 2>/dev/null; then
			pids+=("$cpid")
			ws+=("$w")
			total=$((total + w))
		else
			rm -f "$f"
		fi
	done
	for i in "${!pids[@]}"; do
		lo=$((${#all[@]} * cum / total))
		cum=$((cum + ws[i]))
		hi=$((${#all[@]} * cum / total))
		if [ "$hi" -gt "$lo" ]; then cpus=("${all[@]:lo:hi-lo}"); else cpus=("${all[@]}"); fi
		pin_tree "${pids[i]}" "$(
			IFS=,
			echo "${cpus[*]}"
		)"
	done
}

temp() { [ -r "$temp_file" ] && echo $(($(cat "$temp_file") / 1000)) || echo 0; }
# some avg10 of a pressure file, as a number (0 where unreadable)
psi() { awk '/^some/ {sub("avg10=", "", $2); print $2 + 0; f = 1} END {if (!f) print 0}' "$psi_dir/$1" 2>/dev/null || echo 0; }
pressed() { awk -v c="$(psi cpu)" -v m="$(psi memory)" -v ct="${JOB_SLOT_PSI_CPU:-40}" -v mt="${JOB_SLOT_PSI_MEM:-10}" 'BEGIN {exit !(c > ct || m > mt)}'; }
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
pool=$((ncores < 8 ? ncores : 8))
max=${JOB_SLOTS:-$pool}
[ "$max" -ge 1 ] || max=1
stagger=${JOB_SLOT_STAGGER:-2}

# Sets n (the pool now) and cut (the line that shrank it: "memory").
size() {
	local mem floor=${JOB_SLOT_MEM_FLOOR_KB:-8388608}
	n=$max cut=
	mem=$(mem_kb)
	if [ -n "$mem" ] && [ "$mem" -lt $((floor / 2)) ]; then
		n=1 cut+=" memory"
	elif [ -n "$mem" ] && [ "$mem" -lt "$floor" ]; then
		n=$(((n + 1) / 2)) cut+=" memory"
	fi
	[ "$n" -ge 1 ] || n=1
	cut=${cut# }
	cut=${cut// /, }
}

slots() {
	local n cut
	size
	echo "$n"
}

# babylon's units: 0 unless its file is fresh (120s) and its pid alive, so a dead babylon holds nothing.
babylon_units() {
	local units='' pid='' at='' f
	if [ -r "$dir/babylon" ]; then read -r f <"$dir/babylon" || true; fi
	for f in $f; do
		case $f in units=* | pid=* | at=*) printf -v "${f%%=*}" %s "${f#*=}" ;; esac
	done
	case $units$pid$at in *[!0-9]* | '') echo 0 && return ;; esac
	[ -n "$units" ] && [ -n "$pid" ] && [ -n "$at" ] || { echo 0 && return; }
	if kill -0 "$pid" 2>/dev/null && [ $(($(date +%s) - at)) -le 120 ]; then echo "$units"; else echo 0; fi
}

busy() {
	local i b=0
	for ((i = 0; i < max; i++)); do
		flock -n "$dir/slot-$i" true 2>/dev/null || b=$((b + 1))
	done
	echo $((b + $(babylon_units)))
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
	bu=$(babylon_units)
	bnote=''
	[ "$bu" -eq 0 ] || bnote=" (babylon $bu)"
	b=$(busy)
	hold=''
	# held as admission holds: pressure over a hold while a slot is busy
	if [ "$b" -gt 0 ] && pressed; then hold=' hold=pressure'; fi
	echo "slots=$n$of$why busy=$b$bnote waiting=$(waiting) temp=$(temp) cpu=$(psi cpu) mem=$(psi memory)$hold"
	exit 0
fi
[ $# -gt 0 ] || {
	echo "usage: job-slot CMD [ARG…] | job-slot --status" >&2
	exit 2
}

# A run inside a slot already (a gate's own suite) must not wait on the pool it is holding.
[ -n "$JOB_SLOT" ] && exec "$@"

runfile=$dir/run-$(date +%s%N)-$$
# A run's end gives its CPUs to the runs left.
release() {
	rm -f "$dir/wait-$$"
	[ -e "$runfile" ] || return 0
	exec {lk}>"$dir/lock"
	flock "$lk"
	rm -f "$runfile"
	resplit
}
trap release EXIT
want=${JOB_SLOT_WEIGHT:-1}
case $want in '' | *[!0-9]* | 0) want=1 ;; esac
start=$SECONDS
said=
# Pressure lags a start, so admissions are `stagger` seconds apart or a burst of waiters would all
# see it low. The admit lock is held from the check until the slots are taken (or not) and the
# time is stamped only for a run that got them: a run that finds no slots costs the others nothing.
last_admit() {
	local last
	last=$(cat "$dir/admitted" 2>/dev/null)
	echo "${last:-0}"
}
while :; do
	n=$(slots)
	w=$want
	[ "$w" -le "$n" ] || w=$n
	# All w files or none: a run that waits holds nothing, so two heavy runs never each hold part.
	fds=()
	got=()
	why=slots
	exec {ak}>"$dir/admit"
	flock "$ak"
	now=$((${EPOCHREALTIME/./} / 1000))
	if pressed && [ "$(busy)" -gt 0 ]; then
		why=pressure
	elif [ $((now - $(last_admit))) -lt $((stagger * 1000)) ]; then
		why=stagger
	else
		for ((i = 0; i < n && ${#got[@]} < w; i++)); do
			exec {fd}>"$dir/slot-$i"
			if flock -n "$fd"; then
				fds+=("$fd")
				got+=("$i")
			else
				exec {fd}>&-
			fi
		done
		[ "${#got[@]}" -eq "$w" ] && echo "$now" >"$dir/admitted"
	fi
	exec {ak}>&-
	if [ "${#got[@]}" -eq "$w" ]; then
		rm -f "$dir/wait-$$"
		[ -n "$said" ] && echo "job-slot: got slot ${got[*]} after $((SECONDS - start))s" >&2
		# The command gets no copy of the lock fds, so a daemon it leaves running never holds a slot.
		(
			for fd in "${fds[@]}"; do exec {fd}>&-; done
			# A session's plain commands stay on the E-cores; a run in a slot gets the fast ones too,
			# its share of them. It joins the split before exec, so the command starts pinned.
			exec {lk}>"$dir/lock"
			flock "$lk"
			echo "$$ $BASHPID $w" >"$runfile"
			resplit
			exec {lk}>&-
			# nix-daemon builds outside this process tree, so its own `cores` (default: every CPU) is what a build
			# gets unless told: the CPUs this run is pinned to, the same cap the run itself has.
			nix_cores=$(nproc)
			# Runs evaluate at once; the shared eval-cache SQLite loses to "is busy" and prints into a check's output.
			export NIX_CONFIG="${NIX_CONFIG:+$NIX_CONFIG$'\n'}cores = $nix_cores"$'\n'"eval-cache = false"
			JOB_SLOT=${got[0]} exec "$@"
		)
		exit $?
	fi
	for fd in "${fds[@]}"; do exec {fd}>&-; done
	if [ -z "$said" ]; then
		: >"$dir/wait-$$"
		case $why in
		pressure) echo "job-slot: cpu pressure $(psi cpu) mem pressure $(psi memory) is over the hold, waiting" >&2 ;;
		stagger) echo "job-slot: another run was just admitted, waiting" >&2 ;;
		*)
			if [ "$w" -gt 1 ]; then
				echo "job-slot: fewer than $w of $n slots free, waiting" >&2
			else
				echo "job-slot: all $n slots busy, waiting" >&2
			fi
			;;
		esac
		said=1
	fi
	sleep 1
done

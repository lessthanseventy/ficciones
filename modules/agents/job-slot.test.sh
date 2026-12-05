#!/usr/bin/env bash
# shellcheck disable=SC2016 # the single-quoted $JOB_SLOT is for the inner shell
# job-slot.sh: a heavy run waits for a free slot and, while another run holds a slot, for cpu and memory pressure to be under their holds; the pool follows the slotted CPUs and shrinks when short of memory
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin"
ln -s "$here/job-slot.sh" "$tmp/bin/job-slot"
export PATH="$tmp/bin:$PATH" JOB_SLOT_DIR="$tmp/slots" JOB_SLOT_TEMP="$tmp/temp" JOB_SLOT_PSI="$tmp/psi"
unset JOB_SLOT JOB_SLOTS JOB_SLOT_PSI_CPU JOB_SLOT_PSI_MEM
export JOB_SLOT_STAGGER=0
cool() { echo 60000 >"$tmp/temp"; }
hot() { echo 97000 >"$tmp/temp"; }
mkdir "$tmp/psi"
psi() {
	printf 'some avg10=%s avg60=0.00 avg300=0.00 total=0\nfull avg10=0.00 avg60=0.00 avg300=0.00 total=0\n' "$1" >"$tmp/psi/cpu"
	printf 'some avg10=%s avg60=0.00 avg300=0.00 total=0\n' "$2" >"$tmp/psi/memory"
}
idle() { psi 2.00 0.00; }
loaded() { psi 55.00 0.00; }
busy() { job-slot --status | sed 's/.*busy=\([0-9]*\).*/\1/'; }
# sizing runs against a fake i7-13700H layout (P 0-11, E 12-19, four kept: 16 CPUs, 8 slots)
mkdir -p "$tmp/size/cpu_core" "$tmp/size/cpu_atom"
echo 0-11 >"$tmp/size/cpu_core/cpus"
echo 12-19 >"$tmp/size/cpu_atom/cpus"
export JOB_SLOT_MEMINFO="$tmp/meminfo"
mem() { echo "MemAvailable: $(($1 * 1048576)) kB" >"$tmp/meminfo"; }
status() { CPU_SYSFS="$tmp/size" job-slot --status; }
slots() { status | sed 's/.*slots=\([0-9]*\).*/\1/'; }
bad=0
is() {
	if [ "$2" = "$3" ]; then echo "ok    $1"; else
		echo "WRONG $1: got '$2', want '$3'"
		bad=1
	fi
}
cool
mem 32
idle
is "arguments survive" "$(job-slot printf '%s|' 'a b' c)" "a b|c|"
is "exit status passes through" "$(
	job-slot sh -c 'exit 3'
	echo $?
)" "3"
is "the run knows its slot" "$(job-slot sh -c 'echo $JOB_SLOT')" "0"
is "the pool is 8 slots when cool and idle, on 16 CPUs" "$(slots)" "8"
is "a full pool says no cause" "$(status | cut -d' ' -f1)" "slots=8"
hot
is "heat takes no slot" "$(slots)" "8"
is "the status line carries the temperature" "$(status | sed 's/.*temp=\([0-9]*\).*/\1/')" "97"
cool
mem 6
is "the pool is halved under the memory floor" "$(slots)" "4"
is "memory is named" "$(status | cut -d' ' -f1-4)" "slots=4 of 8: memory"
mem 3
is "one slot under half the floor" "$(slots)" "1"
mem 32
loaded
is "pressure takes no slot" "$(slots)" "8"
is "with no slot busy nothing is held, whatever the pressure" "$(status | sed 's/.*temp=[0-9]* //')" "cpu=55 mem=0"
# a fresh babylon file with a live pid makes a slot busy, so the hold shows
echo "units=8 pid=$$ at=$(date +%s)" >"$tmp/slots/babylon"
is "the status line carries cpu and memory pressure and the hold" "$(status | sed 's/.*temp=[0-9]* //')" "cpu=55 mem=0 hold=pressure"
is "the hold is gone under its threshold" "$(JOB_SLOT_PSI_CPU=60 status | sed 's/.*temp=[0-9]* //')" "cpu=55 mem=0"
psi 2.00 11.00
is "memory pressure over its hold holds too" "$(status | sed 's/.*temp=[0-9]* //')" "cpu=2 mem=11 hold=pressure"
rm "$tmp/slots/babylon"
loaded
hot
mem 6
loaded
is "heat, memory and pressure together: memory alone cuts" "$(status | cut -d' ' -f1-4)" "slots=4 of 8: memory"
cool
mem 32
idle
is "JOB_SLOTS overrides the size" "$(JOB_SLOTS=2 slots)" "2"
is "never below one" "$(JOB_SLOTS=1 slots)" "1"
rm "$tmp/size/cpu_atom/cpus"
is "no E-cores: the pool follows the CPUs, up to 8" "$(slots)" "$(($(nproc --all) < 8 ? $(nproc --all) : 8))"
echo 12-19 >"$tmp/size/cpu_atom/cpus"
cool
mem 32
idle

# admission by pressure: with a slot busy, a run waits while cpu or memory pressure is over its hold and goes once it falls
# hold waits on a file its job writes, not on `busy`: a status probe takes the slot's lock for an instant, and the job's own pressure check
# that meets it sees a busy slot and waits for a pressure that never falls. Polls are 60s: under the gate a start can take over 10s.
hold() {
	rm -f "$tmp/release" "$tmp/held"
	job-slot sh -c 'touch "$2"; while [ ! -e "$1" ]; do sleep 0.1; done' _ "$tmp/release" "$tmp/held" &
	for _ in $(seq 600); do
		[ -e "$tmp/held" ] && break
		sleep 0.1
	done
}
waits_on_load() {
	for _ in $(seq 600); do
		grep -q "cpu pressure 55 mem pressure 0 is over the hold, waiting" "$tmp/err" && return 0
		sleep 0.1
	done
	return 1
}
loaded
hold
: >"$tmp/err"
job-slot echo admitted >"$tmp/out" 2>"$tmp/err" &
waits_on_load
is "the wait names the pressure" "$?" "0"
is "a run waits while pressure is over the hold and a slot is busy" "$(cat "$tmp/out")" ""
idle
touch "$tmp/release"
wait
is "it runs once the pressure falls" "$(cat "$tmp/out")" "admitted"
# no slot busy: pressure from outside the slots admits one run, and a second waits
loaded
is "with no slot busy a run is admitted whatever the pressure" "$(job-slot echo first)" "first"
hold
: >"$tmp/err"
job-slot echo second >"$tmp/second" 2>"$tmp/err" &
waits_on_load
is "a second run waits under that pressure" "$(cat "$tmp/second")" ""
touch "$tmp/release"
idle
wait
is "and runs when the first ends and the pressure falls" "$(cat "$tmp/second")" "second"
psi 39.90 9.90
is "pressure just under the holds admits" "$(job-slot echo ok)" "ok"
idle
# babylon's units (its `babylon` file) count as busy while its pid lives and the file is fresh
babylon() { echo "units=8 pid=$1 at=$2" >"$tmp/slots/babylon"; }
waits_on_load_of() {
	for _ in $(seq 600); do
		grep -q "cpu pressure $1 mem pressure 0 is over" "$tmp/err" && return 0
		sleep 0.1
	done
	return 1
}
loaded
babylon $$ "$(date +%s)"
is "--status shows babylon's units" "$(status | sed 's/.*busy=\([0-9]*\) \((babylon [0-9]*)\).*/\1 \2/')" "8 (babylon 8)"
: >"$tmp/err"
# timeout: a babylon file that never stops holding fails the test instead of hanging it
timeout 60 job-slot echo admitted >"$tmp/out" 2>"$tmp/err" &
waits_on_load_of 55
is "the hand run says it waits on the pressure" "$?" "0"
is "a hand run waits under pressure while babylon holds units" "$(cat "$tmp/out")" ""
babylon $$ "$(($(date +%s) - 300))"
wait
is "a stale babylon file stops holding it" "$(cat "$tmp/out")" "admitted"
is "and --status drops the note" "$(status | grep -c babylon)" "0"
sh -c 'exit 0' &
dead=$!
wait $dead
babylon "$dead" "$(date +%s)"
is "a dead babylon pid holds nothing" "$(timeout 60 job-slot echo ran)" "ran"
rm "$tmp/slots/babylon"
idle
# admissions are JOB_SLOT_STAGGER apart
a=$(JOB_SLOT_STAGGER=2 job-slot date +%s%N)
b=$(JOB_SLOT_STAGGER=2 job-slot date +%s%N)
is "two admissions are at least the stagger apart" "$((b - a >= 2000000000 ? 1 : 0))" "1"

export JOB_SLOTS=1
job-slot sleep 2 &
for _ in $(seq 50); do
	[ "$(busy)" = 1 ] && break
	sleep 0.1
done
is "a held slot shows busy" "$(busy)" "1"
is "a nested run takes no second slot" "$(JOB_SLOT=0 job-slot echo in)" "in"
out=$(job-slot echo after 2>"$tmp/err")
is "a run waits for the slot, then runs" "$out" "after"
grep -q "all 1 slots busy, waiting" "$tmp/err"
is "the wait is said" "$?" "0"
grep -q "got slot 0 after" "$tmp/err"
is "the slot it got is said" "$?" "0"
# a run that finds no slot leaves no admission stamp, so it costs the others no stagger
job-slot sleep 6 &
for _ in $(seq 50); do
	[ "$(busy)" = 1 ] && break
	sleep 0.1
done
stamp=$(cat "$tmp/slots/admitted")
sleep 2.2
JOB_SLOT_STAGGER=2 timeout 1.5 job-slot echo never 2>/dev/null
is "a run that got no slot stamps no admission" "$(cat "$tmp/slots/admitted")" "$stamp"
kill %1 2>/dev/null
wait
wait
mkdir "$tmp/four" && mkdir "$tmp/four/cpu_core" "$tmp/four/cpu_atom" && echo 0-1 >"$tmp/four/cpu_core/cpus" && echo 2-3 >"$tmp/four/cpu_atom/cpus"
is "a run's nix gets its CPUs as cores and no shared eval cache" "$(
	unset NIX_CONFIG
	CPU_SYSFS="$tmp/four" JOB_SLOT_KEEP=0 job-slot sh -c 'echo "$NIX_CONFIG"'
)" "$(printf "cores = 4\neval-cache = false")"
is "an existing NIX_CONFIG is kept, cores and no eval-cache after it" "$(NIX_CONFIG="x = y" CPU_SYSFS="$tmp/four" JOB_SLOT_KEEP=0 job-slot sh -c 'echo "$NIX_CONFIG"' | tr '\n' '|')" "x = y|cores = 4|eval-cache = false|"

job-slot sh -c 'sleep 3 & exit 0'
is "a daemon left behind holds no slot" "$(busy)" "0"

is "agent-work --slot runs in a slot" "$(bash "$here/agent-work.sh" --slot 'echo $JOB_SLOT')" "0"
is "agent-work alone takes none" "$(bash "$here/agent-work.sh" 'echo ${JOB_SLOT:-none}')" "none"

# fake core lists: P 0-1 (CPU 0 kept for the desktop), E 2-3; the pin needs 4 CPUs to be real
if [ "$(nproc --all)" -ge 4 ]; then
	mkdir -p "$tmp/sys/cpu_core" "$tmp/sys/cpu_atom"
	echo 0-1 >"$tmp/sys/cpu_core/cpus"
	echo 2-3 >"$tmp/sys/cpu_atom/cpus"
	allowed='grep Cpus_allowed_list /proc/self/status | cut -f2'
	is "a slotted run sees the E-cores and the P-cores but the kept ones" \
		"$(CPU_SYSFS="$tmp/sys" JOB_SLOT_KEEP=1 bash "$here/agent-work.sh" --slot "$allowed")" "1-3"
	is "a plain command sees the E-cores only" \
		"$(CPU_SYSFS="$tmp/sys" JOB_SLOT_KEEP=1 bash "$here/agent-work.sh" "$allowed")" "2-3"
	is "menard's direct job-slot run is widened too" \
		"$(CPU_SYSFS="$tmp/sys" JOB_SLOT_KEEP=1 taskset -c 2-3 job-slot sh -c "$allowed")" "1-3"
	# the heavy set here is CPUs 1-3 (P 0-1 with 0 kept, E 2-3)
	fake() { CPU_SYSFS="$tmp/sys" JOB_SLOT_KEEP=1 JOB_SLOTS=3 "$@"; }
	is "a lone run gets the whole heavy set" "$(fake job-slot sh -c "$allowed")" "1-3"
	is "a lone run of weight 2 gets it too" "$(fake env JOB_SLOT_WEIGHT=2 job-slot sh -c "$allowed")" "1-3"
	# A starts alone and has a child; B joins (A is re-pinned before B runs), B ends (A gets its CPUs back)
	pair() {
		local d
		d=$(mktemp -d -p "$tmp")
		fake env JOB_SLOT_WEIGHT="$1" job-slot sh -c "
			sleep 30 & gc=\$!
			$allowed >$d/a1
			touch $d/a-ready
			until [ -e $d/b-up ]; do sleep 0.1; done
			$allowed >$d/a2
			grep Cpus_allowed_list /proc/\$gc/status | cut -f2 >$d/gc2
			touch $d/a-saw2
			for _ in \$(seq 10); do
				$allowed >$d/a3
				[ \"\$(cat $d/a3)\" = 1-3 ] && break
				sleep 0.1
			done
			kill \$gc" &
		until [ -e "$d/a-ready" ]; do sleep 0.1; done
		fake env JOB_SLOT_WEIGHT="$2" job-slot sh -c "
			$allowed >$d/b1
			touch $d/b-up
			until [ -e $d/a-saw2 ]; do sleep 0.1; done"
		wait
		echo "$(cat "$d/a1") $(cat "$d/a2") $(cat "$d/gc2") $(cat "$d/b1") $(cat "$d/a3")"
	}
	is "a second run halves it, re-pins the first's children, and gives it back when it ends" "$(pair 1 1)" "1-3 1 1 2-3 1-3"
	is "the split follows the weights" "$(pair 2 1)" "1-3 1-2 1-2 3 1-3"
	# the default keep (four threads) on the i7-13700H layout: P 0-11, E 12-19
	if [ "$(nproc --all)" -ge 20 ]; then
		echo 0-11 >"$tmp/sys/cpu_core/cpus"
		echo 12-19 >"$tmp/sys/cpu_atom/cpus"
		is "a slotted run gets CPUs 4-19 by default" \
			"$(CPU_SYSFS="$tmp/sys" bash "$here/agent-work.sh" --slot "$allowed")" "4-19"
		is "a plain command gets CPUs 12-19" \
			"$(CPU_SYSFS="$tmp/sys" bash "$here/agent-work.sh" "$allowed")" "12-19"
	fi
	rm "$tmp/sys/cpu_atom/cpus"
	is "no E-cores: a slotted run is left as it is" \
		"$(CPU_SYSFS="$tmp/sys" taskset -c 2 job-slot sh -c "$allowed")" "2"
fi

export JOB_SLOTS=3
await_busy() {
	for _ in $(seq 50); do
		[ "$(busy)" = "$1" ] && return
		sleep 0.1
	done
}
JOB_SLOT_WEIGHT=2 job-slot sleep 2 &
await_busy 2
is "a weight of 2 holds two slots" "$(busy)" "2"
JOB_SLOT_WEIGHT=2 job-slot echo second 2>"$tmp/err" >"$tmp/out" &
sleep 0.5
is "a weight-2 run with one slot free holds none of it" "$(busy)" "2"
wait
is "it runs once two are free" "$(cat "$tmp/out")" "second"
JOB_SLOT_WEIGHT=9 job-slot sleep 2 &
await_busy 3
is "a weight above the slot count takes all slots" "$(busy)" "3"
wait
JOB_SLOT_WEIGHT=1 job-slot sleep 2 &
await_busy 1
is "a weight of 1 holds one slot" "$(busy)" "1"
wait
is "a junk weight is one slot" "$(JOB_SLOT_WEIGHT=x job-slot job-slot --status | sed 's/.*busy=\([0-9]*\).*/\1/')" "1"
exit $bad

#!/usr/bin/env bash
# scripts/try-vm.sh try, with no VM: a stub builds, a stub stands in for the guest's run script and a
# stub notify-send records what the human would have seen.
here="$(cd "$(dirname "$0")" && pwd)"
t=$(mktemp -d)
trap 'kill $(jobs -p) 2>/dev/null; rm -rf "$t"' EXIT

bad=0
fail() {
	printf 'FAIL %s\n' "$1"
	bad=1
}

mkdir -p "$t/bin" "$t/vm/bin" "$t/run"
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >>"%s/notices"\n' "$t" >"$t/bin/notify-send"
printf '#!/bin/sh\necho "%s"\n' "$t/vm" >"$t/build"
chmod +x "$t/bin/notify-send" "$t/build"
export PATH="$t/bin:$PATH" XDG_RUNTIME_DIR="$t/run" TRY_VM_BUILD="$t/build" TRY_VM_QUICK=1 TRY_VM_GL=0
state="$("$here/try-vm.sh" state)"

stub() { printf '#!/bin/sh\n%s\n' "$1" >"$t/vm/bin/run-try-vm" && chmod +x "$t/vm/bin/run-try-vm"; }
notices() { cat "$t/notices" 2>/dev/null || true; }

# a guest that dies at once: the building notice, then one naming a log that is kept
stub 'echo boom; exit 1'
"$here/try-vm.sh" try >/dev/null 2>&1 && fail "try exits 0 when the guest dies at once"
case "$(notices)" in *"building the desktop from"*) ;; *) fail "no building notice: $(notices)" ;; esac
log="$state.log"
case "$(notices)" in *"$log"*) ;; *) fail "the failure notice does not name $log: $(notices)" ;; esac
grep -q boom "$log" || fail "the log is missing or empty"
[ -e "$state" ] && fail "the state is left after a failure"

# a build that fails: a notice naming the log
printf '#!/bin/sh\necho nope >&2\nexit 1\n' >"$t/build"
: >"$t/notices"
"$here/try-vm.sh" try >/dev/null 2>&1 && fail "try exits 0 when the build fails"
case "$(notices)" in *"did not build"*"$log"*) ;; *) fail "no build-failure notice: $(notices)" ;; esac
grep -q nope "$log" || fail "the build's output is not in the log"
printf '#!/bin/sh\necho "%s"\n' "$t/vm" >"$t/build"

# a guest that stays: a second start says so, exits 0 and starts nothing
stub 'echo "$$" >>"'"$t"'/starts"; sleep 30'
: >"$t/notices"
"$here/try-vm.sh" try >/dev/null 2>&1 &
first=$!
for _ in $(seq 50); do
	[ -f "$state/started" ] && break
	sleep 0.2
done
[ -f "$state/started" ] || fail "the first start never launched"
sleep 1.5
"$here/try-vm.sh" try >/dev/null 2>&1 || fail "the second start exits non-zero"
case "$(notices)" in *"already up"*) ;; *) fail "no already-up notice: $(notices)" ;; esac
[ "$(wc -l <"$t/starts")" = 1 ] || fail "the second start started a guest"
kill -0 "$first" 2>/dev/null || fail "the first start died with the second"
sock="$t/run/web/try-babylon.sock"
for _ in $(seq 25); do
	[ -S "$sock" ] && break
	sleep 0.2
done
[ -S "$sock" ] || fail "no try-babylon socket while the guest is up"

# stopped from outside: no guest and no state left
kill "$first"
wait "$first" 2>/dev/null
[ -e "$state" ] && fail "the state is left after the first start is killed"
[ -e "$sock" ] && fail "the try-babylon socket is left after the window closes"

# down: the socket goes with it
"$here/try-vm.sh" try >/dev/null 2>&1 &
second=$!
for _ in $(seq 50); do
	[ -S "$sock" ] && break
	sleep 0.2
done
[ -S "$sock" ] || fail "the second start made no socket"
"$here/try-vm.sh" down >/dev/null
[ -e "$sock" ] && fail "the try-babylon socket is left after down"
wait "$second" 2>/dev/null
pgrep -f "$t/vm/bin/run-try-vm" >/dev/null && fail "a guest is left running"

# the window's own GL failing falls back to software
# shellcheck disable=SC2016 # expanded by the stub
stub 'case "$QEMU_OPTS" in *gl=on*) exit 1 ;; esac; echo "$QEMU_OPTS" >"'"$t"'/opts"; sleep 2'
TRY_VM_GL=1 "$here/try-vm.sh" try >/dev/null 2>&1 || fail "no fallback to software when GL does not start"
[ -e "$log" ] && fail "the log is left after a window that stayed and closed"
case "$(cat "$t/opts" 2>/dev/null)" in *" -name try:"[!\ ]*"Ctrl+Alt+G"[!\ ]*" "*) ;; *) fail "the title does not name the key: $(cat "$t/opts" 2>/dev/null)" ;; esac

[ $bad = 0 ] && echo "try-vm script: ok"
exit $bad

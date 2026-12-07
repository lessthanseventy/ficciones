#!/usr/bin/env bash
# sandbox:test — the fixture (prints, exits 3, goes past a 2G cap, curls out, asks Hex) through the verb:
# its output, the 3 and the OOM line come back, example.com is refused, Hex answers through the proxy,
# and no guest, disk or state is left behind.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
out="$(mktemp -d "/var/tmp/sandbox-test.XXXXXX")"
export SANDBOX_STATE_DIR="$out/state"
mkdir -p "$SANDBOX_STATE_DIR"
trap 'rm -rf "$out"' EXIT
fail() {
	echo "sandbox:test: $1" >&2
	exit 1
}
before="$(find "$SANDBOX_STATE_DIR" -maxdepth 1 -name "sandbox-vm.*" | wc -l)"

rc=0
"$root/scripts/sandbox-vm.sh" "$root/scripts/sandbox-fixture" --mem 4G --out "$out/r" >"$out/log" 2>&1 || rc=$?
[ "$rc" = 3 ] || {
	cat "$out/log" >&2
	fail "exit was $rc, wanted the script's 3"
}
grep -q 'hello from the guest' "$out/r/stdout" || fail "stdout lost"
grep -q 'scope rc=137' "$out/r/stdout" || fail "the 2G scope was not killed"
grep -q 'Memory cgroup out of memory' "$out/r/oom.txt" || fail "no OOM line"
grep -q 'curl rc=' "$out/r/stdout" || fail "curl to example.com did not fail"
grep -q 'deny CONNECT example.com:443' "$out/r/proxy.log" || fail "the proxy never saw example.com"
grep -qE 'allow (builds|repo)\.hex\.pm:443' "$out/r/proxy.log" || fail "Hex never went through the proxy"
[ "$(cat "$out/r/steps/hex-info/exit")" = 0 ] || fail "mix hex.info jason failed"
# 4G asked: MemTotal is a little under 4194304 kB (the kernel keeps some); a 2G or 8G guest is outside this
awk '{ exit !($2 > 3500000 && $2 <= 4194304) }' "$out/r/guest-memory" || fail "--mem not applied"
[ "$(cat "$out/r/swap-lines")" = 0 ] || fail "the guest has swap"
after="$(find "$SANDBOX_STATE_DIR" -maxdepth 1 -name "sandbox-vm.*" | wc -l)"
[ "$before" = "$after" ] || fail "state left behind"
! pgrep -f "$SANDBOX_STATE_DIR" >/dev/null || fail "a guest is still running"
echo "sandbox:test: ok"

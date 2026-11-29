#!/usr/bin/env bash
# shellcheck disable=SC1091,SC2034  # sourced from the repo root; the sourced functions read these
# nested_wait waits for the instance to answer and gives up with a message; nested_step names
# the failed step and prints hyprctl's own words. hyprctl is a stub: no compositor is started.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"
# shellcheck disable=SC2016
cat >"$tmp/bin/hyprctl" <<'EOF2'
#!/usr/bin/env bash
case "$1" in
version)
	n=$(($(cat "$STUB_DIR/count" 2>/dev/null || echo 0) + 1))
	echo "$n" >"$STUB_DIR/count"
	[ "$n" -gt "${STUB_FAILS:-0}" ] || exit 1
	;;
*)
	echo "hyprctl says no"
	exit 6
	;;
esac
EOF2
chmod +x "$tmp/bin/hyprctl"
export PATH="$tmp/bin:$PATH" STUB_DIR="$tmp"
. scripts/hypr-nested.sh
scratch="$tmp/scratch"
nested=stub
nested_pause=0.01

bad=0
fail() {
	echo "WRONG  $*"
	bad=1
}

STUB_FAILS=3 nested_wait || fail "did not wait for an instance that answers on the 4th try"
[ "$(cat "$tmp/count")" = 4 ] || fail "polled $(cat "$tmp/count") times, not 4"

rm "$tmp/count"
err=$(STUB_FAILS=99 nested_tries=5 nested_wait 2>&1 >/dev/null) && fail "gave up on nothing"
[ "$(cat "$tmp/count")" = 5 ] || fail "polling is not bounded by nested_tries"
case "$err" in *"never answered"*) ;; *) fail "no message when it never answers: $err" ;; esac

err=$(nested_step "output create headless" n output create headless 2>&1 >/dev/null) && fail "a failed step returned 0"
case "$err" in *"output create headless"*"hyprctl says no"*) ;; *) fail "step name or hyprctl output missing: $err" ;; esac
nested_step "version" n version >/dev/null 2>&1 || fail "a passing step returned non-zero"

[ "$bad" = 0 ] && echo "ok  hypr-nested waits for the instance and says what failed"
exit "$bad"

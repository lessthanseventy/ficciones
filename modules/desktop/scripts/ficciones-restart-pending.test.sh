#!/usr/bin/env bash
# ficciones-restart-pending: idle moves the waiting units but not a mid-turn funes; now moves all;
# a unit's own start clears its line
s="$(cd "$(dirname "$0")" && pwd)/ficciones-restart-pending"
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
export FICCIONES_PENDING="$t/pending" SYSTEMCTL="$t/systemctl" TMUX_BIN="$t/tmux"
printf '#!/bin/sh\necho "$@" >>%s/calls\n' "$t" >"$t/systemctl"
printf '#!/bin/sh\necho "esc to interrupt"\n' >"$t/tmux"
chmod +x "$t/systemctl" "$t/tmux"

bad=0
check() { [ "$2" = "$3" ] || {
	printf 'FAIL %s\n--- want\n%s\n--- got\n%s\n' "$1" "$2" "$3"
	bad=1
}; }

"$s" add astal-shell funes
check "list" "astal-shell
funes" "$("$s" list)"
"$s" idle >/dev/null
check "idle skips a mid-turn funes" "--user restart astal-shell.service" "$(cat "$t/calls")"
rm "$t/calls"
printf '#!/bin/sh\n' >"$t/tmux"
"$s" idle >/dev/null
check "idle moves a funes between turns" "--user restart astal-shell.service
--user restart funes.service" "$(cat "$t/calls")"
rm "$t/calls"
printf '#!/bin/sh\necho "esc to interrupt"\n' >"$t/tmux"
"$s" now >/dev/null
check "now moves funes mid-turn too" "--user restart astal-shell.service
--user restart funes.service" "$(cat "$t/calls")"
"$s" clear astal-shell
check "clear drops one line" "funes" "$("$s" list)"
"$s" clear funes
check "clear drops the last" "" "$("$s" list)"
[ "$bad" = 0 ] && echo "ficciones-restart-pending: ok"
exit "$bad"

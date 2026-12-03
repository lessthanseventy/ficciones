#!/usr/bin/env bash
# arena-ticket: with an arena window, tell it the ticket and bring it forward; with none, open one on it
s="$(cd "$(dirname "$0")" && pwd)/arena-ticket"
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
for c in arena kitty; do printf '#!/bin/sh\necho %s "$@" >>%s/calls\n' "$c" "$t" >"$t/$c"; done
# shellcheck disable=SC2016 # $1 is the stub's own
printf '#!/bin/sh\nif [ "$1" = clients ]; then cat %s/clients; else echo hyprctl "$@" >>%s/calls; fi\n' "$t" "$t" >"$t/hyprctl"
chmod +x "$t"/arena "$t"/kitty "$t"/hyprctl
export PATH="$t:$PATH"

bad=0
check() { [ "$2" = "$3" ] || {
	printf 'FAIL %s\n--- want\n%s\n--- got\n%s\n' "$1" "$2" "$3"
	bad=1
}; }

echo '[{"class":"kitty"},{"class":"arena"}]' >"$t/clients"
"$s" '#2424'
check "an open arena is told and brought forward" 'arena plan 2424
hyprctl dispatch hl.dsp.focus({ window = "class:^arena$" })' "$(cat "$t/calls")"
rm "$t/calls"

echo '[{"class":"kitty"}]' >"$t/clients"
"$s" 2424
check "with none, a kitty opens arena on the ticket" "kitty --title=arena --class=arena arena plan 2424" "$(cat "$t/calls")"

exit $bad

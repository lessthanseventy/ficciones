#!/usr/bin/env bash
# the Super-tap menu: a key is used once per level, every entry acts or opens a submenu, and the top level stays one screen
set -euo pipefail
if ! command -v yq >/dev/null; then
	echo "SKIPPED which-key — needs yq (yq-go)"
	[ -n "${CHECK_ALLOW_SKIP:-}" ]
	exit
fi
f="$(cd "$(dirname "$0")" && pwd)/templates/which-key.yaml"
bad=0
fail() {
	printf 'FAIL %s\n' "$1"
	bad=1
}

dups=$(yq -r '[.. | select(tag == "!!map" and (has("menu") or has("submenu"))) | (.menu // .submenu) | map(.key) | group_by(.)[] | select(length > 1) | .[0]] | join(" ")' "$f")
[ -z "$dups" ] || fail "a key is used twice in one menu: $dups"

dead=$(yq -r '[.. | select(tag == "!!map" and has("key")) | select((has("cmd") or has("submenu")) | not) | .key] | join(" ")' "$f")
[ -z "$dead" ] || fail "entries that do nothing: $dead"

unsorted=$(yq -r '[.. | select(tag == "!!map" and (has("menu") or has("submenu"))) | (.menu // .submenu) | select(map(has("submenu") | to_string) | join(",") | test("true.*false")) | .[0].key] | join(" ")' "$f")
[ -z "$unsorted" ] || fail "a submenu comes before a single key in the menu starting at: $unsorted"

bare=$(yq -r '[.. | select(tag == "!!map" and has("key") and has("desc")) | select(.desc | test("^(<span[^>]*>)?[\x{F000}-\x{FFFFF}]") | not) | .key] | join(" ")' "$f")
[ -z "$bare" ] || fail "entries with no symbol before the label: $bare"

nosub=$(yq -r '[.. | select(tag == "!!map" and has("submenu")) | select(.submenu | map(.key) | contains(["-"]) | not) | .key] | join(" ")' "$f")
[ -z "$nosub" ] || fail "submenus with no - to go back up: $nosub"

per=$(yq '.rows_per_column' "$f")
top=$(yq '.menu | length' "$f")
[ "$top" -le $((per * 3)) ] || fail "the top level is $top entries, more than three columns of $per"

exit $bad

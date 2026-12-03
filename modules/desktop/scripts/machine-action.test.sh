#!/usr/bin/env bash
# machine-action: the list round-trips from the file, run goes through the transient unit with the
# wrapper's notice, and an unknown id fails with a word
s="$(cd "$(dirname "$0")" && pwd)/machine-action"
list="$(cd "$(dirname "$0")/.." && pwd)/machine-actions.json"
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
export FICCIONES_MACHINE_ACTIONS="$list" FICCIONES_REPO="$t" SYSTEMD_RUN="$t/systemd-run" PATH="$t/bin:$PATH"
mkdir "$t/bin"
# stands in for systemd-run: drops its own flags, runs the rest
# shellcheck disable=SC2016 # the stub's own code
printf '#!/bin/sh\necho "$@" >%s/args\nfor a; do shift; case $a in --*) ;; *) set -- "$a" "$@"; break ;; esac; done\nexec "$@"\n' "$t" >"$t/systemd-run"
printf '#!/bin/sh\necho "$@" >>%s/notice\n' "$t" >"$t/bin/notify-send"
chmod +x "$t/systemd-run" "$t/bin/notify-send"

bad=0
check() { [ "$2" = "$3" ] || {
	printf 'FAIL %s\n--- want\n%s\n--- got\n%s\n' "$1" "$2" "$3"
	bad=1
}; }

check "list keeps every id, in order" "$(jq -r '.[].id' "$list")" "$("$s" list | jq -r .id)"
check "list says id, label, does only" '["does","id","label"]' "$("$s" list | head -n 1 | jq -c 'keys')"
check "every action in the list has a unique id and an argv to run" "true" "$(jq '(map(.id) | length == (unique | length)) and all(.[]; (.argv | type) == "array" and (.argv | length) > 0 and all(.argv[]; type == "string"))' "$list")"

# a list of one action that prints, to run for real
echo '[{"id":"say","label":"say hi","does":"x","argv":["echo","hi there"]},{"id":"bad","label":"fails","does":"x","argv":["false"]}]' >"$t/one.json"
export FICCIONES_MACHINE_ACTIONS="$t/one.json"
check "run streams the output" "hi there" "$("$s" run say)"
check "run notices ok with the output" "-a machine say hi: ok hi there" "$(cat "$t/notice")"
check "run is from the repo, in a transient unit" "yes" "$(grep -q -- "--user --pipe --wait --collect --quiet --working-directory=$t bash" "$t/args" && echo yes)"
"$s" run bad >/dev/null
check "a failing action is noticed too" "2" "$(grep -c . "$t/notice")"
check "the failed notice" "-a machine fails: failed " "$(tail -n 1 "$t/notice")"

out=$("$s" run nope 2>&1)
rc=$?
check "unknown id exits 2" "2" "$rc"
check "unknown id says so and names the known ones" "machine-action: no action 'nope'; known: say bad" "$out"

[ "$bad" = 0 ] && echo "machine-action: ok"
exit "$bad"

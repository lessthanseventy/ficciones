#!/usr/bin/env bash
# funes-telegram-poll.sh: hands each Telegram line to babylon, away or here (a line he sends while
# marked here still reaches Funes; flush gates itself on away); recv consumes them, so they are
# kept in the state directory too. Needs funes-telegram and babylon on PATH.
set -euo pipefail
state=${FUNES_POLL_STATE:?}
funes-telegram flush
replies=$(funes-telegram recv)
[ -n "$replies" ] || exit 0
mkdir -p "$state"
printf '%s\n' "$replies" >>"$state/replies"
# one reply babylon refuses (no such ask, no orchestrator, empty) must not drop the rest: recv
# has consumed them all, so each is tried and the poll fails after, its line kept in replies.
failed=0
while IFS=$'\t' read -r key text; do
	babylon telegram "$key" "$text" || failed=1
done <<<"$replies"
exit "$failed"

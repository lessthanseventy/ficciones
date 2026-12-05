#!/usr/bin/env bash
# funes-telegram-poll.sh: while he is away, hands each Telegram reply to babylon; recv consumes
# them, so they are kept in the state directory too. Needs funes-telegram and babylon on PATH.
set -euo pipefail
state=${FUNES_POLL_STATE:?}
[ "$(funes-telegram away status)" = away ] || exit 0
funes-telegram flush
replies=$(funes-telegram recv)
[ -n "$replies" ] || exit 0
mkdir -p "$state"
printf '%s\n' "$replies" >>"$state/replies"
while IFS=$'\t' read -r key text; do
	babylon telegram "$key" "$text"
done <<<"$replies"

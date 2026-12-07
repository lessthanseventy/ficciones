#!/usr/bin/env bash
# funes-telegram: the only way Funes reaches the human outside the shell. Send-only plus the
# replies of one paired chat; it touches nothing on the machine but its own state directory.
#   away on|off|status   the human's word that he is out (off by default; send refuses when off)
#   pair                 store the chat of the latest message to the bot (once; he messages it first)
#   send KEY TEXT        one message per KEY, at most $FUNES_TELEGRAM_CAP an hour; the rest queue
#   reply TEXT           a plain answer, no KEY, within 30 minutes of his last line (not away-gated, not capped)
#   flush                send the queue as one digest once the hour has room (the poller runs it)
#   recv                 print the paired chat's new messages, one per line: KEY, a tab, the words
#                        (KEY is the thing a reply answers, when he used Telegram's reply on a message)
set -euo pipefail

state="${FUNES_TELEGRAM_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/funes-telegram}"
token_file="${FUNES_TELEGRAM_TOKEN_FILE:-${XDG_RUNTIME_DIR:-/run/user/$UID}/agenix/telegram-bot-token}"
api="${FUNES_TELEGRAM_API:-https://api.telegram.org}"
cap="${FUNES_TELEGRAM_CAP:-3}"
mkdir -p "$state"
touch "$state/sent" "$state/queue"

die() {
	echo "funes-telegram: $*" >&2
	exit 1
}

# The URL, token in it, goes to curl on stdin: not on a command line any process listing can read.
call() {
	local method=$1
	shift
	[ -r "$token_file" ] || die "no bot token at $token_file"
	printf 'url = "%s/bot%s/%s"\n' "$api" "$(cat "$token_file")" "$method" | curl -sS --max-time 20 --config - "$@"
}

chat() {
	[ -s "$state/chat" ] || die "not paired: he messages the bot, then run: funes-telegram pair"
	cat "$state/chat"
}

# What he sent before now is not a reply: recv starts after it.
skip_old() {
	local last
	last=$(call getUpdates | jq -r '[.result[].update_id] | max // empty')
	[ -z "$last" ] || echo "$((last + 1))" >"$state/offset"
}

# True when fewer than $cap messages went in the last hour (a digest counts once, its keys at 0).
has_room() {
	[ "$(awk -F'\t' -v t="$(($(date +%s) - 3600))" '$1 > t' "$state/sent" | wc -l)" -lt "$cap" ]
}

# $1 is the message. Marks every queued key sent at 0 (so it is not sent again and does not count),
# empties the queue, and records the message itself under $2 at the current time.
deliver() {
	call sendMessage --data-urlencode "chat_id=$(chat)" --data-urlencode "text=$1" | jq -e .ok >/dev/null ||
		die "Telegram refused the message"
	printf '%s\t%s\n' "$(date +%s)" "$2" >>"$state/sent"
	cut -f1 "$state/queue" | while read -r k; do printf '0\t%s\n' "$k"; done >>"$state/sent"
	: >"$state/queue"
}

case "${1:-}" in
away)
	case "${2:-status}" in
	on)
		[ ! -s "$state/chat" ] || skip_old
		: >"$state/away"
		;;
	off) rm -f "$state/away" ;;
	status) ;;
	*) die "away on|off|status" ;;
	esac
	if [ -e "$state/away" ]; then echo away; else echo here; fi
	;;
pair)
	[ ! -s "$state/chat" ] || die "already paired (rm $state/chat to pair again)"
	last=$(call getUpdates | jq -c '[.result[].message | select(. != null)] | last // empty')
	[ -n "$last" ] || die "no message to the bot yet"
	jq -r .chat.id <<<"$last" >"$state/chat"
	skip_old
	jq -r '"paired with " + ([.chat.first_name, .chat.last_name] | map(select(. != null)) | join(" ")) + (if .chat.username then " (@" + .chat.username + ")" else "" end) + ": ask him whether that is him"' <<<"$last"
	;;
send)
	key="${2:?send KEY TEXT}"
	text="${3:?send KEY TEXT}"
	[ -e "$state/away" ] || {
		echo "not sent: he is here"
		exit 0
	}
	if cut -f2 "$state/sent" | grep -qxF -- "$key"; then
		echo "already sent: $key"
		exit 0
	fi
	chat >/dev/null
	if ! has_room; then
		if ! cut -f1 "$state/queue" | grep -qxF -- "$key"; then
			printf '%s\t%s\n' "$key" "${text//$'\n'/ }" >>"$state/queue"
		fi
		echo "queued: over $cap an hour"
		exit 0
	fi
	# a queued note for this very key goes as the message, not again under the digest
	awk -F'\t' -v k="$key" '$1 != k' "$state/queue" >"$state/queue.new"
	mv "$state/queue.new" "$state/queue"
	message="[$key] $text"
	if [ -s "$state/queue" ]; then
		message+=$'\n\nAlso waiting:\n'"$(awk -F'\t' '{print "- [" $1 "] " $2}' "$state/queue")"
	fi
	deliver "$message" "$key"
	echo "sent: $key"
	;;
flush)
	[ -e "$state/away" ] && [ -s "$state/queue" ] && has_room || exit 0
	deliver "Waiting on you:"$'\n'"$(awk -F'\t' '{print "- [" $1 "] " $2}' "$state/queue")" "digest-$(date +%s)"
	echo "flushed"
	;;
recv)
	id=$(chat)
	offset=0
	[ ! -s "$state/offset" ] || offset=$(cat "$state/offset")
	updates=$(call getUpdates --data-urlencode "offset=$offset")
	jq -e .ok <<<"$updates" >/dev/null || die "Telegram refused the read"
	last=$(jq -r '[.result[].update_id] | max // empty' <<<"$updates")
	[ -z "$last" ] || echo "$((last + 1))" >"$state/offset"
	lines=$(jq -r --arg id "$id" '.result[].message | select(. != null and .chat.id == ($id | tonumber) and .text != null)
		| ((.reply_to_message.text // "") | capture("^\\[(?<k>[^\\]]+)\\]").k // "?") + "\t" + (.text | gsub("[\n\t]"; " "))' <<<"$updates")
	[ -z "$lines" ] || {
		date +%s >"$state/last_heard"
		printf '%s\n' "$lines"
	}
	;;
reply)
	text="${2:?reply TEXT}"
	heard=0
	[ ! -s "$state/last_heard" ] || heard=$(cat "$state/last_heard")
	if [ "$(($(date +%s) - heard))" -gt 1800 ]; then
		echo "not sent: he hasn't written in 30 minutes; use send KEY"
		exit 0
	fi
	call sendMessage --data-urlencode "chat_id=$(chat)" --data-urlencode "text=$text" | jq -e .ok >/dev/null ||
		die "Telegram refused the message"
	echo "sent"
	;;
*)
	die "away|pair|send|reply|flush|recv"
	;;
esac

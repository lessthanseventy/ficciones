#!/usr/bin/env bash
# funes-telegram: the only way Funes reaches the human outside the shell. Send-only plus the
# replies of one paired chat; it touches nothing on the machine but its own state directory.
#   away on|off|status   the human's word that he is out (off by default; send refuses when off)
#   pair                 store the chat of the latest message to the bot (once; he messages it first)
#   send KEY TEXT        one message per KEY, at most $FUNES_TELEGRAM_CAP an hour; the rest queue
#                        and go as one digest with the next message that is allowed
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

case "${1:-}" in
away)
	case "${2:-status}" in
	on) : >"$state/away" ;;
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
	id=$(chat)
	now=$(date +%s)
	recent=$(awk -F'\t' -v t="$((now - 3600))" '$1 > t' "$state/sent" | wc -l)
	if [ "$recent" -ge "$cap" ]; then
		if ! cut -f1 "$state/queue" | grep -qxF -- "$key"; then
			printf '%s\t%s\n' "$key" "${text//$'\n'/ }" >>"$state/queue"
		fi
		echo "queued: over $cap an hour"
		exit 0
	fi
	# a queued note for this very key goes as the message, not again under the digest
	grep -vF -- "$key"$'\t' "$state/queue" >"$state/queue.new" || true
	mv "$state/queue.new" "$state/queue"
	message="[$key] $text"
	if [ -s "$state/queue" ]; then
		message+=$'\n\nAlso waiting:\n'"$(awk -F'\t' '{print "- [" $1 "] " $2}' "$state/queue")"
	fi
	call sendMessage --data-urlencode "chat_id=$id" --data-urlencode "text=$message" | jq -e .ok >/dev/null ||
		die "Telegram refused the message"
	printf '%s\t%s\n' "$now" "$key" >>"$state/sent"
	# the digest's keys are not sent again, and the digest counts once, as one message
	cut -f1 "$state/queue" | while read -r k; do printf '0\t%s\n' "$k"; done >>"$state/sent"
	: >"$state/queue"
	echo "sent: $key"
	;;
recv)
	id=$(chat)
	offset=0
	[ ! -s "$state/offset" ] || offset=$(cat "$state/offset")
	updates=$(call getUpdates --data-urlencode "offset=$offset")
	jq -e .ok <<<"$updates" >/dev/null || die "Telegram refused the read"
	last=$(jq -r '[.result[].update_id] | max // empty' <<<"$updates")
	[ -z "$last" ] || echo "$((last + 1))" >"$state/offset"
	jq -r --arg id "$id" '.result[].message | select(. != null and .chat.id == ($id | tonumber) and .text != null)
		| ((.reply_to_message.text // "") | capture("^\\[(?<k>[^\\]]+)\\]").k // "?") + "\t" + (.text | gsub("\n"; " "))' <<<"$updates"
	;;
*)
	die "away|pair|send|recv"
	;;
esac

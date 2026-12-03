#!/usr/bin/env bash
# funes-telegram.sh: sends only while away, once per key, at most the cap an hour (the rest ride
# in one digest that counts once), keeps the token off curl's arguments, and reads only the paired
# chat, each reply with the key it answers. curl is a stub that logs its call.
script="$(cd "$(dirname "$0")" && pwd)/funes-telegram.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin"
cat >"$work/bin/curl" <<'STUB'
#!/usr/bin/env bash
cfg=$(cat)
echo "args: $*" >>"$FAKE_LOG"
echo "url: $cfg" >>"$FAKE_LOG"
case "$cfg" in
*getUpdates*) cat "$FAKE_UPDATES" ;;
*) echo '{"ok":true}' ;;
esac
STUB
chmod +x "$work/bin/curl"
export PATH="$work/bin:$PATH" FAKE_LOG="$work/log" FAKE_UPDATES="$work/updates"
export FUNES_TELEGRAM_STATE="$work/state" FUNES_TELEGRAM_TOKEN_FILE="$work/token" FUNES_TELEGRAM_CAP=2
echo 123:tok >"$work/token"
: >"$work/log"
bad=0
check() {
	if "$@"; then echo "ok    $*"; else
		echo "WRONG $*"
		bad=1
	fi
}
sends() { grep -c 'sendMessage"$' "$work/log" || true; }
ft() { bash "$script" "$@"; }

echo '{"ok":true,"result":[{"update_id":5,"message":{"chat":{"id":77,"first_name":"Ann","username":"ann"},"text":"hi"}}]}' >"$work/updates"
check test "$(ft away status)" = here
check test "$(ft send a one)" = "not sent: he is here"
check test "$(sends)" = 0
check test "$(ft away on)" = away
check test "$(ft send a one 2>&1)" = "funes-telegram: not paired: he messages the bot, then run: funes-telegram pair"
check test "$(ft pair)" = "paired with Ann (@ann): ask him whether that is him"
check test "$(ft send a one)" = "sent: a"
check test "$(ft send a one)" = "already sent: a"
check test "$(ft send b two)" = "sent: b"
check test "$(ft send c three)" = "queued: over 2 an hour"
check test "$(ft send c three)" = "queued: over 2 an hour"
check test "$(sends)" = 2
check grep -q "chat_id=77" "$work/log"
check grep -q "text=\[a\] one" "$work/log"
check test "$(wc -l <"$work/state/queue")" = 1
check test "$(grep -c 123:tok <<<"$(grep '^args:' "$work/log")")" = 0

# the window frees: the queued key goes as the message, once, and the digest does not eat the cap
: >"$work/state/sent"
check test "$(ft send c three)" = "sent: c"
check test "$(grep -c "Also waiting" "$work/log")" = 0
check test ! -s "$work/state/queue"
ft send x ex >/dev/null
ft send y why >/dev/null
check test "$(ft send z zed)" = "queued: over 2 an hour"
: >"$work/state/sent"
ft send w dub >/dev/null
check grep -q "Also waiting" "$work/log"
check test "$(awk -F'\t' '$1 > 0' "$work/state/sent" | wc -l)" = 1
check test "$(ft send z zed)" = "already sent: z"

echo '{"ok":true,"result":[{"update_id":8,"message":{"chat":{"id":77},"text":"yes do it","reply_to_message":{"text":"[ask-232] it waits"}}},{"update_id":9,"message":{"chat":{"id":99},"text":"stranger"}},{"update_id":10,"message":{"chat":{"id":77},"text":"and later"}}]}' >"$work/updates"
check test "$(ft recv)" = "$(printf 'ask-232\tyes do it\n?\tand later')"
check test "$(cat "$work/state/offset")" = 11
check test "$(ft away off)" = here
exit $bad

#!/usr/bin/env bash
# funes-telegram.sh: sends only while away, once per key, at most the cap an hour (the rest ride
# in one digest), and reads only the paired chat. curl is a stub that logs its call.
script="$(cd "$(dirname "$0")" && pwd)/funes-telegram.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin"
cat >"$work/bin/curl" <<'STUB'
#!/usr/bin/env bash
echo "$*" >>"$FAKE_LOG"
case "${*: -1}" in
*getUpdates) cat "$FAKE_UPDATES" ;;
*) echo '{"ok":true}' ;;
esac
STUB
chmod +x "$work/bin/curl"
export PATH="$work/bin:$PATH" FAKE_LOG="$work/log" FAKE_UPDATES="$work/updates"
export FUNES_TELEGRAM_STATE="$work/state" FUNES_TELEGRAM_TOKEN_FILE="$work/token" FUNES_TELEGRAM_CAP=2
echo 123:tok >"$work/token"
bad=0
check() {
	if "$@"; then echo "ok    $*"; else
		echo "WRONG $*"
		bad=1
	fi
}
: >"$work/log"
sends() { grep -c sendMessage "$work/log" || true; }
ft() { bash "$script" "$@"; }

echo '{"ok":true,"result":[{"update_id":5,"message":{"chat":{"id":77},"text":"hi"}}]}' >"$work/updates"
check test "$(ft away status)" = here
check test "$(ft send a one)" = "not sent: he is here"
check test "$(sends)" = 0
check test "$(ft away on)" = away
check test "$(ft send a one 2>&1)" = "funes-telegram: not paired: he messages the bot, then run: funes-telegram pair"
check test "$(ft pair)" = paired
check test "$(ft send a one)" = "sent: a"
check test "$(ft send a one)" = "already sent: a"
check test "$(ft send b two)" = "sent: b"
check test "$(ft send c three)" = "queued: over 2 an hour"
check test "$(ft send c three)" = "queued: over 2 an hour"
check test "$(sends)" = 2
check grep -q "chat_id=77" "$work/log"
check test "$(wc -l <"$work/state/queue")" = 1

: >"$work/state/sent"
check test "$(ft send d four)" = "sent: d"
check grep -q "Also waiting" "$work/log"
check test ! -s "$work/state/queue"
check test "$(ft send c three)" = "already sent: c"

echo '{"ok":true,"result":[{"update_id":8,"message":{"chat":{"id":77},"text":"yes do it"}},{"update_id":9,"message":{"chat":{"id":99},"text":"stranger"}}]}' >"$work/updates"
check test "$(ft recv)" = "yes do it"
check test "$(cat "$work/state/offset")" = 10
check test "$(ft away off)" = here
exit $bad

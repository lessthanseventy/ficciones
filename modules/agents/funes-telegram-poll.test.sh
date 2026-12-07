#!/usr/bin/env bash
# funes-telegram-poll.sh: each line goes to `babylon telegram KEY TEXT`, away or here, and nothing is
# typed into a tmux pane; only flush is left to away, and it gates itself. funes-telegram, babylon and tmux are stubs that log.
script="$(cd "$(dirname "$0")" && pwd)/funes-telegram-poll.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin"
for t in babylon tmux; do
	cat >"$work/bin/$t" <<STUB
#!/usr/bin/env bash
printf '%s' $t >>"\$FAKE_LOG"
printf ' [%s]' "\$@" >>"\$FAKE_LOG"
echo >>"\$FAKE_LOG"
[ "\${2:-}" != "\${FAKE_REFUSE:-none}" ]
STUB
done
cat >"$work/bin/funes-telegram" <<'STUB'
#!/usr/bin/env bash
case "$1" in
away) cat "$FAKE_AWAY" ;;
recv) cat "$FAKE_REPLIES" ;;
esac
STUB
chmod +x "$work"/bin/*
export PATH="$work/bin:$PATH" FAKE_LOG="$work/log" FUNES_POLL_STATE="$work/state"
export FAKE_AWAY="$work/away" FAKE_REPLIES="$work/replies"
: >"$work/log"
bad=0
check() {
	if "$@"; then echo "ok    $*"; else
		echo "WRONG $*"
		bad=1
	fi
}
printf 'ask-12\tyes\n?\tand later\n' >"$work/replies"

echo here >"$work/away"
bash "$script"
check grep -qF "babylon [telegram] [ask-12] [yes]" "$work/log"
check grep -qF "babylon [telegram] [?] [and later]" "$work/log"
rm -rf "$work/state"
: >"$work/log"

echo away >"$work/away"
bash "$script"
check grep -qF "babylon [telegram] [ask-12] [yes]" "$work/log"
check grep -qF "babylon [telegram] [?] [and later]" "$work/log"
check test "$(grep -c tmux "$work/log")" = 0
check test "$(wc -l <"$work/state/replies")" = 2

# babylon refuses the first reply: the second is still handed over, and the poll fails
: >"$work/log"
FAKE_REFUSE=ask-12 bash "$script" && rc=0 || rc=$?
check test "$rc" != 0
check grep -qF "babylon [telegram] [?] [and later]" "$work/log"
exit $bad

#!/usr/bin/env bash
# The statusline box fits the pane: unchanged at a full width, and at a narrow one every line is
# within the width, ends in the border, and no segment is split.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/home/.claude" "$tmp/run" "$tmp/cfg"
esc=$'\033'

cat >"$tmp/cpl" <<EOF
#!/usr/bin/env bash
cat >/dev/null
printf '%s\n' '${esc}[0m${esc}[48;2;13;13;13m${esc}[38;2;185;138;255m ~/projects/ficciones ${esc}[0m${esc}[48;2;13;13;13m${esc}[38;2;13;13;13m${esc}[48;2;13;13;13m${esc}[38;2;240;111;182m ⎇ Opus 5.5 ${esc}[0m${esc}[38;2;13;13;13m${esc}[0m'
printf '%s\n' '${esc}[0m${esc}[48;2;13;13;13m${esc}[38;2;51;255;0m ◔ 12% ${esc}[0m${esc}[48;2;13;13;13m${esc}[38;2;51;255;0m ◱ 30% ${esc}[0m${esc}[48;2;13;13;13m${esc}[38;2;51;255;0m ◑ 41% ${esc}[0m${esc}[38;2;13;13;13m${esc}[0m'
EOF
# shellcheck disable=SC2016
cat >"$tmp/bin/tmux" <<'EOF2'
#!/usr/bin/env bash
case "$1" in
display) case "$*" in *session_name*) echo "${STUB_SESSION:-work}" ;; *) echo "$STUB_WIDTH" ;; esac ;;
set) echo "$*" >>"$STUB_LOG" ;;
esac
EOF2
# the process the statusline runs under: no window of its own, or the one in STUB_ARGS
cat >"$tmp/bin/ps" <<'EOF2'
#!/usr/bin/env bash
case "$2" in ppid=) echo 4242 ;; args=) echo "${STUB_ARGS:-}" ;; esac
EOF2
chmod +x "$tmp/cpl" "$tmp/bin/tmux" "$tmp/bin/ps"
mkdir -p "$tmp/run/sessions"
echo '{"limits":[{"kind":"weekly_scoped","scope":{"model":{"display_name":"Fable"}},"percent":7}]}' >"$tmp/run/claude-usage.json"

boxed='{"session_id":"s1","model":{"display_name":"Opus 5.5"},"effort":{"level":"medium"},"context_window":{"used_percentage":12}}'
render() {
	printf '%s\n' "${INPUT:-$boxed}" |
		env -i PATH="$tmp/bin:$PATH" HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/run" XDG_CONFIG_HOME="$tmp/cfg" STUB_LOG="$tmp/tmux.log" \
			LANG=en_US.UTF-8 CLAUDE_POWERLINE="$tmp/cpl" "$@" bash "$here/statusline-box.sh" | sed "s/${esc}\[[0-9;?]*[a-zA-Z]//g"
}

bad=0
fail() {
	echo "WRONG  $*"
	bad=1
}

unlimited=$(render)
wide=$(render TMUX_PANE=%1 STUB_WIDTH=120)
[ "$wide" = "$unlimited" ] || fail "120 columns differs from no limit"
[ "$(printf '%s\n' "$wide" | wc -l)" = 4 ] || fail "120 columns is not a two-line box"

narrow=$(render TMUX_PANE=%1 STUB_WIDTH=45)
while IFS= read -r l; do
	[ "${#l}" -le 45 ] || fail "wider than 45: $l"
	case "$l" in *│ | *╮ | *╯) ;; *) fail "no right border: $l" ;; esac
done <<<"$narrow"
for seg in /projects/ficciones '⎇ Opus 5.5' '◆ medium' '󰧑  ctx 12%' '⏱  5h 30%' '▦  wk 41%' '✦  fable 7%'; do
	grep -qF -- "$seg" <<<"$narrow" || fail "segment split or missing: $seg"
done
[ "$(printf '%s\n' "$narrow" | wc -l)" -gt 4 ] || fail "45 columns did not wrap"

# wrapped usage line: ctx/5h in the left column, wk/fable right-aligned in the right one
line_of() { grep -F -- "$1" <<<"$2" | head -1; }
sed -e "s/ ◱ 30% //" "$tmp/cpl" >"$tmp/cpl-no5h"
chmod +x "$tmp/cpl-no5h"
for variant in "$tmp/cpl" "$tmp/cpl-no5h"; do
	out=$(render TMUX_PANE=%1 STUB_WIDTH=45 CLAUDE_POWERLINE="$variant")
	wk=$(line_of '▦  wk' "$out")
	fable=$(line_of '✦  fable' "$out")
	[ -n "$wk" ] && [ -n "$fable" ] || fail "wk or fable line missing ($variant)"
	[ "${#wk}" = "${#fable}" ] || fail "fable line does not end under wk ($variant)"
	for row in "$wk" "$fable"; do
		case "$row" in *[!\ ]' │') ;; *) fail "row does not end at the box's right edge: $row ($variant)" ;; esac
	done
	case "$fable" in *' '✦*) ;; *) fail "fable is not set off to the right ($variant)" ;; esac
	first=$(sed -n 1p <<<"$out")
	last=$(tail -1 <<<"$out")
	case "$first" in ╭*╮) ;; *) fail "box not closed at top ($variant)" ;; esac
	case "$last" in ╰*╯) ;; *) fail "box not closed at bottom ($variant)" ;; esac
done

tiny=$(render TMUX_PANE=%1 STUB_WIDTH=14)
while IFS= read -r l; do
	[ "${#l}" -le 14 ] || fail "wider than 14: $l"
	case "$l" in *│ | *╮ | *╯) ;; *) fail "no right border at 14: $l" ;; esac
done <<<"$tiny"
grep -q '…' <<<"$tiny" || fail "an overlong segment was not cut with …"

# an orchestrator's session is one line of icons and numbers, nothing of a box or the fable share
used='{"session_id":"s2","model":{"display_name":"Opus 5.5"},"effort":{"level":"medium"},"context_window":{"used_percentage":12,"current_usage":{"input_tokens":200000}},"rate_limits":{"seven_day":{"used_percentage":52,"resets_at":'$(($(date +%s) + 2 * 86400 + 18 * 3600 + 600))'}}}'
: >"$tmp/tmux.log"
for name in orchestrator orchestrator-arena; do
	one=$(INPUT=$used render TMUX_PANE=%1 STUB_WIDTH=45 STUB_SESSION=$name)
	[ "$(printf '%s\n' "$one" | wc -l)" = 1 ] || fail "$name is not one line"
	for want in '✱ Opus 5.5' '◆ medium' '󰧑 12%' '▦ 52% 2d18h'; do
		grep -qF -- "$want" <<<"$one" || fail "$name misses $want: $one"
	done
	case "$one" in *fable* | *✦* | *─* | *│* | */projects/*) fail "$name keeps the box's parts: $one" ;; esac
done
[ "$(wc -l <"$tmp/run/sessions/s2.meter" 2>/dev/null)" = 1 ] || fail "the meter file is not written in an orchestrator's session"
grep -q '@arena_claude_ctx' "$tmp/tmux.log" || fail "arena's ctx option is not set in an orchestrator's session"
[ -s "$tmp/run/sessions/s1.meter" ] || fail "the meter file is not written in another session"

# the window is the one the session was started with: 200k of 633k less the 33k margin is a third
sized=$(INPUT=$used render TMUX_PANE=%1 STUB_WIDTH=45 STUB_SESSION=orchestrator-arena STUB_ARGS='claude --model x --settings {"autoCompactWindow":633000} hi')
grep -qF -- '󰧑 33%' <<<"$sized" || fail "ctx is not of the started window: $sized"

# a 200k model under a 633k budget compacts at 167k: 100k used is 60%
small='{"session_id":"s3","model":{"display_name":"Opus 5.5"},"effort":{"level":"medium"},"context_window":{"used_percentage":50,"context_window_size":200000,"current_usage":{"input_tokens":100000}}}'
capped=$(INPUT=$small render TMUX_PANE=%1 STUB_WIDTH=45 STUB_SESSION=orchestrator-arena STUB_ARGS='claude --settings {"autoCompactWindow":633000} hi')
grep -qF -- '󰧑 60%' <<<"$capped" || fail "ctx ignores the model's own window: $capped"

# a cell the status does not carry is not drawn
bare=$(INPUT='{"model":{"display_name":"Sonnet 5.5"},"effort":{"level":"low"}}' render TMUX_PANE=%1 STUB_WIDTH=45 STUB_SESSION=orchestrator)
[ "$bare" = '✱ Sonnet 5.5  ◆ low' ] || fail "absent cells are not left out: $bare"

[ "$bad" = 0 ] && echo "ok  statusline box fits the pane"
exit "$bad"

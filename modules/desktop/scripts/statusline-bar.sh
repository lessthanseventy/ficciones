#!/usr/bin/env bash
# Claude Code's status line outside arena: a bar of inverse-video fields (model, effort, path,
# branch), then a row of gauges. Coloured from the live theme, so a theme switch changes the
# next repaint. The icons are the ones the arena box and the starship prompt already use.

# string lengths count characters, and a percentage's decimal point is a dot, whatever the session's locale
export LC_ALL=C.UTF-8

THEME="${XDG_CONFIG_HOME:-$HOME/.config}/ficciones/theme"
# shellcheck source=/dev/null
[ -r "$THEME/palette.sh" ] && . "$THEME/palette.sh"
sgr() {
	local h="${2#\#}"
	printf '\033[%d;2;%d;%d;%dm' "$1" "0x${h:0:2}" "0x${h:2:2}" "0x${h:4:2}"
}
fg() { sgr 38 "$1"; }
# field BG FG TEXT
field() { printf '%s%s%s\033[0m' "$(sgr 48 "$1")" "$(fg "$2")" "$3"; }
INK=${PALETTE_INK:-0A0A0A}
AMBER=${PALETTE_AMBER:-FFB000}
EMBER=${PALETTE_EMBER:-FF720D}
CYAN=${PALETTE_CYAN:-33C7FF}
VIOLET=${PALETTE_VIOLET:-B98AFF}

PINK=${PALETTE_PINK:-F06FB6}
GREEN=${PALETTE_GREEN:-33FF00}
RED=${PALETTE_RED:-FF7575}
DIM=$(fg "${PALETTE_DIM:-BB9D53}")
TRACK=$(fg "${PALETTE_AMBERDIM:-7A5500}")
R=$'\033[0m'
# private-use glyphs as bytes, so the file survives an editor without the font
I_FOLDER=$'\xf3\xb0\x89\x8b'
I_BRANCH=$'\xf3\xb0\x98\xac'
I_CTX=$'\xf3\xb0\xa7\x91'
I_CLOCK=$'\xef\x80\x97'
I_WEEK=$'\xef\x81\xb3'

# clip TEXT MAX
clip() { if [ "${#1}" -gt "$2" ]; then printf '%s…' "${1:0:$(($2 - 1))}"; else printf '%s' "$1"; fi; }
# squeeze PATH MAX: the first component and as much of the tail as fits, the middle elided
squeeze() {
	local p=$1 head tail
	if [ "${#p}" -gt "$2" ] && [[ $p == */*/* ]]; then
		head=${p%%/*} tail=${p#*/}
		tail=${tail#*/}
		while [[ $tail == */* ]] && [ $((${#head} + ${#tail} + 3)) -gt "$2" ]; do tail=${tail#*/}; done
		p="$head/…/$tail"
	fi
	clip "$p" "$2"
}

input=$(cat)
# ctx counts to where Claude Code compacts (33k short of autoCompactWindow), not to the model's window
window=$(jq -r '.autoCompactWindow // empty' "$HOME/.claude/settings.json" 2>/dev/null)
IFS=$'\x1f' read -r model effort dir added removed ctx five five_left week week_left session < <(jq -r --arg w "$window" '
  def left: (tonumber? // 0) - now
    | if . <= 0 then ""
      elif . >= 86400 then "\(. / 86400 | floor)d\((. % 86400) / 3600 | floor)h"
      elif . >= 3600 then "\(. / 3600 | floor)h\((. % 3600) / 60 | floor)m"
      else "\(. / 60 | floor)m" end;
  .context_window as $c | ($c.current_usage // {}) as $u
  | (($u.input_tokens // 0) + ($u.cache_creation_input_tokens // 0) + ($u.cache_read_input_tokens // 0)) as $t
  | (($w | tonumber?) // null) as $win
  | (if $win then ([$win, $c.context_window_size] | map(select(. != null)) | min) - 33000 else null end) as $cap
  | [ (.model.display_name // "" | sub("^Claude "; "")), (.effort.level // ""), (.workspace.current_dir // .cwd // ""),
      (.cost.total_lines_added // 0), (.cost.total_lines_removed // 0),
      (if $cap and $t > 0 then $t * 100 / $cap else ($c.used_percentage // "") end),
      (.rate_limits.five_hour.used_percentage // ""), (.rate_limits.five_hour.resets_at // "" | left),
      (.rate_limits.seven_day.used_percentage // ""), (.rate_limits.seven_day.resets_at // "" | left),
      (.session_id // "") ]
  | map(tostring | gsub("[\n\t\u001f]"; " ")) | join("\u001f")' <<<"$input")

# a model family's own weekly limit (Fable's, beside the all-models one) is not in the input:
# it is read from the account's usage endpoint, at most every five minutes and behind the
# repaint; the touch is what keeps a failing read from being tried on every repaint
usage="${XDG_RUNTIME_DIR:-/tmp}/claude-usage.json"
if [ -n "$model" ] && [ -z "$(find "$usage" -mmin -5 2>/dev/null)" ]; then
	touch "$usage"
	(
		tok=$(jq -r '.claudeAiOauth.accessToken // empty' "$HOME/.claude/.credentials.json" 2>/dev/null)
		[ -n "$tok" ] && printf 'Authorization: Bearer %s\n' "$tok" | curl -sf -m 5 https://api.anthropic.com/api/oauth/usage \
			-H @- -H 'anthropic-beta: oauth-2025-04-20' -o "$usage.new" &&
			mv -f "$usage.new" "$usage"
	) </dev/null >/dev/null 2>&1 &
fi
scoped=$(jq -r '[.limits[]? | select(.kind == "weekly_scoped")][0] | select(.) | .percent' "$usage" 2>/dev/null)

# in kitty the second row and what the first leaves free are one picture, the gauges meters in
# it (statusline-kitty/kitty.sh). Inside tmux it goes through passthrough, which tmux drops for a
# pane out of view, so there it is drawn only in a showing pane with a kitty client
in_kitty() {
	[ -z "${TMUX:-}" ] && {
		[ -n "${KITTY_WINDOW_ID:-}" ]
		return
	}
	local s
	s=$(tmux display -p -t "${TMUX_PANE:-}" '#{window_active} #{session_name}' 2>/dev/null) || return 1
	[ "${s%% *}" = 1 ] || return 1
	tmux list-clients -t "=${s#* }" -F '#{client_termname}' 2>/dev/null | grep -qx xterm-kitty
}
KITTY=
TINT=${PALETTE_AMBERTINT2:-332800}
if [ -n "$model" ] && [ -r "$(dirname "$0")/statusline-kitty/kitty.sh" ] && in_kitty; then
	# shellcheck source=statusline-kitty/kitty.sh
	. "$(dirname "$0")/statusline-kitty/kitty.sh" && kitty_start "$session" && KITTY=1 TINT=$K_WALL
fi

top=
[ -n "$model" ] && top=$(field "$AMBER" "$INK" " ✱ $(clip "${model^^}" 24) ")
[ -n "$effort" ] && top+=$(field "$TINT" "$EMBER" " ◆ ${effort^^}")
tail=
git_at() { git -C "$dir" --no-optional-locks "$@" 2>/dev/null; }
if [ -n "$dir" ] && repo=$(git_at rev-parse --path-format=absolute --show-toplevel --absolute-git-dir --git-common-dir); then
	{
		read -r root
		read -r gitdir
		read -r common
	} <<<"$repo"
	# a linked worktree is named for the checkout it belongs to: its own folder repeats the branch
	linked=
	main=$root
	if [ "$gitdir" != "$common" ] && [ "${common##*/}" = .git ]; then
		linked=1
		main=${common%/.git}
	fi
	top+=$(field "$TINT" "$CYAN" " ${I_FOLDER} $(squeeze "${main##*/}${dir#"$root"}" 28) ")
	[ -n "$linked" ] && top+=$(field "$CYAN" "$INK" " WT ")
	read -r head oid ahead behind changed < <(git_at status --porcelain=v2 --branch | awk '
    $2 == "branch.head" { head = $3 } $2 == "branch.oid" { oid = substr($3, 1, 7) }
    $2 == "branch.ab" { ahead = $3 + 0; behind = -$4 }
    !/^#/ { changed++ }
    END { print head, oid, ahead + 0, behind + 0, changed + 0 }')
	# a rebase detaches HEAD: the branch it is moving is the one to name
	for f in "$gitdir"/rebase-merge/head-name "$gitdir"/rebase-apply/head-name; do
		[ -r "$f" ] && read -r head <"$f" && head=${head#refs/heads/}
	done
	if [ "$head" = "(detached)" ]; then
		top+=$(field "$EMBER" "$INK" " ${I_BRANCH} @${oid} ")
	else
		top+=$(field "$VIOLET" "$INK" " ${I_BRANCH} $(clip "$head" 24) ")
	fi
	state=
	if [ -d "$gitdir/rebase-merge" ] || [ -d "$gitdir/rebase-apply" ]; then
		state=REBASE
	elif [ -e "$gitdir/MERGE_HEAD" ]; then
		state=MERGE
	elif [ -e "$gitdir/CHERRY_PICK_HEAD" ]; then
		state=PICK
	elif [ -e "$gitdir/REVERT_HEAD" ]; then
		state=REVERT
	elif [ -e "$gitdir/BISECT_LOG" ]; then
		state=BISECT
	fi
	[ -n "$state" ] && top+=$(field "$RED" "$INK" " $state ")
	[ "${changed:-0}" != 0 ] && tail+=" $(fg "$PINK")Δ${changed}${R}"
	[ "${ahead:-0}" != 0 ] && tail+=" $(fg "$CYAN")↑${ahead}${R}"
	[ "${behind:-0}" != 0 ] && tail+=" $(fg "$CYAN")↓${behind}${R}"
elif [ -n "$dir" ]; then
	top+=$(field "$TINT" "$CYAN" " ${I_FOLDER} $(squeeze "${dir/#$HOME/\~}" 28) ")
fi

# gauge COLOUR ICON LABEL PCT [TIME-LEFT]: BARW cells of bar, the time left where TIMES is set;
# where DRAW is, a meter in the picture and no text
gauge() {
	[ -n "$4" ] || return 0
	local p n i hex level bar
	p=$(printf '%.0f' "$4")
	n=$(((p * BARW + 50) / 100))
	if [ "$p" -ge 80 ]; then
		hex=$RED
	elif [ "$p" -ge 50 ]; then
		hex=$AMBER
	else
		hex=$GREEN
	fi
	if [ -n "$DRAW" ]; then
		kitty_gauge "$3" "$p" "$1" "$hex" "${TIMES:+${5:-}}"
		return
	fi
	level=$(fg "$hex")
	bar=$level
	for ((i = 0; i < BARW; i++)); do
		[ "$i" -eq "$n" ] && bar+=$TRACK
		bar+=━
	done
	printf ' %s%s %-3s %s %s\033[1m%3d%%%s%s  ' "$(fg "$1")" "$2" "$3" "$bar" "$level" "$p" "$R" "${TIMES:+${5:+ $DIM$5$R}}"
}
gauges() {
	gauge "$CYAN" "$I_CTX" CTX "$ctx"
	gauge "$VIOLET" "$I_CLOCK" 5H "$five" "$five_left"
	gauge "$PINK" "$I_WEEK" WK "$week" "$week_left"
	# it ends with the week, so its time left would say the week's twice
	gauge "$AMBER" ✦ FAB "$scoped"
}
shopt -s extglob
# width TEXT: its columns, colours aside
width() {
	local plain=${1//$'\033['*([0-9;])m/}
	WIDTH=${#plain}
}

# a row too wide for the terminal loses, in turn: the lines changed, the times left, bar cells
limit=$((${K_COLS:-${COLUMNS:-84}} - 4))
DRAW=
for layout in "1 8" " 8" " 6" " 4"; do
	TIMES=${layout% *} BARW=${layout#* }
	row=$(gauges)
	row=${row%  }
	width "$row"
	[ "$WIDTH" -le "$limit" ] && break
done
roww=$WIDTH
lines=
[ "$added" != 0 ] && lines+=" $(fg "$GREEN")+${added}${R}"
[ "$removed" != 0 ] && lines+=" $(fg "$RED")-${removed}${R}"
if [ -n "$KITTY" ]; then
	# the meters are as wide in the picture as the text measured above; the second row is all
	# picture, so what else it held ends the first, on the picture's wall
	DRAW=1
	gauges
	wall=$(sgr 48 "$K_WALL")
	tail+=$lines
	top+="${tail:+$wall${tail//$R/$R$wall}}$wall $R"
	width "$top"
	K_OID=${oid:-} K_GIT=${state:-} K_LINES=$((added + removed)) K_AHEAD=${ahead:-0}
	kitty_scene "$WIDTH" "$(printf '%.0f' "${ctx:-0}")"
	top+=$ROOM1 row=$ROOM2
	kitty_flush
else
	width "$lines"
	if [ -n "$lines" ] && [ $((roww + WIDTH + 2)) -le "$limit" ]; then
		row+=${row:+  }$lines
	fi
	top+=$tail
fi
printf '%s\n' "$top"
[ -n "$row" ] && printf '%s\n' "$row"
exit 0

#!/usr/bin/env bash
# The status line bar over the git states a session meets, long names and the gauges: what each
# line says, colours stripped, and that none is wider than a terminal.
set -uo pipefail
# a line's length is counted in characters
export LC_ALL=C.UTF-8
here="$(cd "$(dirname "$0")" && pwd)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/home/.claude" "$tmp/cfg" "$tmp/run"
unset COLUMNS
esc=$'\033'
folder=$'\xf3\xb0\x89\x8b' branch=$'\xf3\xb0\x98\xac' ctx=$'\xf3\xb0\xa7\x91' clock=$'\xef\x80\x97' week=$'\xef\x81\xb3'
fail=0

g() { git -C "$1" -c user.name=t -c user.email=t@t -c commit.gpgsign=false "${@:2}" >/dev/null 2>&1; }
mk() {
	mkdir -p "$1"
	g "$1" init -b main
	echo one >"$1/f"
	g "$1" add f
	g "$1" commit -m one
}
# bar DIR [JSON merged over the input]
bar() {
	jq -n --arg d "$1" --argjson x "${2:-{\}}" '{model:{display_name:"Opus 5.5"},effort:{level:"high"},workspace:{current_dir:$d}} * $x' |
		env -i PATH="$PATH" HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/cfg" XDG_RUNTIME_DIR="$tmp/run" ${COLUMNS:+COLUMNS=$COLUMNS} \
			bash "$here/statusline-bar.sh" | sed "s/${esc}\[[0-9;]*m//g"
}
same() {
	if [ "$2" = "$3" ]; then echo "ok    $1"; else
		printf 'WRONG %s:\n  got  %s\n  want %s\n' "$1" "$2" "$3"
		fail=1
	fi
}
check() {
	same "$@"
	while IFS= read -r line; do
		[ "${#line}" -le 80 ] || {
			echo "WRONG $1: a line is over 80 columns: $line"
			fail=1
		}
	done <<<"$2"
}
lead=" ✱ OPUS 5.5  ◆ HIGH $folder"

mk "$tmp/clean"
check "a clean repo: model, effort, folder, branch" "$(bar "$tmp/clean")" "$lead clean  $branch main "

mk "$tmp/dirty"
echo two >>"$tmp/dirty/f"
touch "$tmp/dirty/a" "$tmp/dirty/b"
check "dirty: the count of changed and untracked paths" "$(bar "$tmp/dirty")" "$lead dirty  $branch main  Δ3"

mk "$tmp/upstream"
git clone -q "$tmp/upstream" "$tmp/diverged" 2>/dev/null
echo up >>"$tmp/upstream/f" && g "$tmp/upstream" commit -am up
for n in 1 2 3; do echo "$n" >>"$tmp/diverged/g" && g "$tmp/diverged" add g && g "$tmp/diverged" commit -m "$n"; done
g "$tmp/diverged" fetch
check "ahead and behind its upstream" "$(bar "$tmp/diverged")" "$lead diverged  $branch main  ↑3 ↓1"

mk "$tmp/detached"
g "$tmp/detached" checkout --detach
sha=$(git -C "$tmp/detached" rev-parse --short=7 HEAD)
check "a detached HEAD is named by its commit" "$(bar "$tmp/detached")" "$lead detached  $branch @$sha "

for kind in rebase merge; do
	mk "$tmp/$kind"
	g "$tmp/$kind" checkout -b topic
	echo topic >"$tmp/$kind/f" && g "$tmp/$kind" commit -am topic
	g "$tmp/$kind" checkout main
	echo main >"$tmp/$kind/f" && g "$tmp/$kind" commit -am main
done
g "$tmp/rebase" checkout topic
g "$tmp/rebase" rebase main
check "a stopped rebase names the branch it moves" "$(bar "$tmp/rebase")" "$lead rebase  $branch topic  REBASE  Δ1"
g "$tmp/merge" merge --no-ff topic
check "a merge with a conflict" "$(bar "$tmp/merge")" "$lead merge  $branch main  MERGE  Δ1"

mk "$tmp/wtmain"
wt="$tmp/wtmain/.worktrees/t1711-shell-structure-one-helper-for-the-repeat"
g "$tmp/wtmain" worktree add -b t1711-shell-structure-one-helper-for-the-repeat "$wt"
mkdir -p "$wt/lib/shell"
check "a linked worktree is named for its main checkout, and marked" "$(bar "$wt/lib/shell")" \
	"$lead wtmain/lib/shell  WT  $branch t1711-shell-structure-o… "

mk "$tmp/longbranch"
g "$tmp/longbranch" checkout -b feature/t1327-doing-board-polish-r-keeps-the-pick-at-the-top-of-the-column
check "a 70-character branch is clipped" "$(bar "$tmp/longbranch")" "$lead longbranch  $branch feature/t1327-doing-boa… "

mk "$tmp/deep"
mkdir -p "$tmp/deep/apps/web/lib/components/dashboard/widgets/charts/internal"
check "a deep path keeps its repo and its tail" "$(bar "$tmp/deep/apps/web/lib/components/dashboard/widgets/charts/internal")" \
	"$lead deep/…/charts/internal  $branch main "

far="$tmp/home/.cache/some/where/quite/a/long/way/down/the/tree"
mkdir -p "$far"
check "outside a repo: the path from home, its middle elided" "$(bar "$far")" "$lead ~/…/a/long/way/down/the/tree "

now=$(date +%s)
usage=$(jq -nc --argjson now "$now" '{context_window: {used_percentage: 55},
  rate_limits: {five_hour: {used_percentage: 63.4, resets_at: ($now + 7900)}, seven_day: {used_percentage: 91, resets_at: ($now + 91000)}},
  cost: {total_lines_added: 120, total_lines_removed: 7}}')
check "the gauges with their countdowns; the lines changed go where the row has no room" "$(bar "$tmp/clean" "$usage" | sed -n 2p)" \
	" $ctx CTX ━━━━━━━━  55%   $clock 5H  ━━━━━━━━  63% 2h11m   $week WK  ━━━━━━━━  91% 1d1h"
check "the lines added and removed end the gauge row" \
	"$(bar "$tmp/clean" '{"context_window":{"used_percentage":3},"cost":{"total_lines_added":12840,"total_lines_removed":977}}' | sed -n 2p)" \
	" $ctx CTX ━━━━━━━━   3%   +12840 -977"

echo '{"autoCompactWindow": 433000}' >"$tmp/home/.claude/settings.json"
check "ctx counts to the compaction point, not the model's window" \
	"$(bar "$tmp/clean" '{"context_window":{"context_window_size":1000000,"used_percentage":20,"current_usage":{"input_tokens":200000}}}' | sed -n 2p)" \
	" $ctx CTX ━━━━━━━━  50%"

echo '{"limits":[{"kind":"weekly_all","percent":91},{"kind":"weekly_scoped","scope":{"model":{"display_name":"Fable"}},"percent":18}]}' >"$tmp/run/claude-usage.json"
check "a model's own weekly limit is a fourth gauge; at 80 columns the times left and two cells of each bar make room for it" \
	"$(bar "$tmp/clean" "$usage" | sed -n 2p)" \
	" $ctx CTX ━━━━━━  55%   $clock 5H  ━━━━━━  63%   $week WK  ━━━━━━  91%   ✦ FAB ━━━━━━  18%"
same "a wide terminal keeps all of it" "$(COLUMNS=140 bar "$tmp/clean" "$usage" | sed -n 2p)" \
	" $ctx CTX ━━━━━━━━  55%   $clock 5H  ━━━━━━━━  63% 2h11m   $week WK  ━━━━━━━━  91% 1d1h   ✦ FAB ━━━━━━━━  18%   +120 -7"
rm "$tmp/run/claude-usage.json"

check "an empty input prints nothing" "$(printf '{}' | env -i PATH="$PATH" HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/run" bash "$here/statusline-bar.sh")" ""
exit $fail

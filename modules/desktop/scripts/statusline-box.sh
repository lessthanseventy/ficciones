#!/usr/bin/env bash
# Claude Code's statusline: claude-powerline's 2-line minimal render in a compact box, coloured
# from the LIVE theme (~/.config/ficciones/theme/palette.sh — a theme switch changes the next
# repaint), plus the background agents Claude's default statusline shows: Agent calls and
# background Bash tasks in this session's transcript with no task-notification yet.
# - line 2 (usage) is recoloured fg-only, live→chip→red by each segment's percentage
# - labels are sed'd in after claude-powerline's fixed segment icons (it has no label option)

CPL=${CLAUDE_POWERLINE:?the flake wrapper sets CLAUDE_POWERLINE}
THEME="${XDG_CONFIG_HOME:-$HOME/.config}/ficciones/theme"
[ -r "$THEME/palette.sh" ] && . "$THEME/palette.sh"
rgb() {
	local h="${1#\#}"
	printf '\033[38;2;%d;%d;%dm' "0x${h:0:2}" "0x${h:2:2}" "0x${h:4:2}"
}
BORDER=$(rgb "${PALETTE_AMBER:-FFB000}")
LIVE=$(rgb "${PALETTE_GREEN:-33FF00}")
WARM=$(rgb "${PALETTE_CHIP:-FFD000}")
HOT=$(rgb "${PALETTE_RED:-FF5555}")
PINK=$(rgb "${PALETTE_PINK:-E0218A}")
RESET=$'\033[0m'

input=$(cat)
# in a linked worktree the folder shown is the main checkout's: which worktree it is belongs to
# the changes pane
dir=$(printf '%s' "$input" | jq -r '.workspace.current_dir // empty' 2>/dev/null)
if [ -n "$dir" ] && top=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null); then
	common=$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
	if [ "${common##*/}" = .git ] && [ "$common" != "$top/.git" ]; then
		input=$(printf '%s' "$input" | jq -c --arg d "${common%/.git}${dir#"$top"}" '.workspace.current_dir = $d | .cwd = $d')
	fi
fi
raw=$(printf '%s' "$input" | "$CPL" 2>/dev/null |
	sed -e 's/◔/󰧑  ctx/g' -e 's/◱/⏱  5h/g' -e 's/◑/▦  wk/g')
mapfile -t L <<<"$raw"
# \001 marks where a segment starts: the box wraps only there
L[0]=$(printf '%s' "${L[0]}" | sed -E 's/((\x1b\[48;2;[0-9;]*m\x1b\[38;2;[0-9;]*m)+) /\x01\1 /g')

# ctx: trust Claude Code's own used_percentage (its compaction popup keys off this); claude-powerline
# recomputes from raw token counts and under-reads badly (60% shown at the ~90% popup)
# the context window's own field — the JSON carries three used_percentage keys (context,
# 5h limit, 7d limit) and a greedy sed took the last: ctx showed the weekly number
# and it is a share of the model's whole window: with `autoCompactWindow` (433k of a 1M window) the
# compaction comes at 40%, so ctx is the context's tokens over that budget when it is set.
# Claude Code compacts 33k short of the window (20k kept for the summary, 13k of margin), and its
# "N% until auto-compact" counts to there: so does this, or the two disagree by 8% at the end
# the window a session was started with (`claude --settings {"autoCompactWindow":N}`, as babylon
# starts its Claudes) is on its own command line, not in settings.json: the nearest ancestor that has it
started_with() {
	local pid=$$ args
	for _ in 1 2 3 4 5 6; do
		pid=$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')
		[[ "$pid" =~ ^[0-9]+$ ]] && [ "$pid" -gt 1 ] || return 0
		args=$(ps -o args= -p "$pid" 2>/dev/null)
		case "$args" in *'--settings {'*)
			sed -n 's/.*--settings \({[^ ]*}\).*/\1/p' <<<"$args" | jq -r '.autoCompactWindow // empty' 2>/dev/null
			return 0
			;;
		esac
	done
}
window=$(started_with)
[ -n "$window" ] || window=$(jq -r '.autoCompactWindow // empty' "$HOME/.claude/settings.json" 2>/dev/null)
# a model whose window is smaller than the budget compacts at its own window less the margin
used=$(printf '%s' "$input" | jq -r --arg w "$window" '
  .context_window as $c | ($c.current_usage // {}) as $u
  | (($u.input_tokens // 0) + ($u.cache_creation_input_tokens // 0) + ($u.cache_read_input_tokens // 0)) as $t
  | ((($w | tonumber?) // null) as $win | if $win then ([$win, $c.context_window_size] | map(select(. != null)) | min) - 33000 else null end) as $cap
  | if $cap and $t > 0 then $t * 100 / $cap else ($c.used_percentage // empty) end' 2>/dev/null)
if [ -n "$used" ] && [ "${#L[@]}" -ge 2 ]; then
	used=$(printf '%.0f' "$used")
	L[1]=$(printf '%s' "${L[1]}" | sed -E "s/(ctx[^%]*[^0-9])[0-9]+%/\1${used}%/")
fi
# arena's rail shows the same share: hooks are not told the window's size
if [ -n "$used" ] && [ -n "${TMUX_PANE:-}" ] && [ "$(tmux show -pqv -t "$TMUX_PANE" @arena_claude_ctx 2>/dev/null)" != "$used" ]; then
	tmux set -p -t "$TMUX_PANE" @arena_claude_ctx "$used" 2>/dev/null
fi

# the session's meter beside its record (arena's plugin), for the desktop's rows:
# a file of its own so the hook and the repaint never write over each other, written only on a change
id=$(printf '%s' "$input" | jq -r '.session_id // empty' 2>/dev/null)
meters="${XDG_RUNTIME_DIR:-/tmp}/sessions"
if [ -n "$used" ] && [ -d "$meters" ] && [[ "$id" =~ ^[A-Za-z0-9_-]+$ ]]; then
	meter=$(printf '%s' "$input" | jq -c --argjson ctx "$(printf '%.0f' "$used")" '{ctx: $ctx, model: (.model.display_name // null)}' 2>/dev/null)
	if [ -n "$meter" ] && [ "$meter" != "$(cat "$meters/$id.meter" 2>/dev/null)" ]; then
		printf '%s\n' "$meter" >"$meters/.$id.meter" && mv -f "$meters/.$id.meter" "$meters/$id.meter"
	fi
fi

# an orchestrator's drawer is narrow: one line of what it needs, each cell only when the status has it
session=
[ -n "${TMUX_PANE:-}" ] && session=$(tmux display -p -t "$TMUX_PANE" '#{session_name}' 2>/dev/null)
if [ "$session" = orchestrator ] || [[ "$session" == orchestrator-* ]]; then
	shade() { if [ "$1" -ge 80 ]; then printf '%s' "$HOT"; elif [ "$1" -ge 50 ]; then printf '%s' "$WARM"; else printf '%s' "$LIVE"; fi; }
	line=
	effort=$(printf '%s' "$input" | jq -r '.effort.level // empty' 2>/dev/null)
	[ -n "$used" ] && used=$(printf '%.0f' "$used")
	model=$(printf '%s' "$input" | jq -r '.model.display_name // empty' 2>/dev/null)
	[ -n "$model" ] && line="${PINK}✱ ${model}${RESET}"
	[ -n "$effort" ] && line="${line:+$line  }${WARM}◆ ${effort}${RESET}"
	[ -n "$used" ] && line="${line:+$line  }$(shade "$used")󰧑 ${used}%${RESET}"
	week=$(printf '%s' "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty' 2>/dev/null)
	if [ -n "$week" ]; then
		week=$(printf '%.0f' "$week")
		reset=$(printf '%s' "$input" | jq -r '(.rate_limits.seven_day.resets_at // empty) | tonumber? | . - now | if . <= 0 then empty elif . >= 86400 then "\(. / 86400 | floor)d\((. % 86400) / 3600 | floor)h" elif . >= 3600 then "\(. / 3600 | floor)h" else "\(. / 60 | floor)m" end' 2>/dev/null)
		line="${line:+$line  }$(shade "$week")▦ ${week}%${reset:+ $reset}${RESET}"
	fi
	printf '%s\n' "$line"
	exit 0
fi

# a model family's own weekly limit (Fable's, beside the all-models one) is not in the input:
# it is read from the account's usage endpoint, at most every five minutes and behind the
# repaint; the touch is what keeps a failing read from being tried on every repaint
usage="${XDG_RUNTIME_DIR:-/tmp}/claude-usage.json"
if [ -z "$(find "$usage" -mmin -5 2>/dev/null)" ]; then
	touch "$usage"
	(
		tok=$(jq -r '.claudeAiOauth.accessToken // empty' "$HOME/.claude/.credentials.json" 2>/dev/null)
		[ -n "$tok" ] && printf 'Authorization: Bearer %s\n' "$tok" | curl -sf -m 5 https://api.anthropic.com/api/oauth/usage \
			-H @- -H 'anthropic-beta: oauth-2025-04-20' -o "$usage.new" &&
			mv -f "$usage.new" "$usage"
	) </dev/null >/dev/null 2>&1 &
fi
scoped=$(jq -r '[.limits[]? | select(.kind == "weekly_scoped")][0] | select(.)
  | "\(.scope.model.display_name | ascii_downcase) \(.percent)%"' "$usage" 2>/dev/null)
if [ -n "$scoped" ] && [ "${#L[@]}" -ge 2 ]; then
	L[1]="${L[1]}  ✦  ${scoped}"
fi

effort=$(printf '%s' "$input" | jq -r '.effort.level // empty' 2>/dev/null)
if [ -n "$effort" ] && [ "${#L[@]}" -ge 1 ]; then
	L[0]="${L[0]}"$'\001'" ${WARM}◆ ${effort}${RESET}"
fi

# background agents: unanswered Agent / background-Bash tool uses in the transcript
transcript=$(printf '%s' "$input" | sed -n 's/.*"transcript_path":"\([^"]*\)".*/\1/p')
agents=0
if [ -r "$transcript" ]; then
	agents=$(tail -n 400 "$transcript" | python3 -c '
import sys, json, re
started, done = {}, set()
for line in sys.stdin:
    try: j = json.loads(line)
    except Exception: continue
    m = j.get("message") or {}
    c = m.get("content")
    if isinstance(c, list):
        for b in c:
            if not isinstance(b, dict): continue
            if b.get("type") == "tool_use":
                n, i = b.get("name"), b.get("input") or {}
                if n == "Agent" or (n == "Bash" and i.get("run_in_background")) or n == "Monitor":
                    started[b.get("id")] = n
            if b.get("type") == "text":
                for tid in re.findall(r"<tool-use-id>([^<]+)</tool-use-id>", b.get("text", "")): done.add(tid)
    elif isinstance(c, str):
        for tid in re.findall(r"<tool-use-id>([^<]+)</tool-use-id>", c): done.add(tid)
print(sum(1 for i in started if i not in done))
' 2>/dev/null || echo 0)
fi
if [ "${agents:-0}" -gt 0 ] && [ "${#L[@]}" -ge 1 ]; then
	L[0]="${L[0]}"$'\001'" ${PINK}⚑ ${agents} agent$([ "$agents" -ne 1 ] && echo s)${RESET}"
fi

if [ "${#L[@]}" -ge 2 ]; then
	L[1]=$(printf '%s' "${L[1]}" |
		sed -E 's/\x1b\[[0-9;?]*[a-zA-Z]//g' |
		awk -v live="$LIVE" -v warm="$WARM" -v hot="$HOT" '
        function pick(p) { if (p+0 >= 80) return hot; else if (p+0 >= 50) return warm; else return live }
        {
          gsub(/󰧑/, "\001󰧑"); gsub(/⏱/, "\001⏱"); gsub(/▦/, "\001▦"); gsub(/✦/, "\001✦");
          n = split($0, seg, "\001");
          out = seg[1];
          for (i = 2; i <= n; i++) {
            pct = 0;
            if (match(seg[i], /[0-9]+%/)) pct = substr(seg[i], RSTART, RLENGTH - 1) + 0;
            out = out "\001" pick(pct) seg[i] "\033[0m";
          }
          printf "%s", out;
        }')
fi

# the box is the pane's width: segments pack onto lines that fit, a segment wider than the pane is cut
width=
[ -n "${TMUX_PANE:-}" ] && width=$(tmux display -p -t "$TMUX_PANE" '#{pane_width}' 2>/dev/null)
[[ "$width" =~ ^[0-9]+$ ]] || width=0

printf '%s\n' "${L[@]}" | awk -v b="$BORDER" -v r="$RESET" -v inner=$((width > 4 ? width - 4 : 0)) '
  function vislen(s,   t) { t = s; gsub(/\033\[[0-9;?]*[a-zA-Z]/, "", t); return length(t) }
  function trail(s) { if (match(s, / +(\033\[[0-9;?]*[a-zA-Z])*$/)) { s = substr(s, RSTART); gsub(/[^ ]/, "", s); return length(s) } return 0 }
  function rtrim(s,   t) {
    if (!match(s, / +(\033\[[0-9;?]*[a-zA-Z])*$/)) return s
    t = substr(s, RSTART); gsub(/ /, "", t); return substr(s, 1, RSTART - 1) t
  }
  function cut(s, n,   o, v, c) {
    while (s != "" && v < n - 1) {
      if (match(s, /^\033\[[0-9;?]*[a-zA-Z]/)) { o = o substr(s, 1, RLENGTH); s = substr(s, RLENGTH + 1); continue }
      o = o substr(s, 1, 1); s = substr(s, 2); v++
    }
    return o "…\033[0m"
  }
  function emit(s,   w) { out[++m] = s; w = vislen(s); if (w > max) max = w }
  function emit2(l, rt_,   w) { out[++m] = l; rt[m] = rt_; w = vislen(l) + vislen(rt_) + (l != "" && rt_ != "" ? 2 : 0); if (w > max) max = w }
  {
    if (inner == 0 || vislen($0) <= inner) { line = $0; gsub(/\001/, "", line); emit(line); next }
    k = split($0, seg, "\001")
    if (NR == 2) {
      nl = 0; nr = 0; ok = 1
      for (i = 1; i <= k; i++) {
        t = seg[i]; gsub(/ /, "", t); if (vislen(t) == 0) continue
        if (seg[i] ~ /▦|✦/) rc[++nr] = rtrim(seg[i]); else lc[++nl] = rtrim(seg[i])
      }
      rows = nl > nr ? nl : nr
      for (j = 1; j <= rows; j++) if (vislen(lc[j]) + vislen(rc[j]) + (lc[j] != "" && rc[j] != "" ? 2 : 0) > inner) ok = 0
      if (ok) { for (j = 1; j <= rows; j++) emit2(lc[j], rc[j]); next }
    }
    cur = ""; curw = 0; curt = 0; carry = ""
    for (i = 1; i <= k; i++) {
      p = carry seg[i]; carry = ""
      t = p; gsub(/ /, "", t); if (vislen(t) == 0) { carry = p; continue }
      w = vislen(p); t = trail(p)
      if (w - t > inner) { p = cut(rtrim(p), inner); w = inner; t = 0 }
      if (cur == "") { cur = p; curw = w; curt = t }
      else if (curw + w - t <= inner) { cur = cur p; curw += w; curt = t }
      else { emit(rtrim(cur)); cur = p; curw = w; curt = t }
    }
    if (cur != "") emit(rtrim(cur))
  }
  END {
    bar = ""; for (i = 0; i < max + 2; i++) bar = bar "─"
    print b "╭" bar "╮" r
    for (n = 1; n <= m; n++) {
      pad = max - vislen(out[n]) - vislen(rt[n])
      sp = ""; for (i = 0; i < pad; i++) sp = sp " "
      print b "│" r " " out[n] sp rt[n] " " b "│" r
    }
    print b "╰" bar "╯" r
  }'

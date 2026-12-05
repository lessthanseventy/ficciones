#!/usr/bin/env bash
# session-sweep — removes the files of Claude sessions long gone: $XDG_RUNTIME_DIR/sessions/<id>.* (arena's
# and babylon's hooks write them and clean up only on a clean SessionEnd), the status line's scratch
# directory per session, and each session scratchpad under /tmp/claude-UID (tmpfs, so RAM). A session is long
# gone when nothing of it was touched for a day (a live one rewrites its files on every tool call and stop)
# and its record's pane is not in tmux any more.
set -u
run=${XDG_RUNTIME_DIR:-/tmp}
dir=$run/sessions
idle=${SESSION_SWEEP_IDLE_MIN:-1440}

touched() { [ -n "$(find "$@" -type f -mmin "-$idle" -print -quit 2>/dev/null)" ]; }

pane_live() { # id: its record names a pane tmux still has
	[ -e "$dir/$1.json" ] || return 1
	{ read -r pane && read -r sock; } < <(jq -r '.pane // "", .socket // ""' "$dir/$1.json" 2>/dev/null)
	[ -n "${pane:-}" ] && [ -n "${sock:-}" ] && tmux -S "$sock" display-message -p -t "$pane" '' >/dev/null 2>&1
}

[ -d "$dir" ] && for id in $(find "$dir" -maxdepth 1 -type f -printf '%f\n' | sed -En 's/^\.?([^.]+)\.(json|meter|tokens|checkpoint|nudged|lock)$/\1/p' | sort -u); do
	touched "$dir" -maxdepth 1 \( -name "$id.*" -o -name ".$id.*" \) && continue
	pane_live "$id" && continue
	(
		exec 9>"$dir/.$id.lock" && flock -w 2 9 2>/dev/null
		rm -f -- "$dir/$id".{json,meter,tokens,checkpoint,nudged} "$dir/.$id".lock
	)
	echo "removed session $id"
done

[ -d "$run/statusline-kitty" ] && for d in "$run"/statusline-kitty/*/; do
	[ -d "$d" ] || continue
	touched "$d" && continue
	rm -rf -- "$d" && echo "removed ${d%/}"
done

# Claude Code's per-session scratchpads (<tmp>/claude-UID/<project>/<session>/) live on tmpfs, so a dead
# session's checkout and builds there are RAM until reboot.
tmp=${SESSION_SWEEP_TMP:-/tmp/claude-$(id -u)}
for d in "$tmp"/-*/????????-????-????-????-????????????/; do
	[ -d "$d" ] || continue
	id=$(basename "$d")
	touched "$d" && continue
	[ -n "$(find "$d" -maxdepth 0 -mmin "-$idle")" ] && continue
	pane_live "$id" && continue
	chmod -R u+w -- "$d" 2>/dev/null
	rm -rf -- "$d" && echo "removed ${d%/}"
done
exit 0

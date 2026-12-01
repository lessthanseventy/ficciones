#!/usr/bin/env bash
# session-sweep — removes the files of Claude sessions long gone: $XDG_RUNTIME_DIR/sessions/<id>.* (arena's
# and babylon's hooks write them and clean up only on a clean SessionEnd) and the status line's scratch
# directory per session. A session is long gone when nothing of it was touched for a day (a live one
# rewrites its files on every tool call and stop) and its record's pane is not in tmux any more.
set -u
run=${XDG_RUNTIME_DIR:-/tmp}
dir=$run/sessions
idle=${SESSION_SWEEP_IDLE_MIN:-1440}

touched() { [ -n "$(find "$@" -type f -mmin "-$idle" -print -quit 2>/dev/null)" ]; }

[ -d "$dir" ] && for id in $(find "$dir" -maxdepth 1 -type f -printf '%f\n' | sed -En 's/^\.?([^.]+)\.(json|meter|tokens|checkpoint|nudged|lock)$/\1/p' | sort -u); do
	touched "$dir" -maxdepth 1 \( -name "$id.*" -o -name ".$id.*" \) && continue
	if [ -e "$dir/$id.json" ]; then
		{ read -r pane && read -r sock; } < <(jq -r '.pane // "", .socket // ""' "$dir/$id.json" 2>/dev/null)
		[ -n "${pane:-}" ] && [ -n "${sock:-}" ] && tmux -S "$sock" display-message -p -t "$pane" '' >/dev/null 2>&1 && continue
	fi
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
exit 0

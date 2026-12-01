#!/usr/bin/env bash
# tmux-sweep [DIR] — removes the sockets in the tmux socket dir that no server answers on.
# A live server's socket is kept; so is anything that is not a socket.
set -u
dir=${1:-${TMUX_TMPDIR:-/tmp}/tmux-$(id -u)}
for s in "$dir"/*; do
	[ -S "$s" ] || continue
	tmux -S "$s" list-sessions >/dev/null 2>&1 && continue
	rm -f -- "$s" && echo "removed $s"
done

#!/usr/bin/env bash
# tmux-sweep [DIR] — removes the sockets in the tmux socket dir that no server answers on.
# A live server's socket is kept; so is anything that is not a socket.
set -u
dir=${1:-${TMUX_TMPDIR:-/tmp}/tmux-$(id -u)}
for s in "$dir"/*; do
	[ -S "$s" ] || continue
	# only a refused connection is dead: any other failure (a newer tmux's protocol
	# mismatch with a running server, a permission error) may be a live server, so it stays
	err=$(tmux -S "$s" list-sessions 2>&1 >/dev/null) && continue
	case "$err" in
	"no server running on"*) rm -f -- "$s" && echo "removed $s" ;;
	*) echo "kept $s: $err" >&2 ;;
	esac
done

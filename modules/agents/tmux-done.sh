#!/usr/bin/env bash
# tmux-done NAME — ends the probe tmux server `tmux -L NAME` and removes its socket file.
# kill-server leaves the file when the server already died, and a dead file is never reused.
set -u
name=${1:-}
case "$name" in
'' | */* | default)
	echo "usage: tmux-done NAME (a probe's -L name; not default, no slashes)" >&2
	exit 2
	;;
esac
tmux -L "$name" kill-server 2>/dev/null
rm -f -- "${TMUX_TMPDIR:-/tmp}/tmux-$(id -u)/$name"

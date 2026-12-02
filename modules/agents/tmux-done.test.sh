#!/usr/bin/env bash
# tmux-done removes a probe server's socket whether the server is alive or already dead; tmux-sweep removes only dead sockets
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'tmux -L td-live kill-server 2>/dev/null; rm -rf "$tmp"' EXIT
mkdir "$tmp/bin"
ln -s "$here/tmux-done.sh" "$tmp/bin/tmux-done"
ln -s "$here/tmux-sweep.sh" "$tmp/bin/tmux-sweep"
export PATH="$tmp/bin:$PATH" TMUX_TMPDIR="$tmp"
unset TMUX
sock="$tmp/tmux-$(id -u)"
bad=0
is() {
	if [ "$2" = "$3" ]; then echo "ok    $1"; else
		echo "WRONG $1: got '$2', want '$3'"
		bad=1
	fi
}
there() { [ -S "$sock/$1" ] && echo yes || echo no; }
# a killed server holds its socket until the kernel closes it: wait for the refusal the sweep reads
refused() { for _ in $(seq 50); do
	[[ "$(tmux -S "$sock/$1" ls 2>&1)" == "no server running"* ]] && return
	sleep 0.1
done; }

tmux -L td-live -f /dev/null new-session -d
is "a started probe has its socket" "$(there td-live)" yes
tmux-done td-live
is "tmux-done ends a live server and removes its socket" "$(there td-live)" no

tmux -L td-dead -f /dev/null new-session -d
kill -KILL "$(tmux -L td-dead display -p "#{pid}")"
refused td-dead
is "a killed server leaves its socket" "$(there td-dead)" yes
tmux-done td-dead
is "tmux-done removes the socket of a dead server" "$(there td-dead)" no

tmux-done td-never
is "tmux-done on a name never started is quiet" "$?" 0
tmux-done ../x 2>/dev/null
is "tmux-done refuses a path" "$?" 2
tmux-done default 2>/dev/null
is "tmux-done refuses default" "$?" 2

tmux -L td-live -f /dev/null new-session -d
tmux -L td-gone -f /dev/null new-session -d
kill -KILL "$(tmux -L td-gone display -p "#{pid}")"
refused td-gone
touch "$sock/not-a-socket"
tmux-sweep >/dev/null
is "tmux-sweep keeps a live server's socket" "$(there td-live)" yes
is "tmux-sweep removes a dead socket" "$(there td-gone)" no
is "tmux-sweep leaves a plain file" "$([ -f "$sock/not-a-socket" ] && echo yes || echo no)" yes
exit $bad

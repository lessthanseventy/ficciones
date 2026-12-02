#!/usr/bin/env bash
# agent-tier.sh gives an on-screen Claude's scope weight 100 and every other Claude's the low one,
# and touches a scope only when its weight differs
tier="$(cd "$(dirname "$0")" && pwd)/agent-tier.sh"
bad=0
is() {
	if [ "$2" = "$3" ]; then echo "ok    $1"; else
		echo "WRONG $1: got '$2', want '$3'"
		bad=1
	fi
}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/proc"
scope() { # pid scope: a fake /proc/<pid>/cgroup
	mkdir -p "$tmp/proc/$1"
	echo "0::/user.slice/user@1000.service/agents.slice/$2.scope" >"$tmp/proc/$1/cgroup"
}
scope 1 bg
scope 2 shown
scope 3 orch
scope 4 shared
cat >"$tmp/bin/tmux" <<T
#!/bin/sh
cat "$tmp/panes"
T
cat >"$tmp/bin/systemctl" <<T
#!/bin/sh
case "\$2" in
show) cat "$tmp/have.\$6" 2>/dev/null ;;
*) echo "\$@" >>"$tmp/set" ;;
esac
T
chmod +x "$tmp/bin/"*
# the script reads /proc: point it at the fake one
sed "s|/proc/|$tmp/proc/|" "$tier" >"$tmp/tier.sh"
cat >"$tmp/panes" <<P
1 claude work 0 1 1
2 claude work 1 1 1
3 claude orchestrator 0 0 0
4 claude work 1 0 1
4 .claude-wrapped work 0 1 1
5 zsh work 1 1 1
P
run() {
	: >"$tmp/set"
	PATH="$tmp/bin:$PATH" bash "$tmp/tier.sh"
	sort "$tmp/set"
}
got=$(run)
is "detached pane goes low" "$(grep -c 'bg.scope CPUWeight=25' <<<"$got")" 1
is "active pane of an attached session stays 100" "$(grep -c 'shown.scope CPUWeight=100' <<<"$got")" 1
is "orchestrator stays 100" "$(grep -c 'orch.scope CPUWeight=100' <<<"$got")" 1
is "a scope shared with a hidden pane is low" "$(grep -c 'shared.scope CPUWeight=25' <<<"$got")" 1
is "a non-Claude pane is left alone" "$(grep -c zsh <<<"$got")" 0
echo 25 >"$tmp/have.bg.scope"
echo 100 >"$tmp/have.shown.scope"
is "scopes already right are not touched" "$(run | grep -cE 'bg|shown')" 0
exit $bad

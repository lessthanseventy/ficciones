#!/usr/bin/env bash
# agent-tier.sh gives an on-screen Claude's scope weight 100 and every other Claude's the low one,
# finds the scope of the Claude below a pane's shell, and touches a scope only when its weight differs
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
proc() { # pid comm scope [child]: a fake /proc/<pid>
	mkdir -p "$tmp/proc/$1/task/$1"
	echo "$2" >"$tmp/proc/$1/comm"
	echo "0::/user.slice/user@1000.service/agents.slice/$3.scope" >"$tmp/proc/$1/cgroup"
	echo "${4:-}" >"$tmp/proc/$1/task/$1/children"
}
proc 1 claude bg
proc 2 claude shown
proc 3 claude orch
proc 4 claude shared
proc 5 .claude-wrapped shared
proc 6 .claude-wrapped hand-claude
proc 7 zsh pane-shell 8
proc 8 sh x 6
proc 9 .claude-wrapped sharedB
proc 10 .claude-wrapped sharedB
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
# pid command attached window_active pane_active session
cat >"$tmp/panes" <<P
1 claude 0 1 1 work
2 claude 1 1 1 work
3 claude 0 0 0 orchestrator
4 claude 1 0 1 work
5 .claude-wrapped 1 1 1 work
7 .claude-wrapped 0 0 0 my work
9 .claude-wrapped 1 1 1 work
10 .claude-wrapped 1 0 0 work
11 zsh 1 1 1 work
P
run() {
	: >"$tmp/set"
	PATH="$tmp/bin:$PATH" bash "$tmp/tier.sh"
	sort "$tmp/set"
}
got=$(run)
has() { grep -c "$1" <<<"$got"; }
is "detached pane goes low" "$(has 'bg.scope CPUWeight=25')" 1
is "active pane of an attached session stays 100" "$(has 'shown.scope CPUWeight=100')" 1
is "orchestrator stays 100" "$(has 'orch.scope CPUWeight=100')" 1
is "a scope with a hidden pane, then a shown one, ends at 100" "$(has 'shared.scope CPUWeight=100')" 1
is "a scope with a shown pane, then a hidden one, ends at 100" "$(has 'sharedB.scope CPUWeight=100')" 1
is "a Claude below a shell is found, whatever the session's name" "$(has 'hand-claude.scope CPUWeight=25')" 1
is "the shell's own scope is left alone" "$(has pane-shell)" 0
is "a non-Claude pane is left alone" "$(has zsh)" 0
echo 25 >"$tmp/have.bg.scope"
echo 100 >"$tmp/have.shown.scope"
is "scopes already right are not touched" "$(run | grep -cE '[ =]bg|shown')" 0
exit $bad

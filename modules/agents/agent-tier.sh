#!/usr/bin/env bash
# Ranks Claude panes by what the human sees: a pane on screen (the orchestrator's session, or the
# active pane of an attached session's active window) keeps its scope at CPUWeight 100; the rest
# drop to AGENT_TIER_LOW. nice cannot do this: CPU splits between cgroups by weight first.
set -u
low=${AGENT_TIER_LOW:-25}
declare -A want
# The pane's pid is a shell when a person started Claude by hand: the scope that matters is the
# one of the Claude process below it.
claude_pid() {
	local pid=$1 child children
	case $(cat "/proc/$pid/comm" 2>/dev/null) in claude | .claude-wrapped)
		echo "$pid"
		return
		;;
	esac
	read -ra children <"/proc/$pid/task/$pid/children" 2>/dev/null
	for child in "${children[@]}"; do
		claude_pid "$child" && return
	done
	return 1
}
while read -r pid cmd attached window_active pane_active session; do
	case $cmd in claude | .claude-wrapped) ;; *) continue ;; esac
	cpid=$(claude_pid "$pid") || continue
	scope=$(sed -n 's|^0::.*/\([^/]*\.scope\)$|\1|p' "/proc/$cpid/cgroup" 2>/dev/null)
	[ -n "$scope" ] || continue
	if [ "$session" = orchestrator ] || { [ "$attached" -gt 0 ] && [ "$window_active" = 1 ] && [ "$pane_active" = 1 ]; }; then
		want[$scope]=100
	else
		: "${want[$scope]=$low}"
	fi
done < <(tmux list-panes -a -F '#{pane_pid} #{pane_current_command} #{session_attached} #{window_active} #{pane_active} #{session_name}')
for scope in "${!want[@]}"; do
	have=$(systemctl --user show -p CPUWeight --value "$scope" 2>/dev/null)
	[ "$have" = "${want[$scope]}" ] ||
		systemctl --user set-property --runtime "$scope" "CPUWeight=${want[$scope]}"
done

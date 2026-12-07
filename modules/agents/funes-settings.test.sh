#!/usr/bin/env bash
# The rail companion's wall (funes-settings.json): nothing that changes the machine is allowed (its one
# command is the Telegram relay, which touches only its own state), the tools that would are denied,
# and the only babylon tools allowed are its few: dontAsk refuses the rest, new ones included, so no
# babylon tool is named in the deny list (a deny would beat an allow).
# Args: [settings file] (default: the one beside this script). BABYLON_SERVER: babylon's MCP server source (default: under BABYLON_CHECKOUT, else ~/projects/babylon).
# shellcheck disable=SC2016 # the $names in single quotes are jq's
settings="${1:-$(cd "$(dirname "$0")" && pwd)/funes-settings.json}"
server="${BABYLON_SERVER:-${BABYLON_CHECKOUT:-$HOME/projects/babylon}/lib/babylon/mcp/server.ex}"
babylon=mcp__plugin_babylon_babylon__
own='["file_idea","ask_human","journal","inbox","list_tickets","get_ticket","digest","tell_orchestrator"]'
fail=0
# says $1 when the jq filter $2 is true of the settings, $3 otherwise
holds() {
	if jq -e "${@:4}" "$2" "$settings" >/dev/null; then echo "ok    $1"; else
		echo "WRONG: $3"
		fail=1
	fi
}
# says $1 when the jq filter $2 prints nothing
none() {
	local got
	got=$(jq -r "${@:4}" "$2" "$settings")
	if [ -z "$got" ]; then echo "ok    $1"; else
		echo "WRONG: $3: $got"
		fail=1
	fi
}

jq -e . "$settings" >/dev/null || {
	echo "WRONG: $settings is no JSON"
	exit 1
}

holds "asks for nothing: dontAsk" '.permissions.defaultMode == "dontAsk"' "defaultMode is not dontAsk"
holds "keeps the claude.ai connectors: the machine turns them off for everyone else" '.disableClaudeAiConnectors == false' "the connectors are not on"
holds "starts with Remote Control on: the machine turns it off for everyone else" '.remoteControlAtStartup == true' "remoteControlAtStartup is not true"
holds "bypass mode is off" '.permissions.disableBypassPermissionsMode == "disable"' "bypassPermissions is not disabled"
for t in Edit Write NotebookEdit 'mcp__plugin_menard_*'; do
	holds "denies $t" '.permissions.deny | index([$t]) != null' "$t is not denied" --arg t "$t"
done
holds "runs one command only: the Telegram relay, and bare Bash is not allowed" '[.permissions.allow[] | select(startswith("Bash"))] == ["Bash(funes-telegram *)"]' "Bash is allowed beyond funes-telegram"
none "allows nothing else that runs a command or writes a file" '.permissions.allow[]
  | select(test("^(Edit|Write|NotebookEdit|PowerShell|Monitor|REPL|Workflow)(\\(|$)") or startswith("mcp__plugin_menard")
      or startswith("mcp__plugin_desktop-commander") or . == "Read" or startswith("mcp__*")
      or (startswith("mcp__plugin_babylon") and (startswith($b) | not)))' "allowed" --arg b "$babylon"
none "allows only its own babylon tools" '.permissions.allow[] | select(startswith($b)) | ltrimstr($b) | select(. as $t | $own | index([$t]) | not)' \
	"babylon tools allowed outside its list" --arg b "$babylon" --argjson own "$own"

if [ ! -f "$server" ]; then
	echo "SKIPPED the babylon cross-check — no $server"
	[ -n "${CHECK_ALLOW_SKIP:-}" ] || fail=1
else
	tools=$(grep -oE 'component\([A-Za-z.]+, name: "[a-z_]+"\)' "$server" | sed -E 's/.*name: "([a-z_]+)".*/\1/' | jq -Rsc 'split("\n") | map(select(. != ""))')
	holds "read $(jq length <<<"$tools") tools from babylon's server" '$tools | length > 0' "no tools read from $server" --argjson tools "$tools"
	none "its own babylon tools are babylon's" '$own[] | select(. as $t | $tools | index([$t]) | not)' "not babylon tools" \
		--argjson tools "$tools" --argjson own "$own"
fi
exit "$fail"

#!/usr/bin/env bash
# stock-settings.jq takes the arena-only settings out of settings.json and leaves the human's keys;
# arena-settings.jq writes them as arena.json. A second run of either changes nothing.
here=$(cd "$(dirname "$0")" && pwd)
stock() { jq -S --argjson menard_off "${MENARD_OFF-false}" --arg image "${IMAGE-}" --arg home /h --arg arena_live /h/projects/arena --arg babylon_live /h/projects/babylon --argjson allow '["board","Edit(wt)"]' --arg bar "${BAR-bash /h/.claude/statusline-bar.sh}" -f "$here/stock-settings.jq"; }
# the older checks are about the other keys: the connectors and the synced plugins are left out of what they compare
plain() { stock | jq -S 'del(.disableClaudeAiConnectors) | .enabledPlugins |= (with_entries(select(.key | endswith("@synced") | not))) | if .enabledPlugins == {} then del(.enabledPlugins) else . end'; }
fail=0
check() {
	if [ "$2" = "$3" ]; then echo "ok    $1"; else
		echo "WRONG $1: $2"
		fail=1
	fi
}

before='{
  "model": "m",
  "permissions": {"allow": ["hand", "board", "Edit(wt)"], "defaultMode": "auto"},
  "enabledPlugins": {"menard@menard": true, "cc-plugin-diff@builtin": false},
  "hooks": {"PreToolUse": [{"matcher": "x", "hooks": [{"type": "command", "command": "/nix/store/a-menard-scope scope"}]}]},
  "statusLine": {"type": "command", "command": "bash /h/.claude/statusline-box.sh"},
  "env": {
    "GIT_EDITOR": "true",
    "CLAUDE_CODE_AUTO_MODE_SERVER": "0",
    "CLAUDE_CODE_FORCE_TERMINAL_IMAGES": "1",
    "CLAUDE_CODE_PLUGIN_DIRS": "/nix/store/a-arena-plugin:/h/projects/babylon:/nix/store/b-babylon-plugin:/h/own-plugin:/nix/store/c-changes-pane:/nix/store/d-review-pane:/nix/store/e-transcript-rows:/nix/store/f-inline-image"
  }
}'
want='{
  "autoCompactWindow": 433000,
  "enabledPlugins": {"menard@menard": true},
  "env": {"CLAUDE_CODE_PLUGIN_DIRS": "/h/own-plugin", "GIT_EDITOR": "true", "ZDOTDIR": "/h/.claude/zsh"},
  "hooks": {"PreToolUse": [{"matcher": "x", "hooks": [{"type": "command", "command": "/nix/store/a-menard-scope scope"}]}]},
  "model": "m",
  "permissions": {"allow": ["hand"], "defaultMode": "auto"},
  "statusLine": {"type": "command", "command": "bash /h/.claude/statusline-bar.sh"}
}'
after=$(plain <<<"$before")
check "the mods, the plugins, the installed allow rules and arena's env go, its box gives way to the bar; the rest stays" \
	"$after" "$(jq -S . <<<"$want")"
check "a second run changes nothing" "$(plain <<<"$after")" "$after"

check "no plugin dir left: the key goes, and a status line of the human's own stays" \
	"$(plain <<<'{"statusLine":{"type":"command","command":"mine"},"env":{"CLAUDE_CODE_PLUGIN_DIRS":"/nix/store/d-review-pane"}}' | jq -c .)" \
	'{"autoCompactWindow":433000,"env":{"ZDOTDIR":"/h/.claude/zsh"},"statusLine":{"command":"mine","type":"command"}}'
check "the inline-image mod is every Claude's: its path is put in, once, in place of an older one" \
	"$(IMAGE=/nix/store/n-inline-image plain <<<'{"env":{"CLAUDE_CODE_PLUGIN_DIRS":"/h/own-plugin:/nix/store/f-inline-image"}}' | IMAGE=/nix/store/n-inline-image stock | jq -r .env.CLAUDE_CODE_PLUGIN_DIRS)" \
	'/h/own-plugin:/nix/store/n-inline-image'
check "an empty settings file gets the bar" "$(plain <<<'{}' | jq -c .)" \
	'{"autoCompactWindow":433000,"env":{"ZDOTDIR":"/h/.claude/zsh"},"statusLine":{"command":"bash /h/.claude/statusline-bar.sh","type":"command"}}'
check "a machine without the bar: the flake's status line goes and none is set" \
	"$(BAR='' plain <<<'{"statusLine":{"type":"command","command":"bash /h/.claude/statusline-box.sh"}}' | jq -c .)" \
	'{"autoCompactWindow":433000,"env":{"ZDOTDIR":"/h/.claude/zsh"}}'
check "only installed allow rules: the list goes, the mode stays" \
	"$(plain <<<'{"permissions":{"allow":["board"],"defaultMode":"auto"}}' | jq -c .permissions)" '{"defaultMode":"auto"}'

arena() { jq -n -c --argjson plugins "$1" --argjson mods "$2" --argjson allow '["board"]' --arg statusline "$3" -f "$here/arena-settings.jq"; }
check "arena.json carries the plugins, the mods, the terminal images and the status line" \
	"$(arena '["/a-arena-plugin","/b-babylon-plugin"]' '["/d-review-pane"]' 'bash /h/.claude/statusline-box.sh')" \
	'{"env":{"CLAUDE_CODE_PLUGIN_DIRS":"/a-arena-plugin:/b-babylon-plugin:/d-review-pane","CLAUDE_CODE_FORCE_TERMINAL_IMAGES":"1","CLAUDE_CODE_AUTO_MODE_SERVER":"0"},"enabledPlugins":{"cc-plugin-diff@builtin":false},"permissions":{"allow":["board"]},"statusLine":{"type":"command","command":"bash /h/.claude/statusline-box.sh"}}'
check "with no status line script it names none" \
	"$(arena '[]' '["/d-review-pane"]' '')" \
	'{"env":{"CLAUDE_CODE_PLUGIN_DIRS":"/d-review-pane","CLAUDE_CODE_FORCE_TERMINAL_IMAGES":"1","CLAUDE_CODE_AUTO_MODE_SERVER":"0"},"enabledPlugins":{"cc-plugin-diff@builtin":false},"permissions":{"allow":["board"]}}'
check "menard off: the machine-wide switch is false, other plugins stay" \
	"$(MENARD_OFF=true plain <<<'{"enabledPlugins":{"menard@menard":true,"worktrunk@worktrunk":true}}' | jq -c .enabledPlugins)" '{"menard@menard":false,"worktrunk@worktrunk":true}'
check "menard off, none set: it is put in as false" \
	"$(MENARD_OFF=true plain <<<'{}' | jq -c .enabledPlugins)" '{"menard@menard":false}'

synced='{"cowork-plugin-management@synced":false,"design@synced":false,"desktop-commander@synced":false,"engineering@synced":false,"smooth-ux@synced":false}'
check "the claude.ai connectors and the synced plugins are off for a settings file that says nothing" \
	"$(stock <<<'{}' | jq -c '[.disableClaudeAiConnectors, .enabledPlugins]')" "[true,$synced]"
check "a profile that turns them on keeps them on, a second run included" \
	"$(stock <<<'{"disableClaudeAiConnectors":false,"enabledPlugins":{"design@synced":true}}' | stock | jq -c '[.disableClaudeAiConnectors, .enabledPlugins["design@synced"]]')" '[false,true]'

exit $fail

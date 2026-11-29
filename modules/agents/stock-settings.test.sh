#!/usr/bin/env bash
# stock-settings.jq takes the arena-only settings out of settings.json and leaves the human's keys;
# arena-settings.jq writes them as arena.json. A second run of either changes nothing.
here=$(cd "$(dirname "$0")" && pwd)
stock() { jq -S --arg home /h --arg arena_live /h/projects/arena --arg babylon_live /h/projects/babylon -f "$here/stock-settings.jq"; }
fail=0
check() {
	if [ "$2" = "$3" ]; then echo "ok    $1"; else
		echo "WRONG $1: $2"
		fail=1
	fi
}

before='{
  "model": "m",
  "permissions": {"allow": ["hand"]},
  "enabledPlugins": {"menard@menard": true, "cc-plugin-diff@builtin": false},
  "hooks": {"PreToolUse": [{"matcher": "x", "hooks": [{"type": "command", "command": "/nix/store/a-menard-scope scope"}]}]},
  "statusLine": {"type": "command", "command": "bash /h/.claude/statusline-box.sh"},
  "env": {
    "GIT_EDITOR": "true",
    "CLAUDE_CODE_FORCE_TERMINAL_IMAGES": "1",
    "CLAUDE_CODE_PLUGIN_DIRS": "/nix/store/a-arena-plugin:/h/projects/babylon:/nix/store/b-babylon-plugin:/h/own-plugin:/nix/store/c-changes-pane:/nix/store/d-review-pane:/nix/store/e-transcript-rows:/nix/store/f-inline-image"
  }
}'
want='{
  "autoCompactWindow": 433000,
  "enabledPlugins": {"cc-plugin-diff@builtin": false, "menard@menard": true},
  "env": {"CLAUDE_CODE_PLUGIN_DIRS": "/h/own-plugin", "GIT_EDITOR": "true", "ZDOTDIR": "/h/.claude/zsh"},
  "hooks": {"PreToolUse": [{"matcher": "x", "hooks": [{"type": "command", "command": "/nix/store/a-menard-scope scope"}]}]},
  "model": "m",
  "permissions": {"allow": ["hand"]}
}'
after=$(stock <<<"$before")
check "the mods, arena's and babylon's plugins, the terminal images and the status line go; the rest stays" \
	"$after" "$(jq -S . <<<"$want")"
check "a second run changes nothing" "$(stock <<<"$after")" "$after"

check "no plugin dir left: the key goes, and a status line of the human's own stays" \
	"$(stock <<<'{"statusLine":{"type":"command","command":"mine"},"env":{"CLAUDE_CODE_PLUGIN_DIRS":"/nix/store/d-review-pane"}}' | jq -c .)" \
	'{"autoCompactWindow":433000,"env":{"ZDOTDIR":"/h/.claude/zsh"},"statusLine":{"command":"mine","type":"command"}}'
check "an empty settings file" "$(stock <<<'{}' | jq -c .)" '{"autoCompactWindow":433000,"env":{"ZDOTDIR":"/h/.claude/zsh"}}'

arena() { jq -n -c --argjson plugins "$1" --argjson mods "$2" --arg statusline "$3" -f "$here/arena-settings.jq"; }
check "arena.json carries the plugins, the mods, the terminal images and the status line" \
	"$(arena '["/a-arena-plugin","/b-babylon-plugin"]' '["/d-review-pane"]' 'bash /h/.claude/statusline-box.sh')" \
	'{"env":{"CLAUDE_CODE_PLUGIN_DIRS":"/a-arena-plugin:/b-babylon-plugin:/d-review-pane","CLAUDE_CODE_FORCE_TERMINAL_IMAGES":"1"},"enabledPlugins":{"cc-plugin-diff@builtin":false},"statusLine":{"type":"command","command":"bash /h/.claude/statusline-box.sh"}}'
check "with no status line script it names none" \
	"$(arena '[]' '["/d-review-pane"]' '')" \
	'{"env":{"CLAUDE_CODE_PLUGIN_DIRS":"/d-review-pane","CLAUDE_CODE_FORCE_TERMINAL_IMAGES":"1"},"enabledPlugins":{"cc-plugin-diff@builtin":false}}'
exit $fail

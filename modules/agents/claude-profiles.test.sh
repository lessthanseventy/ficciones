#!/usr/bin/env bash
# A generated project profile gets the settings ~/.claude gets: the env that waits on no human, the
# menard-scope hook, ~/.claude's enabled plugins, the stock keys; and a second switch changes nothing.
here=$(cd "$(dirname "$0")" && pwd)
gen=$(nix build --no-link --print-out-paths "$here/../..#homeConfigurations.personalbox.activationPackage") || exit 1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
step() { awk -v s="\"$1\"" '/^_iNote "Activating %s"/ { on = ($NF == s); next } on' "$gen/activate"; }
{
	echo 'run() { "$@"; }'
	step claudeSessionHooks
	step claudeProfiles
} >"$tmp/steps.sh"
mkdir -p "$tmp/home/.claude/plugins"
echo '{"enabledPlugins":{"menard@menard":true,"worktrunk@worktrunk":true}}' >"$tmp/home/.claude/settings.json"
switch() { HOME="$tmp/home" bash "$tmp/steps.sh" 2>/dev/null; }
bad=0
is() {
	if [ "$2" = "$3" ]; then echo "ok    $1"; else
		echo "WRONG $1: got '$2', want '$3'"
		bad=1
	fi
}
cfg="$tmp/home/.claude-profiles/bounty_research/settings.json"
switch
is "the env that waits on no human" "$(jq -r '.env | [.GIT_EDITOR, .PAGER, .GIT_TERMINAL_PROMPT] | join(" ")' "$cfg")" "true cat 0"
is "the menard-scope hook" "$(jq -r '[.hooks.PreToolUse[].hooks[].command | select(test("menard-scope"))] | length' "$cfg")" "1"
is "the machine profile's plugins enabled, the account's synced ones off" "$(jq -c .enabledPlugins "$cfg")" '{"menard@menard":true,"worktrunk@worktrunk":true,"design@synced":false,"engineering@synced":false,"cowork-plugin-management@synced":false,"desktop-commander@synced":false,"smooth-ux@synced":false}'
is "the connectors are off" "$(jq -c .disableClaudeAiConnectors "$cfg")" true
is "the stock keys" "$(jq -r '[.env.ZDOTDIR, .autoCompactWindow] | join(" ")' "$cfg")" "$tmp/home/.claude/zsh 433000"
is "the allow rules stay arena's" "$(jq -c '.permissions.allow // []' "$cfg")" "[]"
is "the plugin installs are the machine profile's" "$(readlink "$tmp/home/.claude-profiles/bounty_research/plugins")" "$tmp/home/.claude/plugins"
jq '.enabledPlugins["menard@menard"] = false' "$cfg" >"$tmp/x" && mv "$tmp/x" "$cfg"
before=$(cat "$cfg")
switch
is "a second switch changes nothing, and the profile's own choice stays" "$(cat "$cfg")" "$before"
exit $bad

# ~/.claude/arena.json, whole: what a Claude started inside arena reads over settings.json
# (`claude --settings`). Args: $plugins and $mods (lists of plugin dirs), $allow (permission
# rules), $statusline (a command, or "" for none).
{
  env: {
    CLAUDE_CODE_PLUGIN_DIRS: ($plugins + $mods | join(":")),
    CLAUDE_CODE_FORCE_TERMINAL_IMAGES: "1",
    CLAUDE_CODE_AUTO_MODE_SERVER: "0"
  },
  enabledPlugins: {"cc-plugin-diff@builtin": false},
  permissions: {allow: $allow}
}
| if $statusline != "" then .statusLine = {type: "command", command: $statusline} else . end

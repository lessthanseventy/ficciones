# ~/.claude/settings.json as every Claude on the machine reads it: the lean shell and the compact
# window set, the bar as its status line, and what only a Claude inside arena gets
# (./arena-settings.jq) taken out. Every other key is the human's, a status line of their own
# with them. Args: $menard_off (true: menard is off here, on only where a repo's own settings say so),
# $home, $arena_live and $babylon_live (the plugins' checkouts), $allow (the
# permission rules the install writes, ./claude-allow.nix), $bar (the bar's command, or "" on a
# machine without it, which gets no status line), $image (the inline-image mod's path, or ""):
# a picture sent to the human draws in the transcript in any terminal, not only inside arena.
def arena_only:
  . == $arena_live or . == $babylon_live
  or (test("-(arena|babylon)-plugin$|-(changes-pane|review-pane|transcript-rows|inline-image|next-step)$"));

.env.ZDOTDIR = ($home + "/.claude/zsh")
| .autoCompactWindow = 433000
| del(.env.CLAUDE_CODE_FORCE_TERMINAL_IMAGES, .env.CLAUDE_CODE_AUTO_MODE_SERVER)
| if .enabledPlugins["cc-plugin-diff@builtin"]? == false then del(.enabledPlugins["cc-plugin-diff@builtin"]) else . end
| if $menard_off then .enabledPlugins["menard@menard"] = false else . end
| if .permissions.allow? then .permissions.allow -= $allow else . end
| if .permissions.allow? == [] then del(.permissions.allow) else . end
| .env.CLAUDE_CODE_PLUGIN_DIRS = ((.env.CLAUDE_CODE_PLUGIN_DIRS // "") | split(":")
    | map(select(. != "" and (arena_only | not))) + (if $image != "" then [$image] else [] end) | join(":"))
| if .env.CLAUDE_CODE_PLUGIN_DIRS == "" then del(.env.CLAUDE_CODE_PLUGIN_DIRS) else . end
| if (.statusLine.command? // "" | . == "" or test("statusline-(box|bar)\\.sh")) then
    if $bar != "" then .statusLine = {type: "command", command: $bar} else del(.statusLine) end
  else . end

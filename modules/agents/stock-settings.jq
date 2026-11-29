# ~/.claude/settings.json as every Claude on the machine reads it: the lean shell and the compact
# window set, and what only a Claude inside arena gets (./arena-settings.jq) taken out. Every
# other key is the human's. Args: $home, $arena_live and $babylon_live (the plugins' checkouts).
def arena_only:
  . == $arena_live or . == $babylon_live
  or (test("-(arena|babylon)-plugin$|-(changes-pane|review-pane|transcript-rows|inline-image|next-step)$"));

.env.ZDOTDIR = ($home + "/.claude/zsh")
| .autoCompactWindow = 433000
| del(.env.CLAUDE_CODE_FORCE_TERMINAL_IMAGES)
| .env.CLAUDE_CODE_PLUGIN_DIRS = ((.env.CLAUDE_CODE_PLUGIN_DIRS // "") | split(":")
    | map(select(. != "" and (arena_only | not))) | join(":"))
| if .env.CLAUDE_CODE_PLUGIN_DIRS == "" then del(.env.CLAUDE_CODE_PLUGIN_DIRS) else . end
| if (.statusLine.command? // "" | test("statusline-box\\.sh")) then del(.statusLine) else . end

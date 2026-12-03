# The Claude Code wiring every machine gets, the work Mac too: `session` with /goal and /brief over
# the session records arena's plugin writes in $XDG_RUNTIME_DIR/sessions; the menard-scope hook;
# arena's plugin, whose hooks mark its windows, and babylon's, its tickets' MCP server and hooks;
# and the shells' env, nothing in which waits on a human. Each plugin loads only where its checkout
# exists, and only arena's writes the records: a
# machine without that checkout has `session` but no records. The shell snapshot keeps only PATH,
# so the env cannot live in an rc. No EDITOR: Claude Code's ctrl+g uses it.
# All of it is merged into settings.json, which Claude Code rewrites: the hooks replace any earlier
# copy of themselves (and the session-state and inline arena hooks they grew from) and leave every
# other hook be.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  projects = "${config.home.homeDirectory}/projects";
  menardScopeBin = pkgs.writeShellScript "menard-scope" (
    "PATH=${pkgs.jq}/bin:${pkgs.coreutils}/bin:$PATH\n" + builtins.readFile ./menard-scope.sh
  );
  allowMerge = builtins.readFile ./allow-merge.jq;

  sessionHooks = pkgs.writeText "session-hooks.json" (
    builtins.toJSON {
      PreToolUse = [
        {
          matcher = "mcp__plugin_menard_menard__(edit|write)";
          hooks = [
            {
              type = "command";
              command = "${menardScopeBin} scope";
            }
          ];
        }
      ];
    }
  );
  allowRules = import ./claude-allow.nix;
  # The worktrunk plugin's hooks run `wt` through WORKTRUNK_BIN. Arena's marks and the session
  # record are the one tracker of a Claude's state, so its prompt/notification/Stop markers go
  # nowhere; its worktree create and remove hooks still reach wt.
  wtNoMarkers = pkgs.writeShellScript "wt-no-markers" ''
    case " $* " in *" config state marker "*) exit 0 ;; esac
    exec ${pkgs.worktrunk}/bin/wt "$@"
  '';
  sessionEnv = import ./claude-env.nix // {
    WORKTRUNK_BIN = "${wtNoMarkers}";
  };
in
{
  imports = [
    {
      options.ficciones.claudeProfiles = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Names of the project profiles under ~/.claude-profiles that get this module's settings merge; set by ./claude-profiles.nix.";
      };
    }
  ];

  home.packages = [
    (pkgs.writeShellScriptBin "session" (
      "PATH=${pkgs.jq}/bin:$PATH\n" + builtins.readFile ./session.sh
    ))
  ];
  home.file.".claude/skills/goal/SKILL.md".source = ./skills/goal/SKILL.md;
  home.file.".claude/skills/brief/SKILL.md".source = ./skills/brief/SKILL.md;

  # arena and babylon are sibling checkouts; each switch (babylon's install runs one after a landing)
  # loads a store snapshot of their plugin files as main has them, not the checkout, so a hook a
  # landing removes cannot break a session that read hooks.json before it, and a file not landed
  # is never loaded (./plugin-snapshot.sh keeps the last few).
  # The routine board tools are allowed outright (auto mode's check otherwise stops a session on
  # them), and so is writing inside a ticket's own worktree (wt's, or babylon's under
  # ~/.cache/babylon/work), and git cherry-pick (builders take review fixes and stack steps by it,
  # #2651). menard's edit and write are MCP tools, which the Write/Edit path rules
  # never match, so a PreToolUse hook (./menard-scope.sh) allows them inside those worktrees and
  # leaves every other path to the prompt. Not allowed: answer_proposal, which
  # babylon refuses a Claude anyway, pushes, and deletes.
  home.activation.claudeSessionHooks = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    allow='${builtins.toJSON allowRules}'
    env='${builtins.toJSON sessionEnv}'
    dead='["Write(~/projects/*/.worktrees/**)","Write(~/.cache/babylon/work/**)","mcp__plugin_menard_menard__edit","mcp__plugin_menard_menard__write","mcp__tlon"]'
    arena="${projects}/arena"
    has_arena=false
    [ -f "$arena/hooks/hooks.json" ] && has_arena=true
    babylon="${projects}/babylon"
    has_babylon=false
    [ -f "$babylon/hooks/hooks.json" ] && has_babylon=true
    $has_arena || echo "claude: no arena plugin at $arena, sessions start without it; mise run stack:clone" >&2
    $has_babylon || echo "claude: no babylon plugin at $babylon, sessions start without it; mise run stack:clone" >&2
    snap() { PATH=/usr/bin:/nix/var/nix/profiles/default/bin:$PATH sh ${./plugin-snapshot.sh} snapshot "$1" "$2" || printf '%s\n' "$1"; }
    arena_dir="$arena"
    babylon_dir="$babylon"
    $has_arena && arena_dir=$(snap "$arena" arena-plugin)
    $has_babylon && babylon_dir=$(snap "$babylon" babylon-plugin)
    # ~/.claude and every project's profile (./claude-profiles.nix) get the same merge
    for d in "$HOME/.claude" ${
      lib.concatMapStringsSep " " (n: ''"$HOME/.claude-profiles/${n}"'') config.ficciones.claudeProfiles
    }; do
    cfg="$d/settings.json"
    record="$d/.ficciones-allow.json"
    prev='[]'
    [ -f "$record" ] && prev=$(cat "$record")
    [ -f "$cfg" ] || { run mkdir -p "$d"; run sh -c 'echo "{}" > "$1"' _ "$cfg"; }
    if [ -f "$cfg" ]; then
      tmp=$(mktemp "$cfg.XXXXXX")
      if ${pkgs.jq}/bin/jq --slurpfile sessions ${sessionHooks} --arg arena "$arena_dir" --arg babylon "$babylon_dir" --arg arena_live "$arena" --arg babylon_live "$babylon" --argjson has_babylon "$has_babylon" --argjson allow "$allow" --argjson env "$env" --argjson prev "$prev" --argjson dead "$dead" --argjson has_arena "$has_arena" '.env += $env | del(.env.TLON_HOUSE_GATE)
         | .env.CLAUDE_CODE_PLUGIN_DIRS = ((.env.CLAUDE_CODE_PLUGIN_DIRS // "") | split(":")
             | map(select(. != "" and . != $arena_live and . != $babylon_live and (endswith("-arena-plugin") or endswith("-babylon-plugin") | not))) + (if $has_arena then [$arena] else [] end)
               + (if $has_babylon then [$babylon] else [] end) | join(":"))
         | ${allowMerge}
         | .hooks = (((.hooks // {})
             | map_values(map(select(tostring | test("@arena_claude|-session-state |-menard-scope ") | not)))
             | with_entries(select(.value != [])))
           | reduce ($sessions[0] | to_entries[]) as $e (.; .[$e.key] += $e.value))' "$cfg" > "$tmp"; then
        run chmod 600 "$tmp"
        run mv -f "$tmp" "$cfg"
        run sh -c 'printf "%s\n" "$1" > "$2"' _ "$allow" "$record"
      else
        rm -f "$tmp"
      fi
    fi
    done
  '';
}

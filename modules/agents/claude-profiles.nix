# A Claude profile per project: ~/.claude-profiles/<name>, a CLAUDE_CONFIG_DIR of its own, so a
# project's sessions keep their own rules, memory, history and settings. Each is made from the
# defaults: the shared rules (./how-to-work.md, without this computer's part), the settings.json
# ~/.claude gets (./claude.nix's merge, then ./stock-settings.jq) with ~/.claude's enabledPlugins
# under its own, the plugin installs of ~/.claude (menard among them) and the /goal and /brief skills.
# The list is ./claude-profile-list.nix. A project adds `rules`, appended to its CLAUDE.md. Arena's and babylon's
# plugins come with `claude --settings ~/.claude/arena.json` at launch, as for ~/.claude.
# `homes` maps each project's home to its profile, one tab-separated line each.
{
  lib,
  pkgs,
  ...
}:
let
  profiles = import ./claude-profile-list.nix;

  dir = name: ".claude-profiles/${name}";
  perProfile =
    f: lib.foldl' lib.recursiveUpdate { } (lib.mapAttrsToList (name: p: f name (dir name) p) profiles);
in
{
  ficciones.claudeProfiles = builtins.attrNames profiles;

  home.file =
    perProfile (
      name: d: p: {
        "${d}/CLAUDE.md".text =
          builtins.readFile ./how-to-work.md + lib.optionalString (p.rules != "") ("\n" + p.rules);
        "${d}/skills/goal/SKILL.md".source = ./skills/goal/SKILL.md;
        "${d}/skills/brief/SKILL.md".source = ./skills/brief/SKILL.md;
      }
    )
    // {
      ".claude-profiles/homes".text = lib.concatStrings (
        lib.mapAttrsToList (name: p: "${p.home}\t${name}\n") profiles
      );
    };

  # settings.json and the plugins link are made here, not by home.file: Claude Code rewrites the
  # one and installs into the other.
  home.activation.claudeProfiles = lib.hm.dag.entryAfter [ "claudeShellEnv" ] ''
    allow='${builtins.toJSON (import ./claude-allow.nix)}'
    bar=""
    [ -e "$HOME/.claude/statusline-bar.sh" ] && bar="bash $HOME/.claude/statusline-bar.sh"
    for name in ${lib.escapeShellArgs (builtins.attrNames profiles)}; do
      d="$HOME/.claude-profiles/$name"
      run mkdir -p "$d"
      # -L too: a link whose target is not there yet still exists, and ln would fail the switch
      [ -e "$d/plugins" ] || [ -L "$d/plugins" ] || run ln -s "$HOME/.claude/plugins" "$d/plugins"
      cfg="$d/settings.json"
      [ -f "$cfg" ] || run sh -c 'echo "{}" > "$1"' _ "$cfg"
      machine="$HOME/.claude/settings.json"
      [ -f "$machine" ] || machine=/dev/null
      tmp=$(mktemp "$cfg.XXXXXX")
      if ${pkgs.jq}/bin/jq --slurpfile machine "$machine" '.enabledPlugins = (($machine[0].enabledPlugins // {}) + (.enabledPlugins // {}))' "$cfg" \
        | ${pkgs.jq}/bin/jq --argjson menard_off false --arg home "$HOME" --arg arena_live "$HOME/projects/arena" --arg babylon_live "$HOME/projects/babylon" --argjson allow "$allow" --arg bar "$bar" \
        --arg image "${./mods/inline-image}" -f ${./stock-settings.jq} > "$tmp" && [ -s "$tmp" ]; then
        run chmod 600 "$tmp"
        run mv -f "$tmp" "$cfg"
      else
        rm -f "$tmp"
      fi
    done
  '';
}

# Funes, the rail companion: a Claude session over the person, with the outside world and no
# tool that changes the machine. Its wall is ./funes-settings.json (checked by
# ./funes-settings.test.sh); ./funes.md is who it is.
{
  config,
  pkgs,
  ...
}:
let
  tmux = config.programs.tmux.package;
  funesTelegram = pkgs.writeShellApplication {
    name = "funes-telegram";
    runtimeInputs = [
      pkgs.curl
      pkgs.jq
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.gawk
      pkgs.gnused
    ];
    text = builtins.readFile ./funes-telegram.sh;
  };
  # While he is away, his Telegram replies are typed into Funes's pane; recv consumes them, so
  # they are kept in the state directory too in case the pane is not there.
  telegramPoll = pkgs.writeShellScript "funes-telegram-poll" ''
    export PATH=${
      pkgs.lib.makeBinPath [
        funesTelegram
        tmux
        pkgs.coreutils
      ]
    }:$PATH
    [ "$(funes-telegram away status)" = away ] || exit 0
    funes-telegram flush
    replies=$(funes-telegram recv)
    [ -n "$replies" ] || exit 0
    printf '%s\n' "$replies" >>"${config.xdg.stateHome}/funes-telegram/replies"
    while IFS= read -r line; do
      # a tab in the pane is a key, not text
      tmux -L funes send-keys -l "telegram: [$(cut -f1 <<<"$line")] $(cut -f2- <<<"$line")"
      tmux -L funes send-keys Enter
    done <<<"$replies"
  '';
  # Its own tmux server (-L funes) with its own config: ~/.config/tmux/tmux.conf would bring
  # resurrect and continuum, whose saves and restores belong to the human's server.
  tmuxConf = pkgs.writeText "funes-tmux.conf" ''
    set -g default-terminal tmux-256color
    set -g status off
    set -g mouse on
    set -g focus-events on
    set -g history-limit 50000
    set -s escape-time 10
    set -s extended-keys on
    set -g extended-keys-format csi-u
    set -as terminal-features 'xterm*:extkeys'
  '';
  # --continue picks up the conversation this directory last had, so a restart keeps it; with
  # none to continue (the first run) it exits non-zero and a fresh one starts.
  # babylon's plugin (its tickets' MCP server) reaches a session only through CLAUDE_CODE_PLUGIN_DIRS,
  # which the zsh `claude` function reads from arena.json in the human's tmux; this pane is neither,
  # so it takes just babylon's entry from there, not arena's hooks or the mods.
  claudeCmd = pkgs.writeShellScript "funes-claude" ''
    plugins=$(${pkgs.jq}/bin/jq -r '[(.env.CLAUDE_CODE_PLUGIN_DIRS // "") | split(":")[] | select(endswith("-babylon-plugin"))] | join(":")' "$HOME/.claude/arena.json")
    [ -z "$plugins" ] || export CLAUDE_CODE_PLUGIN_DIRS="$plugins"
    run() {
      claude -n funes --model opus --permission-mode dontAsk \
        --settings "$HOME/.claude/funes/settings.json" \
        --append-system-prompt "$(cat "$HOME/.claude/funes/prompt.md")" "$@"
    }
    run --continue || run
  '';
  start = pkgs.writeShellScript "funes-start" ''
    export PATH="$HOME/.local/bin:${config.home.profileDirectory}/bin:/usr/bin:$PATH"
    dir="${config.xdg.dataHome}/funes"
    mkdir -p "$dir"
    exec ${tmux}/bin/tmux -L funes -f ${tmuxConf} new-session -d -s funes -c "$dir" -- ${claudeCmd}
  '';
in
{
  home = {
    packages = [ funesTelegram ];
    file.".claude/funes/settings.json".source = ./funes-settings.json;
    file.".claude/funes/prompt.md".source = ./funes.md;
  };

  # Up from login and kept up: tmux forks its server and the session ends with claude, so a
  # clean exit is a companion gone too, and comes back after the backoff like a crash does.
  systemd.user.services = {
    funes = {
      Unit = {
        Description = "Funes, the rail companion: claude in tmux -L funes";
        StartLimitIntervalSec = 0;
        # a switch leaves the running companion in its conversation; it moves between turns, on idle
        X-SwitchMethod = "keep-old";
        X-Restart-Triggers = [
          "${./funes-settings.json}"
          "${./funes.md}"
          "${funesTelegram}"
        ];
      };
      Service = {
        Type = "forking";
        Slice = "agents.slice";
        ExecStartPre = "-%h/.local/bin/ficciones-restart-pending clear funes";
        ExecStart = "${start}";
        ExecStop = "${tmux}/bin/tmux -L funes kill-server";
        Restart = "always";
        RestartSec = "10s";
        RestartSteps = 6;
        RestartMaxDelaySec = "10min";
      };
      Install.WantedBy = [ "default.target" ];
    };

    funes-telegram-poll = {
      Unit.Description = "type his Telegram replies into Funes's pane while he is away";
      Service = {
        Type = "oneshot";
        ExecStart = "${telegramPoll}";
      };
    };
  };
  systemd.user.timers.funes-telegram-poll = {
    Unit.Description = "read his Telegram replies every minute";
    Timer = {
      OnBootSec = "2min";
      OnUnitActiveSec = "1min";
    };
    Install.WantedBy = [ "timers.target" ];
  };
}

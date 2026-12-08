# tmux, shared by the Linux box and the work Mac (the clipboard is the only difference).
{
  config,
  lib,
  pkgs,
  ...
}:

let
  copy = if pkgs.stdenv.hostPlatform.isDarwin then "pbcopy" else "wl-copy";
  # not in nixpkgs; needs fzf, zoxide and fd on PATH
  tmux-tea = pkgs.tmuxPlugins.mkTmuxPlugin {
    pluginName = "tea";
    version = "0-unstable-2026-10-24";
    src = pkgs.fetchFromGitHub {
      owner = "2kabhishek";
      repo = "tmux-tea";
      rev = "ff3316561d382cb1df9c319577939e8df39b74ad";
      hash = "sha256-0OOlhIS1bOAooamMTK4EUnQSaj1MCSjfB3DhqvNfPJA=";
    };
  };
in
{
  # tmux — flake-managed (adopted from the standalone ~/.config/tmux/tmux.conf
  # repo): mouse, extended-keys, resurrect+continuum (ANDREW's session persistence), yank, tmux-thumbs, tmux-fzf, tmux-tea. No status-script chrome
  # (gitmux/cpu/battery). Old file backed up on `home:switch` via the -b flag.
  programs.tmux = {
    enable = true;
    # refresh-client -C takes the cell size in pixels too (80x24,9x19): arena, a control
    # client, tells tmux its terminal's, which panes are told for pictures and pixel mice.
    # The Mac runs no arena, so it takes the cached, unpatched tmux.
    package = lib.mkIf pkgs.stdenv.hostPlatform.isLinux (
      pkgs.tmux.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [ (import ./patch-hunks.nix ./tmux-control-pixels.patch) ];
      })
    );
    shortcut = "b"; # Ctrl+B prefix
    escapeTime = 10;
    baseIndex = 1;
    historyLimit = 50000;
    mouse = true;
    focusEvents = true;
    aggressiveResize = true;
    terminal = "tmux-256color";
    # A plugin reads its options when it loads, so they sit in its own extraConfig, which
    # home-manager writes before the plugin's run-shell; the module's extraConfig comes after.
    plugins = with pkgs.tmuxPlugins; [
      {
        plugin = resurrect;
        extraConfig = ''
          set -g @resurrect-capture-pane-contents 'on'
          set -g @resurrect-processes 'iex mix nvim vim'
          # babylon starts its own sessions and windows; restored, they are empty shells, and
          # a restored `orchestrator` makes babylon's start of it fail as a duplicate. This
          # hook gets the save file before resurrect links it as `last`.
          set -g @resurrect-hook-post-save-layout '${pkgs.bash}/bin/bash ${./tmux-save-filter.sh}'
        '';
      }
      {
        # Persistence is for ANDREW's tmux only. Agent harnesses are deliberately NOT in
        # @resurrect-processes: auto-relaunching an agent at restore hands it stale identity/env
        # and silently burns model budget.
        plugin = continuum;
        extraConfig = ''
          set -g @continuum-restore 'on'
          set -g @continuum-save-interval '10'
        '';
      }
      yank
      {
        plugin = tmux-thumbs;
        extraConfig = "set -g @thumbs-key F";
      }
      {
        # prefix+f: fuzzy-find sessions, windows, panes and commands (stock find-window, upgraded)
        plugin = tmux-fzf;
        extraConfig = ''set-environment -g TMUX_FZF_LAUNCH_KEY "f"'';
      }
      {
        # prefix+t: jump to a session, or open one on a repo or zoxide directory
        plugin = tmux-tea;
        extraConfig = ''
          set -g @tea-alt-bind 'false'
          set -g @tea-find-path '~/projects'
        '';
      }
    ];
    extraConfig =
      lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
        # What is on screen sets each Claude scope's CPUWeight (agent-tier.sh)
        set-hook -g client-attached 'run-shell -b agent-tier'
        set-hook -g client-detached 'run-shell -b agent-tier'
        set-hook -g client-session-changed 'run-shell -b agent-tier'
        set-hook -g session-window-changed 'run-shell -b agent-tier'
      ''
      + ''

        # The nix profile on the server's PATH, whatever shell started it: a command a window runs
        # directly (pram's `claude`) gets this environment and no shell rc, so without it a server
        # started before the profile existed hides mise and menard's tools for as long as it runs.
        %if "#{!=:#{m:*:$HOME/.nix-profile/bin:*,:$PATH:},1}"
        set-environment -g PATH "$HOME/.nix-profile/bin:/nix/var/nix/profiles/default/bin:$PATH"
        %endif

        # Extended keys so shift+enter etc. round-trip to apps under tmux (the kitty-
        # protocol gap the worklist flagged). Apps negotiate their own encoding above this.
        # csi-u format: the most reliably decoded encoding for the agent TUIs.
        # Requires tmux 3.5+; this box runs 3.7b.
        set -s extended-keys on
        set -g extended-keys-format csi-u
        set -as terminal-features 'xterm*:extkeys'

        # A pane's kitty graphics reach the terminal only wrapped in passthrough (with focus-events).
        set -g allow-passthrough on

        # A program in a pane (an editor, Claude Code) copies with OSC 52. The default, external,
        # passes on tmux's own copies and drops theirs.
        set -s set-clipboard on

        set -g status-keys emacs
        set -g mode-keys vi
        bind -T copy-mode-vi v send-keys -X begin-selection
        bind -T copy-mode-vi y send-keys -X copy-pipe-and-cancel "${copy}"

        # Lean status bar — session + window tabs, NO script churn (gitmux/cpu/battery
        # dropped).
        set -g status-position top
        set -g status-interval 15
        set -g status-justify absolute-centre
        set -g window-status-separator ""
        set -g status-left-length 40
        set -g status-left "#{?client_prefix,#[reverse],} #S #[default]"
        set -g status-right ""
        set -g window-status-current-format " #I #W#{?window_zoomed_flag, Z,} "
        set -g window-status-format " #I #W#{?window_zoomed_flag, Z,} "
        set -g display-time 4000

        set -g renumber-windows on
        set -g allow-rename off
        set -g set-titles on
        set -g set-titles-string "#S · #W"
        # Claude Code's process title is its version number (2.1.319); name the window for it.
        set -g automatic-rename-format "#{?#{m/r:^[0-9.]+$,#{pane_current_command}},claude,#{pane_current_command}}#{?pane_dead,[dead],}"
        # Colours: the machine palette (modules/desktop/theme), never hex here —
        # the live theme's copy, so a theme switch reaches new tmux servers
        source-file -q ~/.config/ficciones/theme/tmux.conf

        bind c new-window -c "#{pane_current_path}"
        bind | split-window -h -c "#{pane_current_path}"
        bind - split-window -v -c "#{pane_current_path}"
        bind h select-pane -L
        bind j select-pane -D
        bind k select-pane -U
        bind l select-pane -R
        bind -r S-Left resize-pane -L 2
        bind -r S-Down resize-pane -D 2
        bind -r S-Up resize-pane -U 2
        bind -r S-Right resize-pane -R 2
        bind C-p previous-window
        bind C-n next-window
        bind L switch-client -l
        # The pram dashboard's session, wherever you are: L is only the last session.
        bind P run-shell -b 'tmux switch-client -t "=$(${pkgs.jq}/bin/jq -r ".tmux_session // empty" ~/.local/state/pram/dashboard.json 2>/dev/null)" 2>/dev/null || tmux display "pram is not running in tmux"'
        bind r source-file ~/.config/tmux/tmux.conf \; display "Config reloaded!"

        # Root-table keys reach no app underneath, so only these Alt chords (they clash with
        # nvim/claude otherwise).
        bind -n M-h previous-window
        bind -n M-l next-window
        bind -n M-H swap-window -t -1
        bind -n M-L swap-window -t +1
        bind -n M-x confirm-before -p "kill #W? (y/n)" kill-window
        bind -n M-1 select-window -t 1
        bind -n M-2 select-window -t 2
        bind -n M-3 select-window -t 3
        bind -n M-4 select-window -t 4
        bind -n M-5 select-window -t 5
        bind -n M-6 select-window -t 6
        bind -n M-7 select-window -t 7
        bind -n M-8 select-window -t 8
        bind -n M-9 select-window -t 9
      '';
  };

  # continuum saves from a hook in status-right, which is emptied above (arena never draws it,
  # and pram replaces it in its sessions): the save runs on a timer instead. Continuum still
  # restores. The first save waits ten minutes, so a fresh server's restore lands before it.
  launchd.agents = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    tmux-save.enable = true;
    tmux-save.config = {
      ProgramArguments = [
        "/bin/sh"
        "-c"
        "tmux has-session 2>/dev/null && exec ${pkgs.tmuxPlugins.resurrect}/share/tmux-plugins/resurrect/scripts/save.sh quiet"
      ];
      # without a UTF-8 locale tmux escapes the tabs resurrect splits on, and it saves no panes
      EnvironmentVariables = {
        PATH = "${config.home.profileDirectory}/bin:/usr/bin:/bin";
        LANG = "en_US.UTF-8";
      };
      StartInterval = 600;
    };
  };

  systemd.user = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    services.tmux-save = {
      Unit.Description = "Save the tmux sessions for continuum to restore";
      Service = {
        Type = "oneshot";
        Environment = [ "PATH=${config.home.profileDirectory}/bin:/usr/bin:/bin" ];
        ExecCondition = "${config.programs.tmux.package}/bin/tmux has-session";
        ExecStart = "${pkgs.tmuxPlugins.resurrect}/share/tmux-plugins/resurrect/scripts/save.sh quiet";
      };
    };
    timers.tmux-save = {
      Unit.Description = "Save the tmux sessions every ten minutes";
      Timer = {
        OnStartupSec = "10min";
        OnUnitActiveSec = "10min";
      };
      Install.WantedBy = [ "timers.target" ];
    };
  };
}

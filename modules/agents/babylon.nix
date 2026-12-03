# babylon (~/projects/babylon, which arena's plugin hands every session): the sessions' tickets over
# MCP on loopback :4050. babylon writes and starts its own user service (systemd unit on Linux,
# launchd agent on the Mac) with `babylon install`; activation runs it, so the unit is babylon's one
# definition. It rewrites the unit on every switch and enables --now, which leaves a running
# service running.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  home = config.home.homeDirectory;
  projects = "${home}/projects";
  arenaRepo = "${projects}/arena";
  babylonRepo = "${projects}/babylon";
  babylonBin = "${babylonRepo}/bin/babylon";
  # repo=unit: the systemd user unit that runs each repo's build, so the board can say when one
  # has been up since before its repo's last install. The shell is built from this repo.
  repoUnits = "babylon=babylon.service:ficciones=astal-shell.service";
  # babylon.localhost: the web proxy reads NAME.port and NAME.json from the runtime dir, which is empty at every boot.
  webName = pkgs.writeShellScript "babylon-web-name" ''
    d=''${XDG_RUNTIME_DIR:-}/web
    [ -d "$d" ] || exit 0
    printf '4050\n' >"$d/babylon.port"
    printf '%s\n' '{"title": "the tickets board", "repo": "~/projects/babylon"}' >"$d/babylon.json"
  '';
in
{
  home.packages = [
    # `babylon` — the tickets from a shell, the checkout's own script; it reads the repo you are in
    (pkgs.writeShellScriptBin "babylon" ''
      export PATH=${
        lib.makeBinPath [
          pkgs.curl
          pkgs.jq
        ]
      }:$PATH
      exec ${babylonBin} "$@"
    '')
  ]
  # arena, in the profile's bin: a Claude session's PATH has that and not ~/.local/bin. It runs the
  # binary arena's install task puts outside any checkout (babylon builds a landing in a tree of
  # its own), and the checkout's build only on a machine where no install has run.
  ++ [
    (pkgs.writeShellScriptBin "arena" ''
      bin="''${XDG_DATA_HOME:-$HOME/.local/share}/arena/bin/arena"
      [ -x "$bin" ] || bin=${arenaRepo}/zig-out/bin/arena
      exec "$bin" "$@"
    '')
    # The service's PATH is the profile's bin and the system's, never ~/.local/bin, and its lint step
    # runs `menard run credo` and `mix format --check-formatted`.
    (pkgs.writeShellScriptBin "menard" ''
      exec ${home}/.local/bin/menard "$@"
    '')
    (pkgs.writeShellScriptBin "mix" ''
      exec ${home}/.local/share/mise/shims/mix "$@"
    '')
  ];

  # The board's hourly dump goes to this checkout of the private babylon-board repo, cloned by hand
  # (docs/manual/bring-up.md). force: a hand-made file at this path would otherwise stop the switch.
  xdg.configFile = {
    "babylon/backups" = {
      force = true;
      text = "${home}/.local/share/babylon/backup\n";
    };

    # The unit's own file is babylon's (`babylon install`); this drop-in rides beside it. Restart=always
    # because a clean exit nobody asked for must not leave the board down (`systemctl stop` is still
    # honoured). No Slice: the server answers the human's clicks, so it stays at the desktop's
    # weight in app.slice. What it starts stays low in agents.slice: gates and installs in the tmux
    # server's scope (babylon's Panes.server_start), sessions and the review's `claude -p` each in a
    # scope of their own (Panes.contained), which also keeps their orphans reading as Claude's to
    # Babylon.Caller. The live node gets a cookie of its own, so a release built in any checkout,
    # whose cookie is the one in its build, cannot `stop` it.
    "systemd/user/babylon.service.d/live-node.conf" = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      text = ''
        [Service]
        Restart=always
        EnvironmentFile=%h/.config/babylon/cookie
        ExecStartPost=-${webName}
      '';
    };
  };

  # After reloadSystemd, which stops a unit the new generation no longer links: install then starts
  # babylon again, and never leaves it stopped by that step.
  # install puts the PATH it finds (tmux, git, mise, claude, jq, curl) into the service, so the
  # profile's bin leads; coreutils is there for the Mac's `timeout`, which it only needs there.
  home.activation.babylonService = lib.hm.dag.entryAfter [ "reloadSystemd" ] ''
    ${lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
      cookie=${home}/.config/babylon/cookie
      if [ ! -s "$cookie" ]; then
        run mkdir -p "$(dirname "$cookie")"
        run sh -c 'umask 077; printf "RELEASE_COOKIE=%s\n" "$(head -c 32 /dev/urandom | od -An -tx1 | tr -d " \n")" > "$1"' _ "$cookie"
        # the running node still holds the build's cookie: babylon restarts it when no gate runs
        run mkdir -p "${config.xdg.cacheHome}/babylon"
        run touch "${config.xdg.cacheHome}/babylon/restart-pending"
      fi
    ''}
    ${webName}
    if [ -x ${babylonBin} ]; then
      if out=$(BABYLON_UNITS=${repoUnits} \
        PATH=${config.home.profileDirectory}/bin:${lib.makeBinPath [ pkgs.coreutils ]}:$PATH \
        run ${babylonBin} install 2>&1); then
        printf '%s\n' "$out"
      else
        printf 'babylon: install failed: %s\n' "$(printf '%s\n' "$out" | tail -n 1)" >&2
      fi
    else
      echo "babylon: no checkout at ${babylonRepo}, service not installed; mise run stack:clone" >&2
    fi
  '';
}

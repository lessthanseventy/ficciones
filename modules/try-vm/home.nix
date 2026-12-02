# personalbox's home, as the try guest differs from the laptop.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  # no Claude starts in the guest: a session the board offers would spend the human's quota
  claudeStub = pkgs.writeShellScriptBin "claude" "exit 0";
  stack = "/tmp/shared/stack";
  # The board's own node on the copy the host put in the share: desktop-look's rules, in the guest.
  babylonTry = pkgs.writeShellScript "babylon-try" ''
    set -eu
    state="$HOME/.local/state/babylon" data="$HOME/.local/share"
    mkdir -p "$state" "$data/arena/bin" "$HOME/projects/babylon/bin" "$XDG_RUNTIME_DIR/projects"
    rm -rf "$data/babylon/rel"
    mkdir -p "$data/babylon"
    cp ${stack}/babylon.db "$state/babylon.db"
    cp -a ${stack}/rel "$data/babylon/rel"
    cp -a ${stack}/arena "$data/arena/bin/arena"
    cp -a ${stack}/babylon "$HOME/projects/babylon/bin/babylon"
    # the release's crypto NIF wants OpenSSL 4, which nixpkgs has not: the host's, from the share
    export NIX_LD_LIBRARY_PATH="${stack}/lib:''${NIX_LD_LIBRARY_PATH:-}"
    export RELEASE_NODE=try RELEASE_DISTRIBUTION=sname
    RELEASE_COOKIE="$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9')"
    export RELEASE_COOKIE BABYLON_SERVE=1 BABYLON_PROJECTS="$XDG_RUNTIME_DIR/projects"
    exec "$data/babylon/rel/bin/babylon" start
  '';
in
{
  home.packages = [ (lib.hiPrio claudeStub) ];

  # babylon install would build a release with mix; the share's is the one that runs
  home.activation.babylonService = lib.mkForce (lib.hm.dag.entryAnywhere "");

  ficciones.desktop.host = "try";
  # the guest's user cannot bind 80/443, and the host's proxy is the one that names things
  ficciones.web.enable = lib.mkForce false;
  # no key in the guest to decrypt them with
  age.secrets = lib.mkForce { };

  # Units that lean on the laptop's own hardware or Arch paths; the guest gets an empty one
  systemd.user.services =
    lib.genAttrs [
      "funes"
      "gpu-hang-watch"
      "bt-drop-log"
      "easyeffects"
    ] (_: lib.mkForce { })
    // {
      babylon-try = {
        Unit = {
          Description = "babylon on a copy of the host's board";
          ConditionPathExists = "${stack}/babylon.db";
        };
        Service = {
          ExecStart = "${babylonTry}";
          Environment = [
            "PATH=${claudeStub}/bin:${config.home.profileDirectory}/bin:${pkgs.git}/bin:/run/current-system/sw/bin"
          ];
        };
        Install.WantedBy = [ "default.target" ];
      };
      # hyprlock and pidof are the OS's here, where Arch has them in /usr/bin
      hypridle.Service.Environment = lib.mkForce [
        "PATH=${config.home.profileDirectory}/bin:/run/current-system/sw/bin"
      ];
    };
}

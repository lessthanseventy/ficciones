{
  config,
  lib,
  pkgs,
  ...
}:
{
  # last, so its summary is the switch's last word: units are restarted by reloadSystemd before it
  home.activation.switchReload = lib.hm.dag.entryAfter (lib.remove "switchReload" (lib.attrNames config.home.activation)) ''
    SWITCH_RELOAD_DRY="''${DRY_RUN:-}" TMUX_BIN=${config.programs.tmux.package}/bin/tmux \
      ${pkgs.bash}/bin/bash ${./switch-reload.sh} "''${oldGenPath:-}" "$newGenPath" || true
  '';
}

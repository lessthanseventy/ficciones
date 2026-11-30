# home-manager: install the shell and run it as a user unit for the session.
# `shell:dev` runs it from source instead.
{
  config,
  lib,
  pkgs,
  astalShell,
  ...
}:

let
  cfg = config.ficciones.desktop.shell;
  # Off NixOS the nix gtk finds no GPU driver and falls back to software (GskCairoRenderer):
  # `nix-gpu CMD` points it at the compositor's mesa (/run/opengl-driver, modules/arch), as nixGL
  # does, and GTK renders on the iGPU with GL: one userspace driver for the compositor and the
  # shell, not a second from our nixpkgs. The unit and `mise shell:dev` both launch through it.
  # Not Vulkan: there every image GTK uploads costs the kernel a fixed toll, and the backdrop and
  # cava upload one a frame (~20 points of a core more than GL with an ambient up, nearly all
  # system time).
  nixGpu = pkgs.writeShellScriptBin "nix-gpu" ''
    gl=/run/opengl-driver
    export __EGL_VENDOR_LIBRARY_FILENAMES=$gl/share/glvnd/egl_vendor.d/50_mesa.json
    export GBM_BACKENDS_PATH=$gl/lib/gbm LIBGL_DRIVERS_PATH=$gl/lib/dri
    export VK_DRIVER_FILES=$gl/share/vulkan/icd.d/intel_icd.x86_64.json
    export GSK_RENDERER=''${GSK_RENDERER:-gl}
    exec "$@"
  '';
in
{
  options.ficciones.desktop.shell = {
    package = lib.mkOption {
      type = lib.types.package;
      default = astalShell;
      description = "The built shell (modules/desktop/shell/package.nix).";
    };
    autostart = lib.mkEnableOption "start the shell with graphical-session.target";
    wallpapers = lib.mkOption {
      type = lib.types.str;
      default = "~/pictures/wallpapers";
      description = "Directory of images the backdrop rotates through (the shell is the wallpaper daemon).";
    };
    location = lib.mkOption {
      type = lib.types.nullOr (lib.types.attrsOf lib.types.float);
      default = null;
      example = {
        lat = 38.8;
        lon = -104.8;
      };
      description = "lat/lon for the weather pane (open-meteo). null = the pane says so.";
    };
  };

  config = {
    # The bundle plus the `ags` CLI it was built with, so `ags run` / `ags types` on a live
    # desktop use the same Astal libraries the package does.
    home.packages = [
      cfg.package
      cfg.package.passthru.ags
      nixGpu
    ];

    xdg.configFile."astal-shell/config.json".text = builtins.toJSON (
      { wallpapers = cfg.wallpapers; } // (if cfg.location != null then cfg.location else { })
    );

    # A unit, so a crash restarts and lands in the journal — the shell's own log is in-memory only.
    # `on-failure`, not `always`: a gjs exception exits non-zero, an intentional quit stays quit.
    # The start limit is looser than systemd's 5-in-10s because a Hyprland restart yanks the
    # socket and the shell dies a few times before the display settles.
    systemd.user.services.astal-shell = lib.mkIf cfg.autostart {
      Unit = {
        Description = "astal shell";
        PartOf = [ "graphical-session.target" ];
        After = [ "graphical-session.target" ];
        StartLimitIntervalSec = 60;
        StartLimitBurst = 10;
        X-Restart-Triggers = [ "${config.xdg.configFile."astal-shell/config.json".source}" ];
        # a switch leaves the running shell alone; it moves on idle (ficciones-restart-pending)
        X-SwitchMethod = "keep-old";
      };
      Service = {
        ExecStartPre = "-%h/.local/bin/ficciones-restart-pending clear astal-shell";
        ExecStart = "${lib.getExe nixGpu} ${lib.getExe cfg.package}";
        Restart = "on-failure";
        RestartSec = 1;
        # Wins the CPU over the terminals in app.slice when agents' suites peg every core.
        CPUWeight = 500;
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };

    # The backdrop's screensaver hacks (lib/xscreensaver.ts): software GL that takes a core each
    # if it can have one. Idle, so they draw with what nothing else wants.
    systemd.user.slices.backdrop = lib.mkIf cfg.autostart {
      Unit.Description = "backdrop — the wallpaper's screensaver hacks";
      Unit.X-SwitchMethod = "keep-old";
      Slice.CPUWeight = "idle";
    };
  };
}

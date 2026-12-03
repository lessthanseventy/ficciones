# Local web services by name: NAME.localhost reaches the service listening on
# $XDG_RUNTIME_DIR/web/NAME.sock, through one Caddy on loopback. A project under ~/projects
# with no socket gets a page of its work, sessions and last gate from babylon's board, above what `web-show` put in its
# show directory (at /show/). home.localhost (and bare
# localhost) is the front page over every name: NAME.json beside a socket says what it is, NAME.site is files,
# and a NAME.port (a loopback port) names a service that listens on TCP.
# http on `port`, https on `tlsPort` with certificates from Caddy's own local CA; `mise run web:install`
# (sudo, once) lowers the port floor to 80 and makes the system and Floorp trust that CA.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.ficciones.web;
  show = "${config.xdg.dataHome}/web/show";
  web-show = pkgs.writeShellApplication {
    name = "web-show";
    runtimeEnv = {
      WEB_PORT = toString cfg.port;
      WEB_SHOW = show;
    };
    text = builtins.readFile ./web-show.sh;
  };
  web-project = pkgs.writeShellApplication {
    name = "web-project";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnused
      pkgs.jq
    ];
    text = builtins.readFile ./web-project.sh;
  };
  web-ports = pkgs.writeShellApplication {
    name = "web-ports";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.diffutils
      pkgs.systemd
    ];
    text = builtins.readFile ./web-ports.sh;
  };
  web-status = pkgs.writeShellApplication {
    name = "web-status";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.findutils
      pkgs.curl
      pkgs.jq
    ];
    text = builtins.readFile ./web-status.sh;
  };
in
{
  options.ficciones.web = {
    enable = lib.mkEnableOption "the NAME.localhost proxy";
    tlsPort = lib.mkOption {
      type = lib.types.port;
      default = 443;
      description = "Loopback port for https, certificates from Caddy's own CA; below 1024 needs the port floor lowered.";
    };
    port = lib.mkOption {
      type = lib.types.port;
      default = 80;
      description = "Loopback port the proxy listens on; below 1024 needs the port floor lowered.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ web-show ];

    systemd.user = {
      tmpfiles.rules = [ "d %t/web 0700 - - -" ];

      services.web-names = {
        Unit = {
          Description = "NAME.localhost to the socket in $XDG_RUNTIME_DIR/web";
          X-Restart-Triggers = [
            "${./Caddyfile}"
            "${./pages}"
          ];
        };
        Service = {
          Environment = [
            "WEB_PORT=${toString cfg.port}"
            "WEB_TLS_PORT=${toString cfg.tlsPort}"
            "WEB_SOCKETS=%t/web"
            "WEB_PROJECTS=${config.home.homeDirectory}/projects"
            "WEB_SHOW=${show}"
            "WEB_THEME=${config.xdg.configHome}/ficciones/theme"
            "WEB_PAGES=${./pages}"
            "WEB_STATUS=%t/web-status.sock"
            "WEB_PROJECT=%t/web-project.sock"
          ];
          ExecStartPre = "${web-ports}/bin/web-ports";
          ExecStart = "${pkgs.caddy}/bin/caddy run --config ${./Caddyfile} --adapter caddyfile";
          Restart = "on-failure";
        };
        Install.WantedBy = [ "default.target" ];
      };

      # home.localhost's status.json: one web-status per request, so nothing runs between page loads.
      sockets.web-status = {
        Unit.Description = "home.localhost's status of every name";
        Socket = {
          ListenStream = "%t/web-status.sock";
          SocketMode = "0600";
          Accept = true;
        };
        Install.WantedBy = [ "sockets.target" ];
      };
      # A project page's rows: one web-project per request, reading the board babylon keeps.
      sockets.web-project = {
        Unit.Description = "a project page's rows from babylon's board";
        Socket = {
          ListenStream = "%t/web-project.sock";
          SocketMode = "0600";
          Accept = true;
        };
        Install.WantedBy = [ "sockets.target" ];
      };
      # A NAME.port appearing or going changes the proxy's routes, which Caddy only reads at start.
      paths.web-ports = {
        Unit.Description = "routes for the NAME.port files in $XDG_RUNTIME_DIR/web";
        Path.PathChanged = "%t/web";
        Install.WantedBy = [ "paths.target" ];
      };
      services = {
        web-ports = {
          Unit.Description = "routes for the NAME.port files, restarting the proxy when they change";
          Service = {
            Type = "oneshot";
            Environment = [
              "WEB_SOCKETS=%t/web"
              "WEB_RESTART=1"
            ];
            ExecStart = "${web-ports}/bin/web-ports";
          };
        };
        "web-project@" = {
          Unit.Description = "a project page's rows from babylon's board, one request";
          Service = {
            Environment = [ "WEB_BOARD=%t/babylon/board.json" ];
            ExecStart = "${web-project}/bin/web-project";
            StandardInput = "socket";
            StandardError = "journal";
          };
        };
        "web-status@" = {
          Unit.Description = "home.localhost's status of every name, one request";
          Service = {
            Environment = [
              "WEB_SOCKETS=%t/web"
              "WEB_PROJECTS=${config.home.homeDirectory}/projects"
              "WEB_BOARD=%t/babylon/board.json"
            ];
            ExecStart = "${web-status}/bin/web-status";
            StandardInput = "socket";
            StandardError = "journal";
          };
        };
      };
    };
  };
}

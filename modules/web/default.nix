# Local web services by name: NAME.localhost reaches the service listening on
# $XDG_RUNTIME_DIR/web/NAME.sock, through one Caddy on loopback. A project under ~/projects
# with no socket gets a page of what `web-show` put in its show directory, at /show/.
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
in
{
  options.ficciones.web = {
    enable = lib.mkEnableOption "the NAME.localhost proxy";
    port = lib.mkOption {
      type = lib.types.port;
      default = 80;
      description = "Loopback port the proxy listens on; below 1024 needs the port floor lowered.";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.user.tmpfiles.rules = [ "d %t/web 0700 - - -" ];
    home.packages = [ web-show ];

    systemd.user.services.web-names = {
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
          "WEB_SOCKETS=%t/web"
          "WEB_PROJECTS=${config.home.homeDirectory}/projects"
          "WEB_SHOW=${show}"
          "WEB_THEME=${config.xdg.configHome}/ficciones/theme"
          "WEB_PAGES=${./pages}"
        ];
        ExecStart = "${pkgs.caddy}/bin/caddy run --config ${./Caddyfile} --adapter caddyfile";
        Restart = "on-failure";
      };
      Install.WantedBy = [ "default.target" ];
    };
  };
}

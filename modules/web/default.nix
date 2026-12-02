# Local web services by name: NAME.localhost reaches the service listening on
# $XDG_RUNTIME_DIR/web/NAME.sock, through one Caddy on loopback.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.ficciones.web;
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

    systemd.user.services.web-names = {
      Unit = {
        Description = "NAME.localhost to the socket in $XDG_RUNTIME_DIR/web";
        X-Restart-Triggers = [ "${./Caddyfile}" ];
      };
      Service = {
        Environment = [
          "WEB_PORT=${toString cfg.port}"
          "WEB_SOCKETS=%t/web"
        ];
        ExecStart = "${pkgs.caddy}/bin/caddy run --config ${./Caddyfile} --adapter caddyfile";
        Restart = "on-failure";
      };
      Install.WantedBy = [ "default.target" ];
    };
  };
}

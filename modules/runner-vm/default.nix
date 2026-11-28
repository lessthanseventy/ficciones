# A throwaway NixOS VM standing in for "another Linux box on the tailnet" while babylon's remote
# runner is built (`mise run runner-vm:up`). Not part of the machine: nothing installs it.
{
  modulesPath,
  pkgs,
  ...
}:
{
  imports = [ "${modulesPath}/virtualisation/qemu-vm.nix" ];

  networking.hostName = "runner";
  system.stateVersion = "25.05";

  virtualisation = {
    memorySize = 6144;
    cores = 4;
    graphics = false;
    # The disk lives where runner-vm.sh points NIX_DISK_IMAGE, and `down` deletes it.
    # User-mode networking: the guest has outbound access and the host reaches it only through
    # these loopback forwards, which is the "private net" of the stand-in. epmd is 24369 on the
    # host (its own epmd holds 4369): ERL_EPMD_PORT=24369 there.
    forwardPorts = [
      {
        from = "host";
        host.address = "127.0.0.1";
        host.port = 2222;
        guest.port = 22;
      }
      {
        from = "host";
        host.address = "127.0.0.1";
        host.port = 24369;
        guest.port = 4369;
      }
      {
        from = "host";
        host.address = "127.0.0.1";
        host.port = 9100;
        guest.port = 9100;
      }
    ];
    # The host's public keys and runner cookie arrive as a share at boot, so neither sits in the repo.
    sharedDirectories.hostkeys = {
      source = "/tmp/runner-vm-keys";
      target = "/mnt/hostkeys";
    };
  };

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      # 9p shares carry the host's ownership
      StrictModes = false;
    };
    authorizedKeysFiles = [ "/mnt/hostkeys/authorized_keys" ];
  };

  users.users.runner = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
  };
  security.sudo.wheelNeedsPassword = false;

  # Erlang distribution: epmd plus one fixed port, reachable on the private net only.
  services.epmd.enable = true;
  networking.firewall.allowedTCPPorts = [
    22
    4369
    9100
  ];

  # babylon's runner node. The cookie is the host's, handed over in the hostkeys share.
  systemd.services.babylon-runner = {
    wantedBy = [ "multi-user.target" ];
    after = [ "epmd.service" ];
    requires = [ "epmd.service" ];
    unitConfig.RequiresMountsFor = "/mnt/hostkeys";
    path = [
      pkgs.beamPackages.erlang
      pkgs.beamPackages.elixir
    ];
    environment.HOME = "/home/runner";
    serviceConfig = {
      User = "runner";
      WorkingDirectory = "/home/runner";
      Restart = "always";
      ExecStartPre = "+${pkgs.coreutils}/bin/install -m 400 -o runner -g users /mnt/hostkeys/runner.cookie /home/runner/.erlang.cookie";
      ExecStart = ''${pkgs.beamPackages.elixir}/bin/elixir --sname runner --erl "-kernel inet_dist_listen_min 9100 inet_dist_listen_max 9100" --no-halt -e ""'';
    };
  };

  programs.nix-ld.enable = true;

  environment.systemPackages = with pkgs; [
    git
    mise
    beamPackages.erlang
    beamPackages.elixir
    zig
    gcc
    gnumake
    curl
    inotify-tools
  ];
}

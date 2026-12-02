# The NixOS under the try guest (`scripts/try-vm.sh`): a stand-in for the Arch base, nothing of the
# desktop. The home on top is personalbox's (flake.nix, nixosConfigurations.try).
{
  modulesPath,
  pkgs,
  ...
}:
{
  imports = [ "${modulesPath}/virtualisation/qemu-vm.nix" ];

  networking.hostName = "try";
  system.stateVersion = "25.05";

  virtualisation = {
    memorySize = 6144;
    cores = 4;
    diskSize = 8192;
    graphics = true;
    # Software GL in the guest: the store QEMU's GL display aborts on the Arch host (no host EGL).
    qemu.options = [
      "-vga none"
      "-device virtio-vga"
    ];
    # ssh's port forward is added at run time (try-vm.sh), so two checkouts' guests never collide.
  };

  users.users.andrew = {
    isNormalUser = true;
    uid = 1000;
    home = "/home/andrew";
    shell = pkgs.zsh;
    initialPassword = "andrew";
    extraGroups = [
      "wheel"
      "video"
      "input"
    ];
  };
  programs.zsh.enable = true;
  security.sudo.wheelNeedsPassword = false;

  hardware.graphics.enable = true;
  security.polkit.enable = true;
  # Arch has it from pacman; the home's dconfSettings step fails the activation without it
  programs.dconf.enable = true;
  # home-manager's activation installs the profile with nix
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  # What ly does on Arch: log andrew in and run the session script.
  services.greetd = {
    enable = true;
    settings.default_session = {
      user = "andrew";
      command = "${pkgs.bash}/bin/bash /home/andrew/.config/hypr/scripts/launch_hyprland.sh";
    };
  };
  # the script is the home's, so the profile has to be activated first
  systemd.services.greetd = {
    wants = [ "home-manager-andrew.service" ];
    after = [ "home-manager-andrew.service" ];
  };

  # The public half of a key try-vm.sh makes fresh at `up` arrives in qemu-vm.nix's `shared`
  # directory, which try-vm.sh points at its state through $SHARED_DIR when the guest starts.
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      # the shared directory keeps the host's ownership, which sshd's checks would refuse
      StrictModes = false;
    };
    authorizedKeysFiles = [ "/tmp/shared/authorized_keys" ];
  };
}

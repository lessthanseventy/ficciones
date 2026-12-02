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
    # The display device comes from try-vm.sh (virtio-vga-gl in a window, virtio-vga headless).
    qemu.options = [ ];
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
  programs = {
    zsh.enable = true;
    # arena and the babylon release are Arch builds from the host's share: they ask for /lib64/ld-linux-x86-64.so.2
    nix-ld = {
      enable = true;
      libraries = [
        pkgs.stdenv.cc.cc.lib
        pkgs.zlib
        pkgs.openssl
        pkgs.brotli.lib
        pkgs.zstd
        pkgs.ncurses
        pkgs.libxcrypt-legacy
      ];
    };
    # Arch has dconf from pacman; the home's dconfSettings step fails the activation without it
    dconf.enable = true;
    # the document portal mounts through a setuid fusermount3, which Arch's fuse3 provides
    fuse.enable = true;
  };
  security = {
    sudo.wheelNeedsPassword = false;
    polkit.enable = true;
    # hyprlock's PAM service: the password andrew unlocks it
    pam.services.hyprlock = { };
  };

  hardware.graphics.enable = true;

  # home-manager's activation installs the profile with nix
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  # the script is the home's, so the profile has to be activated first
  systemd.services.greetd = {
    wants = [ "home-manager-andrew.service" ];
    after = [ "home-manager-andrew.service" ];
  };

  # What pacman provides on the laptop that the desktop leans on.
  environment.pathsToLink = [
    "/share/themes"
    "/share/icons"
  ];
  environment.systemPackages = [
    pkgs.ghostty
    pkgs.hyprlock
    pkgs.wireplumber
    # nixpkgs names the theme without the AUR build's "+default" that theme/default.nix asks for
    (pkgs.runCommand "catppuccin-gtk-aur-name" { } ''
      mkdir -p $out/share/themes
      ln -s ${
        pkgs.catppuccin-gtk.override {
          variant = "mocha";
          accents = [ "yellow" ];
        }
      }/share/themes/catppuccin-mocha-yellow-standard "$out/share/themes/catppuccin-mocha-yellow-standard+default"
    '')
    pkgs.papirus-icon-theme
  ];
  networking.networkmanager.enable = true;

  services = {
    # What ly does on Arch: log andrew in and run the session script. initial_session makes a
    # `user` class session, which logind lets lock; default_session's is a greeter's, which it does not,
    # so a Hyprland restarted by greetd in the guest cannot be locked.
    greetd = {
      enable = true;
      settings = rec {
        initial_session = {
          user = "andrew";
          command = "${pkgs.bash}/bin/bash /home/andrew/.config/hypr/scripts/launch_hyprland.sh";
        };
        default_session = initial_session;
      };
    };
    pipewire = {
      enable = true;
      alsa.enable = true;
      pulse.enable = true;
      wireplumber.enable = true;
      # QEMU has no audio device: a null sink gives wpctl a default
      extraConfig.pipewire."50-null-sink"."context.objects" = [
        {
          factory = "adapter";
          args = {
            "factory.name" = "support.null-audio-sink";
            "node.name" = "null-sink";
            "node.description" = "Null Output";
            "media.class" = "Audio/Sink";
            "audio.position" = "FL,FR";
          };
        }
      ];
    };
    upower.enable = true;
    power-profiles-daemon.enable = true;
    gnome.gnome-keyring.enable = true;
    # The public half of a key try-vm.sh makes fresh at `up` arrives in qemu-vm.nix's `shared`
    # directory, which try-vm.sh points at its state through $SHARED_DIR when the guest starts.
    openssh = {
      enable = true;
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        # the shared directory keeps the host's ownership, which sshd's checks would refuse
        StrictModes = false;
      };
      authorizedKeysFiles = [ "/tmp/shared/authorized_keys" ];
    };
  };
}

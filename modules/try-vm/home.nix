# personalbox's home, as the try guest differs from the laptop.
{ config, lib, ... }:
{
  ficciones.desktop.host = "try";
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
      # hyprlock and pidof are the OS's here, where Arch has them in /usr/bin
      hypridle.Service.Environment = lib.mkForce [
        "PATH=${config.home.profileDirectory}/bin:/run/current-system/sw/bin"
      ];
    };
}

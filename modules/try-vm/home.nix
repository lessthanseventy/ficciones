# personalbox's home, as the try guest differs from the laptop.
{ lib, ... }:
{
  ficciones.desktop.host = "try";
  # no key in the guest to decrypt them with
  age.secrets = lib.mkForce { };
}

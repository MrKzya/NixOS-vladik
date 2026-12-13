{ lib, ... }:

{
  imports = lib.optional (builtins.pathExists ./hardware-configuration.local.nix)
    ./hardware-configuration.local.nix;

  networking.hostName = "nixos";
  nixpkgs.hostPlatform = "x86_64-linux";
  hardware.enableRedistributableFirmware = true;

  boot.loader = {
    efi.canTouchEfiVariables = false;
    grub = {
      device = "nodev";
      efiSupport = true;
      efiInstallAsRemovable = true;
      useOSProber = false;
    };
  };
}

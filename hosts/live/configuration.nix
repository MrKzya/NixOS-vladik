{ config, lib, modulesPath, options, pkgs, ... }:

{
  imports = [
    (modulesPath + "/installer/cd-dvd/iso-image.nix")
    (modulesPath + "/profiles/minimal.nix")
  ];

  nixpkgs.hostPlatform = "x86_64-linux";
  networking.hostName = "nixos-vladik-live";
  system.nixos.distroName = "NixOS-vladik";
  system.nixos.label = "Live";
  image.baseName = lib.mkForce "NixOS-vladik-live-x86_64";
  isoImage = {
    volumeID = "NIXOS_VLADIK_LIVE";
    makeEfiBootable = true;
    makeBiosBootable = true;
    makeUsbBootable = true;
    appendToMenuLabel = lib.mkDefault "";
    squashfsCompression = "zstd -Xcompression-level 6";
  };
  specialisation.copy-to-ram.configuration = {
    boot.kernelParams = [ "copytoram" ];
    isoImage.appendToMenuLabel = " (Copy to RAM)";
  };

  boot = {
    kernelParams = [ "rd.systemd.gpt_auto=0" "systemd.gpt_auto=0" ];
    swraid.enable = false;
  };
  swapDevices = [ ];
  zramSwap.enable = false;

  hardware = {
    enableAllHardware = true;
    enableRedistributableFirmware = true;
    cpu.intel.updateMicrocode = true;
    cpu.amd.updateMicrocode = true;
  };

  mySystem = {
    user = "live";
    bluetooth.enable = true;
    desktop.defaultSession = "niri";
    apps = lib.mapAttrs (name: _: {
      enable = builtins.elem name [ "firefox" "kitty" ];
    }) options.mySystem.apps;
    gaming = lib.mapAttrs (_: _: { enable = false; }) options.mySystem.gaming;
    system = lib.mapAttrs (_: _: { enable = false; }) options.mySystem.system;
  };

  services = {
    displayManager.autoLogin = { enable = true; user = "live"; };
    getty.autologinUser = "live";
    openssh.enable = false;
    udisks2.enable = false;
  };

  users.mutableUsers = false;
  users.users.live.hashedPassword = "";
  users.users.root.hashedPassword = "!";
  security.sudo.wheelNeedsPassword = false;
  security.pam.services.dankshell.allowNullPassword = true;
  nix.gc.automatic = false;

  environment.systemPackages = [ pkgs.thunar pkgs.pciutils pkgs.usbutils ];
  xdg = {
    icons.enable = true;
    mime.enable = true;
  };

  home-manager.users.live.xdg.configFile."niri/cfg/keybinds.kdl".text =
    lib.mkForce (import ../../home/niri-keybinds.nix {
      inherit lib;
      cfg = config.mySystem;
      fileManager = "thunar";
    });
}

{ ... }:

{
  networking.hostName = "vladik-vm";
  nixpkgs.hostPlatform = "x86_64-linux";

  mySystem = {
    # Desktop
    desktop = {
      niri.enable = true;
      plasma.enable = false;
      dms.enable = true;
      vicinae.enable = true;
      defaultSession = null;
    };

    # Applications
    apps = {
      firefox.enable = true;
      zen.enable = false;
      telegram.enable = true;
      vesktop.enable = false;
      obsidian.enable = true;
      vscode.enable = true;
      zed.enable = false;
      kitty.enable = true;
      nautilus.enable = true;
      obs.enable = false;
      mpv.enable = false;
      vlc.enable = false;
      karing.enable = true;
      tgProxy.enable = true;
      gpuScreenRecorder.enable = false;
      starship.enable = true;
      fastfetch.enable = true;
      pwgen.enable = true;
      tmux.enable = true;
      playerctl.enable = true;
    };

    # Gaming
    gaming = {
      steam.enable = false;
      heroic.enable = false;
      lutris.enable = false;
      protonupQt.enable = false;
      prismLauncher.enable = false;
      gamemode.enable = false;
      mangohud.enable = false;
    };

    # System tools
    system = {
      flatpak.enable = false;
      development.enable = true;
      appimage.enable = false;
      nixLd.enable = false;
      osProber.enable = true;
    };

    bluetooth.enable = false;
    cursor.size = 24;
    grub.theme = "minegrub";
  };

  boot.loader.grub = {
    efiSupport = true;
    efiInstallAsRemovable = true;
  };
}

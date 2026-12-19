{ config, inputs, lib, pkgs, ... }:

{
  options.mySystem.macbook.adjacentSwipe.enable = lib.mkEnableOption
    "one-column three-finger swipes in Niri";

  config = {
    programs.niri.package = lib.mkIf (config.programs.niri.enable && config.mySystem.macbook.adjacentSwipe.enable)
      inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.niri-macbook;

    systemd.services.display-manager = lib.mkIf config.services.displayManager.ly.enable {
      after = [ "systemd-vconsole-setup.service" ];
      serviceConfig.ExecStartPre = lib.mkAfter [
        "-${pkgs.kbd}/bin/setfont -C /dev/tty${toString config.services.displayManager.ly.settings.tty} ${pkgs.terminus_font}/share/consolefonts/ter-u32n.psf.gz"
      ];
    };
  };
}

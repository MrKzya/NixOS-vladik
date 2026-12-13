{ config, lib, pkgs, ... }:

let
  cfg = config.mySystem.macbook.keyboardBacklight;
  desktop = config.mySystem.desktop;
  backlight = pkgs.writeShellApplication {
    name = "macbook-backlight";
    runtimeInputs = [ pkgs.brightnessctl pkgs.coreutils pkgs.util-linux ];
    text = builtins.readFile ../../scripts/macbook-backlight.sh;
  };
  suspendBacklight = pkgs.writeShellApplication {
    name = "macbook-backlight-after-suspend";
    runtimeInputs = [ pkgs.coreutils config.systemd.package ];
    text = builtins.readFile ../../scripts/macbook-backlight-after-suspend.sh;
  };
  plugin = pkgs.runCommand "macbook-backlight-dms-plugin" { } ''
    mkdir -p "$out"
    cp ${../../configs/dms/macbookBacklight/plugin.json} "$out/plugin.json"
    substitute ${../../configs/dms/macbookBacklight/Backlight.qml} "$out/Backlight.qml" \
      --replace-fail '@backlight@' ${lib.getExe backlight} \
      --replace-fail '@idleEnabled@' ${lib.boolToString cfg.idle.enable}
  '';
in
{
  options.mySystem.macbook.keyboardBacklight = {
    enable = lib.mkEnableOption "MacBook keyboard and display brightness keys" // { default = true; };
    idle.enable = lib.mkEnableOption "60-second keyboard backlight idle timer in DMS" // { default = true; };
  };

  config = lib.mkIf (cfg.enable) {
    environment.systemPackages = [ backlight ];
    systemd.services.systemd-suspend.serviceConfig.ExecStartPost = lib.mkAfter [
      "-${lib.getExe suspendBacklight}"
    ];
    # systemd-backlight normally raises a restored display level of zero.
    services.udev.extraRules = ''
      SUBSYSTEM=="backlight", KERNEL=="intel_backlight", ENV{ID_BACKLIGHT_CLAMP}="0"
    '';
    programs.dux-shell.plugins.macbookBacklight = lib.mkIf (desktop.niri.enable && desktop.dms.enable) {
      src = plugin;
    };
    systemd.user.services.dms = lib.mkIf (desktop.niri.enable && desktop.dms.enable) {
      serviceConfig.ExecStopPost = [ "${lib.getExe backlight} snapshot" ];
    };
  };
}

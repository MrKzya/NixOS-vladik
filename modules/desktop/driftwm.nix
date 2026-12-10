{ config, inputs, lib, pkgs, ... }:

let
  cfg = config.mySystem;
  session = [ "driftwm.service" ];
  bins = lib.makeBinPath [ pkgs.pulseaudio ];
in
lib.mkIf cfg.desktop.driftwm.enable {
  programs.driftwm.enable = true;

  xdg.portal = {
    configPackages = [ config.programs.driftwm.package ];
    extraPortals = [ pkgs.xdg-desktop-portal-gtk pkgs.xdg-desktop-portal-wlr ];
    wlr.enable = true;
  };

  environment.systemPackages = with pkgs; [
    grim slurp swaylock swaynotificationcenter wl-clipboard
  ] ++ lib.optionals cfg.desktop.vicinae.enable [ vicinae ];

  systemd.user.services = {
    driftwm-notifications = {
      description = "DriftWM notification daemon";
      wantedBy = session;
      after = session;
      unitConfig.ConditionEnvironment = "WAYLAND_DISPLAY";
      partOf = session;
      serviceConfig.ExecStart = "${pkgs.swaynotificationcenter}/bin/swaync";
    };
    driftwm-lock = {
      description = "DriftWM session lock";
      wantedBy = session;
      after = session;
      partOf = session;
      unitConfig.ConditionEnvironment = "WAYLAND_DISPLAY";
      serviceConfig.ExecStart = lib.escapeShellArgs [
        (lib.getExe pkgs.swayidle) "-w"
        "lock" "${lib.getExe pkgs.swaylock} -f -c 30272b"
        "before-sleep" "${lib.getExe pkgs.swaylock} -f -c 30272b"
      ];
    };
    driftwm-polkit = {
      description = "DriftWM Polkit authentication agent";
      wantedBy = session;
      after = session;
      unitConfig.ConditionEnvironment = "WAYLAND_DISPLAY";
      partOf = session;
      serviceConfig.ExecStart = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
    };
    driftwm-vicinae = lib.mkIf cfg.desktop.vicinae.enable {
      description = "Vicinae launcher for DriftWM";
      wantedBy = session;
      after = session;
      unitConfig.ConditionEnvironment = "WAYLAND_DISPLAY";
      partOf = session;
      enableDefaultPath = false;
      environment = {
        USE_LAYER_SHELL = "1";
        PATH = "/etc/profiles/per-user/%u/bin:/run/wrappers/bin:/run/current-system/sw/bin:${bins}";
      };
      serviceConfig = {
        ExecStart = "${lib.getExe pkgs.vicinae} server";
        Restart = "on-failure";
        RestartSec = 2;
      };
    };
  };

  home-manager.sharedModules = [
    inputs.driftwm.homeModules.driftwm
    ../../home/driftwm.nix
  ];
}

{ config, inputs, lib, pkgs, ... }:

let
  cfg = config.mySystem;
  session = [ "driftwm.service" ];
  power = cfg.laptopPower or null;
  laptop = power != null && power.enable;
  backlight = cfg.macbook.keyboardBacklight.enable or false;
  lock = "${lib.getExe pkgs.swaylock} -f -c 30272b";
  backlightCommand = "/run/current-system/sw/bin/macbook-backlight";
  onBattery = pkgs.writeShellScript "driftwm-on-battery" ''
    if [[ $("${config.systemd.package}/bin/busctl" --system get-property \
      org.freedesktop.UPower /org/freedesktop/UPower org.freedesktop.UPower OnBattery) == 'b true' ]]; then
      exec "$@"
    fi
  '';
  outputPower = "${lib.getExe pkgs.wlopm} --off \"*\"";
  outputWake = "${lib.getExe pkgs.wlopm} --on \"*\"";
  bins = lib.makeBinPath [ pkgs.pulseaudio ];
  dashboard = pkgs.runCommand "driftwm-dashboard" { } ''
    mkdir -p "$out"
    cp -R ${inputs.driftwm}/extras/quickshell/. "$out/"
    chmod u+w "$out/Theme.qml"
    substituteInPlace "$out/Theme.qml" \
      --replace-fail '"#0a0a0a"' '"#f5e6df"' \
      --replace-fail '"#3a3a3a"' '"#bf9fa2"' \
      --replace-fail '"#ffffff"' '"#392d32"' \
      --replace-fail '"#2a2a2a"' '"#d9bfc1"'
  '';
  xremap = lib.getExe pkgs.xremap.wlroots;
  shortcuts = pkgs.writeText "driftwm-xremap.json" (builtins.toJSON {
    keymap = import ../hardware/macbook-app-keymap.nix { inherit lib; };
  });
in
lib.mkIf cfg.desktop.driftwm.enable {
  programs.driftwm.enable = true;
  services.upower.enable = true;
  security.pam.services.swaylock = { };

  security.wrappers.driftwm-xremap = lib.mkIf (cfg.macbook.macOSKeybindings.enable or false) {
    source = xremap;
    owner = cfg.user;
    group = "macbook-remap";
    permissions = "u+rx,g+x,g-rw,o-rwx";
    setgid = true;
  };

  xdg.portal = {
    configPackages = [ config.programs.driftwm.package ];
    extraPortals = [ pkgs.xdg-desktop-portal-gtk pkgs.xdg-desktop-portal-wlr ];
    wlr.enable = true;
  };

  environment.systemPackages = with pkgs; [
    grim slurp swaylock swaynotificationcenter wl-clipboard
  ];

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
      serviceConfig.ExecStart = lib.escapeShellArgs ([
        (lib.getExe pkgs.swayidle) "-w"
        "lock" lock
        "before-sleep" (lib.optionalString backlight "${backlightCommand} snapshot; " + lock)
      ] ++ lib.optionals backlight [
        "after-resume" "${backlightCommand} wake"
      ] ++ lib.optionals laptop ([
        "timeout" (toString power.batteryDisplaySeconds) "${onBattery} ${outputPower}" "resume" outputWake
        "timeout" (toString power.acDisplaySeconds) outputPower "resume" outputWake
        "timeout" (toString (power.batteryDisplaySeconds + power.lockDelaySeconds)) "${onBattery} ${lock}"
        "timeout" (toString (power.acDisplaySeconds + power.lockDelaySeconds)) lock
      ] ++ lib.optionals power.suspend.enable [
        "timeout" (toString power.batterySuspendSeconds)
        "${onBattery} ${config.systemd.package}/bin/systemctl --no-block suspend"
      ]));
    };
    driftwm-polkit = {
      description = "DriftWM Polkit authentication agent";
      wantedBy = session;
      after = session;
      unitConfig.ConditionEnvironment = "WAYLAND_DISPLAY";
      partOf = session;
      serviceConfig.ExecStart = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
    };
    driftwm-dashboard = {
      description = "DriftWM home dashboard";
      wantedBy = session;
      after = session;
      partOf = session;
      unitConfig.ConditionEnvironment = "WAYLAND_DISPLAY";
      path = with pkgs; [
        bash brightnessctl coreutils glib.bin networkmanager swaylock swaynotificationcenter systemd
        config.programs.driftwm.package
      ];
      serviceConfig = {
        Environment = "QT_QPA_PLATFORM=wayland";
        ExecStart = "${lib.getExe pkgs.quickshell} --path ${dashboard}";
        Restart = "on-failure";
        RestartSec = 2;
      };
    };
    driftwm-shortcuts = lib.mkIf (cfg.macbook.macOSKeybindings.enable or false) {
      description = "MacBook editing shortcuts for DriftWM";
      wantedBy = session;
      after = session ++ lib.optional cfg.desktop.niri.enable "macbook-shortcuts.service";
      conflicts = lib.optional cfg.desktop.niri.enable "macbook-shortcuts.service";
      partOf = session;
      unitConfig = {
        ConditionUser = cfg.user;
        ConditionEnvironment = "WAYLAND_DISPLAY";
        StartLimitIntervalSec = 30;
        StartLimitBurst = 3;
      };
      serviceConfig = {
        ExecStartPre = "${xremap} --validate-config ${shortcuts}";
        ExecStart = "${config.security.wrapperDir}/driftwm-xremap --watch=device --no-window-logging --allow-launch=false ${shortcuts}";
        Restart = "on-failure";
        RestartSec = 2;
      };
    };
    driftwm-vicinae = lib.mkIf cfg.desktop.vicinae.enable {
      description = "Vicinae launcher for DriftWM";
      wantedBy = session;
      after = session ++ lib.optional cfg.desktop.niri.enable "vicinae.service";
      conflicts = lib.optional cfg.desktop.niri.enable "vicinae.service";
      unitConfig.ConditionEnvironment = "WAYLAND_DISPLAY";
      partOf = session;
      enableDefaultPath = false;
      environment = {
        QT_QPA_PLATFORM = "wayland";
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

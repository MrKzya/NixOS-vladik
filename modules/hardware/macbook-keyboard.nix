{ config, lib, pkgs, ... }:

let
  cfg = config.mySystem.macbook.macOSKeybindings;
  niri = cfg.enable && config.mySystem.desktop.niri.enable;
  driftwm = cfg.enable && config.mySystem.desktop.driftwm.enable;
  plasma = cfg.enable && config.mySystem.desktop.plasma.enable;
  group = "macbook-remap";
  upstream = lib.getExe pkgs.xremap.niri;
  internalName = "Apple Inc. Apple Internal Keyboard / Trackpad";
  internalDevice = "/dev/input/macbook-internal-keyboard";
  fnDevice = if cfg.fnDevice == null || cfg.fnDevice == internalName then internalDevice else cfg.fnDevice;
  hasFn = pkgs.writeShellScript "macbook-keyboard-has-fn" ''
    # Kernel sysfs key bitmap, most significant machine word first (x86_64).
    read -r -a bits < "/sys$1/device/capabilities/key" || exit 1
    key=${if cfg.fnKey == "KEY_WAKEUP" then "143" else "464"}
    wordIndex=$((''${#bits[@]} - 1 - key / 64))
    (( wordIndex >= 0 )) || exit 1
    word=''${bits[wordIndex]}
    lowWord=''${bits[-1]}
    # Require KEY_A and KEY_SPACE on the same device as Fn.
    [[ $lowWord =~ ^[[:xdigit:]]+$ ]] || exit 1
    (( ((16#$lowWord >> 30) & 1) && ((16#$lowWord >> 57) & 1) )) || exit 1
    [[ $word =~ ^[[:xdigit:]]+$ ]] && (( (16#$word >> (key % 64)) & 1 ))
  '';
  kwin = lib.getExe pkgs.xremap.kde;
  kwinUnit = [ "plasma-kwin_wayland.service" ];
  plasmaMapping = pkgs.writeText "macbook-plasma-xremap.json" (builtins.toJSON {
    keymap = import ./macbook-app-keymap.nix { inherit lib; search = true; };
  });
  mapping = pkgs.writeText "macbook-xremap.json" (builtins.toJSON {
    keymap = import ./macbook-app-keymap.nix { inherit lib; };
    modmap = lib.optional (cfg.fnKey != null) {
      name = "Fn tap on the verified internal keyboard";
      device.only = [ fnDevice ];
      remap.${cfg.fnKey} = {
        tap = "F24";
        hold = cfg.fnKey;
        tap_timeout_millis = 180;
        hold_threshold_millis = 0;
      };
    };
  });
in
{
  options.mySystem.macbook.macOSKeybindings = {
    enable = lib.mkEnableOption "MacBook Command shortcuts in supported graphical sessions";
    fnKey = lib.mkOption {
      type = lib.types.nullOr (lib.types.enum [ "KEY_FN" "KEY_WAKEUP" ]);
      default = "KEY_FN";
      description = "Fn evdev event measured on the active T2 driver.";
    };
    fnDevice = lib.mkOption {
      type = lib.types.nullOr lib.types.nonEmptyStr;
      default = null;
      description = "Optional override for the persistent internal keyboard device. Null selects the verified device via udev.";
    };
  };

  config = lib.mkMerge [
    (lib.mkIf (niri || driftwm || plasma) {
      users.groups.${group} = { };
      boot.kernelModules = [ "uinput" ];
      services.udev.extraRules = ''
        SUBSYSTEM=="input", KERNEL=="event*", ENV{ID_INPUT_KEYBOARD}=="1", GROUP="${group}", MODE="0660"
        ${lib.optionalString niri ''
          SUBSYSTEM=="input", KERNEL=="event*", ENV{ID_INPUT_KEYBOARD}=="1", ENV{ID_INPUT_TOUCHPAD}!="1", ATTRS{name}=="${internalName}", PROGRAM=="${hasFn} %p", SYMLINK+="input/macbook-internal-keyboard"
        ''}
        SUBSYSTEM=="misc", KERNEL=="uinput", GROUP="${group}", MODE="0660", OPTIONS+="static_node=uinput"
      '';
    })
    (lib.mkIf niri {
      # hid_apple's media-first mode leaves F1–F12 available while Fn is held.
      boot.extraModprobeConfig = "options hid_apple fnmode=1";
      security.wrappers.macbook-xremap = {
        source = upstream;
        owner = config.mySystem.user;
        inherit group;
        # Linux requires S_IXGRP for setgid on exec; membership is confined to this wrapper.
        permissions = "u+rx,g+x,g-rw,o-rwx";
        setgid = true;
      };
      systemd.user.services.macbook-shortcuts = {
        description = "MacBook app shortcuts for Niri";
        wantedBy = [ "niri.service" ];
        after = [ "niri.service" ];
        partOf = [ "niri.service" ];
        unitConfig = {
          ConditionUser = config.mySystem.user;
          ConditionEnvironment = "NIRI_SOCKET";
          StartLimitIntervalSec = 30;
          StartLimitBurst = 3;
        };
        serviceConfig = {
          ExecStartPre = "${upstream} --validate-config ${mapping}";
          ExecStart = "${config.security.wrapperDir}/macbook-xremap --watch=device --no-window-logging --allow-launch=false ${mapping}";
          Restart = "on-failure";
          RestartSec = 2;
        };
      };
    })
    (lib.mkIf plasma {
      security.wrappers.plasma-xremap = {
        source = kwin;
        owner = config.mySystem.user;
        inherit group;
        permissions = "u+rx,g+x,g-rw,o-rwx";
        setgid = true;
      };
      systemd.user.services.macbook-plasma-shortcuts = {
        description = "MacBook app shortcuts for Plasma";
        wantedBy = kwinUnit;
        after = kwinUnit;
        partOf = kwinUnit;
        conflicts = lib.optional niri "macbook-shortcuts.service"
          ++ lib.optional driftwm "driftwm-shortcuts.service";
        unitConfig.ConditionUser = config.mySystem.user;
        serviceConfig = {
          Environment = "TMPDIR=%t";
          ExecStartPre = [
            "${config.systemd.package}/bin/busctl --user --timeout=2 introspect org.kde.KWin /Scripting org.kde.kwin.Scripting"
            "${kwin} --validate-config ${plasmaMapping}"
          ];
          ExecStart = "${config.security.wrapperDir}/plasma-xremap --desktop kde --watch=device --no-window-logging --allow-launch=false ${plasmaMapping}";
          Restart = "on-failure";
          RestartSec = 2;
        };
      };
    })
  ];
}

{ pkgs, hosts, systems, niri-macbook }:

let
  inherit (pkgs) lib;
  home = cfg: cfg.home-manager.users.${cfg.mySystem.user};
  packageNames = cfg: map lib.getName (cfg.environment.systemPackages ++ (home cfg).home.packages);
  keybinds = cfg: (home cfg).xdg.configFile."niri/cfg/keybinds.kdl".text;

  windowBindings = cfg:
    let
      lines = map lib.trim (lib.splitString "\n" (keybinds cfg));
      bound = key: action: lib.any (line:
        lib.hasPrefix "${key} " line && lib.hasInfix "hotkey-overlay-title=" line
        && lib.hasSuffix "{ ${action}; }" line) lines;
    in
    lib.all lib.id (lib.mapAttrsToList bound {
      "Mod+Alt+Left" = "consume-or-expel-window-left";
      "Mod+Alt+Right" = "consume-or-expel-window-right";
      "Mod+Alt+Comma" = "consume-window-into-column";
      "Mod+Alt+Period" = "expel-window-from-column";
      "Mod+Alt+Up" = "focus-window-up-or-bottom";
      "Mod+Alt+Down" = "focus-window-down-or-top";
      "Mod+Ctrl+R" = "switch-preset-column-width";
      "Mod+Ctrl+Shift+R" = "switch-preset-window-height";
      "Mod+0" = ''set-column-width "50%"'';
      "Mod+Shift+0" = "reset-window-height";
    });

  checkDesktop = cfg:
    let
      desktop = cfg.mySystem.desktop;
      graphical = desktop.niri.enable || desktop.plasma.enable || desktop.driftwm.enable;
      sessions = cfg.services.displayManager.sessionData.sessionNames or [ ];
      niriDms = desktop.niri.enable && desktop.dms.enable;
      niriVicinae = desktop.niri.enable && desktop.vicinae.enable;
      driftVicinae = desktop.driftwm.enable && desktop.vicinae.enable;
    in
    (builtins.elem "niri" sessions == desktop.niri.enable)
    && (builtins.elem "plasma" sessions == desktop.plasma.enable)
    && (builtins.elem "driftwm" sessions == desktop.driftwm.enable)
    && ((cfg.systemd.user.services ? driftwm-vicinae) == (desktop.driftwm.enable && desktop.vicinae.enable))
    && (!desktop.driftwm.enable || cfg.systemd.user.services.driftwm-notifications.wantedBy == [ "driftwm.service" ])
    && (cfg.services.displayManager.ly.enable == graphical)
    && (cfg.systemd.defaultUnit == (if graphical then "graphical.target" else "multi-user.target"))
    && (cfg.programs.dux-shell.enable == niriDms)
    && (cfg.programs.dux-search.enable == niriDms)
    && ((cfg.systemd.user.services ? vicinae) == niriVicinae)
    && ((cfg.systemd.user.services ? niri-polkit) == (desktop.niri.enable && !desktop.dms.enable))
    && (!niriDms || cfg.systemd.user.services.dms.wantedBy == [ "niri.service" ])
    && (!niriVicinae || (
      cfg.systemd.user.services.vicinae.wantedBy == [ "niri.service" ]
      && lib.hasPrefix "/etc/profiles/per-user/%u/bin:" cfg.systemd.user.services.vicinae.environment.PATH
      && lib.hasSuffix "/bin" cfg.systemd.user.services.vicinae.environment.PATH
    ))
    && ((home cfg).home.activation ? seedVicinae == (niriVicinae || driftVicinae))
    && (builtins.elem "nodejs" (map lib.getName cfg.environment.systemPackages) == (niriVicinae || driftVicinae))
    && ((home cfg).home.activation ? applyDmsWallpaperDefault == niriDms)
    && (!desktop.driftwm.enable || (
      cfg.systemd.user.services.driftwm-lock.partOf == [ "driftwm.service" ]
      && cfg.systemd.user.services.driftwm-dashboard.partOf == [ "driftwm.service" ]
      && cfg.systemd.user.services.driftwm-polkit.partOf == [ "driftwm.service" ]
      && cfg.xdg.portal.wlr.enable && cfg.services.pipewire.pulse.enable
      && cfg.security.pam.services ? swaylock
    ))
    && ((cfg.environment.etc ? "xdg/kxkbrc") == desktop.plasma.enable)
    && ((home cfg).xdg.dataFile ? "wallpapers/Next/metadata.json" == desktop.plasma.enable);

  evaluate = modules: (hosts.vm.extendModules { inherit modules; }).config;
  desktopCase = settings:
    evaluate [{ mySystem.desktop = lib.mkForce ({
      niri.enable = true;
      plasma.enable = false;
      dms.enable = true;
      vicinae.enable = true;
      defaultSession = null;
    } // settings); }];

  macbook = hosts.macbook.config;
  thinkpad = hosts.thinkpad.config;
  live = systems.live.config;
  experiment = systems.macbook-suspend-test.config;
  wakeRule = builtins.filter (lib.hasInfix "0x4488")
    (lib.splitString "\n" experiment.services.udev.extraRules);
  macCase = overrides: (hosts.macbook.extendModules {
    modules = [ { mySystem.desktop = lib.mkForce ({
      niri.enable = false;
      driftwm.enable = false;
      plasma.enable = false;
      dms.enable = true;
      vicinae.enable = true;
      defaultSession = null;
    } // overrides); } ];
  }).config;
  macNiri = macCase { niri.enable = true; };
  macDrift = macCase { driftwm.enable = true; };
  macPlasma = macCase { plasma.enable = true; };
  macAll = macCase { niri.enable = true; driftwm.enable = true; plasma.enable = true; };
  renamed = (hosts.macbook.extendModules {
    modules = [ { mySystem.user = lib.mkForce "fixtureuser"; } ];
  }).config;
  driftKeys = cfg: (home cfg).wayland.windowManager.driftwm.settings.keybindings;
  power = cfg: import ../modules/power/dms-settings.nix cfg.mySystem.laptopPower;
  macNoRemap = (hosts.macbook.extendModules {
    modules = [ { mySystem.macbook.macOSKeybindings.enable = lib.mkForce false; } ];
  }).config;
  macWithKey = key: (hosts.macbook.extendModules {
    modules = [ { mySystem.macbook.macOSKeybindings = {
      fnKey = key;
      fnDevice = "fixture keyboard";
    }; } ];
  }).config;
  macWithFn = macWithKey "KEY_FN";
  macWithoutSuspend = (hosts.macbook.extendModules {
    modules = [ { mySystem.laptopPower.suspend.enable = lib.mkForce false; } ];
  }).config;

  cases = {
    niri = desktopCase { };
    plasma = desktopCase { niri.enable = false; plasma.enable = true; };
    both = desktopCase { plasma.enable = true; defaultSession = "plasma"; };
    driftwm = desktopCase { niri.enable = false; driftwm.enable = true; };
    niriDrift = desktopCase { driftwm.enable = true; };
    driftNoVicinae = desktopCase { niri.enable = false; driftwm.enable = true; vicinae.enable = false; };
    driftNoApps = (hosts.vm.extendModules {
      modules = [
        { mySystem.desktop = { niri.enable = lib.mkForce false; driftwm.enable = true; }; }
        ({ options, ... }: {
          mySystem.apps = lib.mapAttrs (_: _: { enable = lib.mkForce false; }) options.mySystem.apps;
        })
      ];
    }).config;
    tty = desktopCase { niri.enable = false; };
    noVicinae = desktopCase { vicinae.enable = false; };
    noDms = desktopCase { dms.enable = false; };
    steam = evaluate [{ mySystem.gaming.steam.enable = lib.mkForce true; }];
    zen = evaluate [{ mySystem.apps.zen.enable = lib.mkForce true; }];
    noApps = evaluate [({ options, ... }: {
      mySystem.apps = lib.mapAttrs (_: _: { enable = lib.mkForce false; }) options.mySystem.apps;
      mySystem.gaming = lib.mapAttrs (_: _: { enable = lib.mkForce false; }) options.mySystem.gaming;
      mySystem.system = lib.mapAttrs (_: _: { enable = lib.mkForce false; }) options.mySystem.system;
    })];
  };

  test = name: ok:
    assert lib.assertMsg ok "Failed component check: ${name}";
    pkgs.runCommand name { } ''touch "$out"'';

  validateNiri = name: cfg:
    let
      files = lib.filterAttrs (path: _: lib.hasPrefix "niri/" path) (home cfg).xdg.configFile;
      stage = path: file: ''install -Dm644 ${file.source} ${lib.escapeShellArg path}'';
    in
    pkgs.runCommand "niri-${name}-validate" { nativeBuildInputs = [ pkgs.niri ]; } ''
      ${lib.concatStringsSep "\n" (lib.mapAttrsToList stage files)}
      niri validate --config "$PWD/niri/config.kdl"
      touch "$out"
    '';
in
{
  live = test "live-invariants" (
    live.isoImage.makeEfiBootable && live.isoImage.makeBiosBootable && live.isoImage.makeUsbBootable
    && live.boot.initrd.systemd.services.copytoram.unitConfig.ConditionKernelCommandLine == "copytoram"
    && builtins.elem "copytoram" live.specialisation.copy-to-ram.configuration.boot.kernelParams
    && !builtins.elem "copytoram" live.boot.kernelParams
    && live.fileSystems."/".fsType == "tmpfs" && live.swapDevices == [ ]
    && !live.services.udisks2.enable && !live.services.openssh.enable
    && !live.services.displayManager.ly.enable && live.services.greetd.enable
    && live.services.greetd.settings.initial_session.user == "live"
    && live.services.greetd.settings.initial_session.command == "${live.programs.niri.package}/bin/niri-session"
    && live.users.users.live.shell == live.programs.fish.package
    && live.users.users.live.initialPassword == null && live.users.users.live.initialHashedPassword == null
    && live.users.users.live.openssh.authorizedKeys.keys == [ ]
    && live.users.users.root.hashedPassword == "!" && !live.isoImage.includeSystemBuildDependencies
    && live.programs.niri.package.outPath != pkgs.niri.outPath
    && live.programs.niri.package.version == pkgs.niri.version
    && live.systemd.user.services.dms.wantedBy == [ "niri.service" ]
    && live.systemd.user.services.vicinae.wantedBy == [ "niri.service" ]
    && lib.hasInfix ''spawn "thunar"'' (keybinds live)
    && lib.hasInfix ''spawn "firefox"'' (keybinds live)
    && !live.mySystem.desktop.driftwm.enable && !live.mySystem.desktop.plasma.enable
    && lib.all (pkg: !(builtins.elem pkg (packageNames live))) [ "karing" "netbird" "steam" "vscode" ]
  );

  macbook-kernels = test "macbook-kernel-isolation" (
    macbook.boot.kernelPackages.kernel.version == "6.18.35"
    && experiment.boot.kernelPackages.kernel.modDirVersion == "7.3.8"
    && macbook.boot.kernelPackages.kernel.outPath == "/nix/store/h38jyjhvrhmn0jyf6rf3rg6cxx7h79bd-linux-t2-6.18.35"
    # Cache availability depends on the exact outputs, including the wireless patch input.
    && map (pkg: pkg.outPath) experiment.system.build.kait2enBinaries == [
      "/nix/store/iwhz3dp3zggsp4i62a42rcpp40v1a03b-linux-7.3.8"
      "/nix/store/ppdssd1izpm93z0sggc9cva6w063hdkb-linux-7.3.8-modules"
      "/nix/store/bnfn316i98x2nhl875bcsps06v91mk81-apple-t2-bridge-0.1"
      "/nix/store/f6h9h2bg7ygzwka055li2z2jy64qsxlq-t2touchbar-0.1"
      "/nix/store/fmvmvv04a3qa61i6s624f4csbhj1cql3-t2smc-0.1"
      "/nix/store/5sc3x454y510zh22l13893xinpfidk4r-t2sbs-0.1"
      "/nix/store/xghz3231hwvn8xhadq7zrjlkp86pabas-t2_trackpad_actuator-0.01"
      "/nix/store/f2bycyw2v63d2qphm32m0fgzfmhibwf9-t2_precision_trackpad-0.01"
      "/nix/store/ycb9db9rrz6p542ssa734xxa7s9pxv2j-kait2en-wireless-7.3.8"
    ]
    && lib.all (name: builtins.elem name experiment.boot.initrd.kernelModules)
      [ "apple-t2-bridge" "apple-t2-vhci-hcd" "t2hid" "t2smc" "t2sbs" ]
    && !builtins.elem "apple-bce" experiment.boot.initrd.kernelModules
    && lib.any (lib.hasInfix "macbook-wake /sys pre") experiment.systemd.services.systemd-suspend.serviceConfig.ExecStartPre
    && lib.any (lib.hasInfix "macbook-wake /sys post") experiment.systemd.services.systemd-suspend.serviceConfig.ExecStartPost
    && lib.any (lib.hasInfix "macbook-backlight-after-suspend") experiment.systemd.services.systemd-suspend.serviceConfig.ExecStartPost
    && builtins.length wakeRule == 1
    && lib.all (token: lib.hasInfix token (builtins.head wakeRule))
      [ ''ACTION=="add|change"'' ''SUBSYSTEM=="ieee80211"'' ''DRIVERS=="brcmfmac"''
        ''ATTRS{vendor}=="0x14e4"'' ''ATTRS{device}=="0x4488"'' ''ATTR{device/power/wakeup}="disabled"'' ]
    && lib.all (host: !lib.hasInfix "0x4488" host.config.services.udev.extraRules)
      (builtins.attrValues (removeAttrs systems [ "macbook-suspend-test" ]))
  );

  wake-rule = pkgs.runCommand "verify-wifi-rule" { nativeBuildInputs = [ pkgs.systemd ]; } ''
    cp ${pkgs.writeText "wifi.rules" (lib.concatLines wakeRule)} 99-wifi.rules
    udevadm verify 99-wifi.rules
    bash ${./test-macbook-wake.sh} ${./macbook-wake.sh}
    touch "$out"
  '';

  niri-package = test "niri-package-identity" (
    experiment.programs.niri.package.drvPath == niri-macbook.drvPath
      && live.programs.niri.package.drvPath == niri-macbook.drvPath
  );

  niri-swipe = pkgs.runCommand "niri-swipe-tests" {
    nativeBuildInputs = [ pkgs.patch pkgs.rustc pkgs.stdenv.cc ];
  } ''
    cp -R ${pkgs.niri.src}/src .
    chmod -R u+w src
    patch --batch --fuzz=0 -p1 < ${../modules/hardware/patches/niri-adjacent-swipe.patch}
    rustc --edition 2021 --test src/input/column_swipe.rs -o swipe-test
    ./swipe-test
    touch "$out"
  '';

  components = test "component-invariants" (lib.all (name:
    let cfg = hosts.${name}.config;
    in checkDesktop cfg
      && cfg.specialisation == { }
      && builtins.elem "python3" (packageNames cfg)
      && ((cfg.systemd.user.services ? macbook-shortcuts) ==
        (name == "macbook" && cfg.mySystem.desktop.niri.enable && cfg.mySystem.macbook.macOSKeybindings.enable))
      && ((cfg.mySystem ? laptopPower) == builtins.elem name [ "macbook" "thinkpad" ])
      && ((cfg.users.users.${cfg.mySystem.user}.initialPassword == "vm-only") == (name == "vm" && !(builtins.pathExists ../hosts/vm/installer.local.nix)))
      && (cfg.virtualisation.vmware.guest.enable == (name == "vmware"))
      && (name != "vmware" || !(cfg.virtualisation ? fileSystems))
      && (builtins.elem "apple-bce" cfg.boot.initrd.kernelModules == (name == "macbook"))
      && lib.all (pkg: !(builtins.elem pkg (packageNames cfg))) [ "noctalia" "noctalia-shell" ]
  ) (builtins.attrNames hosts));

  desktop-matrix = test "desktop-matrix" (
    lib.all checkDesktop (builtins.attrValues cases)
    && lib.all checkDesktop [ macNiri macDrift macPlasma macAll renamed ]
    && (driftKeys cases.driftNoVicinae)."mod+space" == "none"
    && lib.all (key: (driftKeys cases.driftNoApps).${key} == "none") [ "mod+b" "mod+e" "mod+return" "XF86AudioPlay" ]
    && cases.driftwm.services.displayManager.defaultSession == "driftwm"
    && macbook.services.displayManager.defaultSession == "niri"
    && cases.both.services.displayManager.defaultSession == "plasma"
    && !cases.plasma.programs.steam.enable
    && !cases.plasma.hardware.graphics.enable32Bit
    && !cases.tty.services.pipewire.enable
    && !cases.tty.services.displayManager.enable
    && cases.steam.programs.steam.enable
    && !cases.steam.services.desktopManager.plasma6.enable
    && cases.steam.hardware.graphics.enable32Bit
    && !cases.niri.hardware.graphics.enable32Bit
    && lib.hasInfix ''spawn "firefox"'' (keybinds cases.niri)
    && lib.hasInfix ''spawn "zen-beta"'' (keybinds cases.zen)
    && lib.hasInfix ''spawn "wpctl"'' (keybinds cases.noDms)
    && lib.all (pkg: !(builtins.elem pkg (packageNames cases.noApps)))
      [ "firefox" "zen-beta" "nautilus" "kitty" "vscode" "starship" "fastfetch" "steam" ]
  );

  macbook-desktops = test "macbook-desktops" (
    !(macNiri.systemd.user.services ? driftwm-shortcuts)
    && !(macDrift.systemd.user.services ? macbook-shortcuts)
    && !(macPlasma.systemd.user.services ? macbook-shortcuts)
    && macPlasma.systemd.user.services.macbook-plasma-shortcuts.partOf == [ "plasma-kwin_wayland.service" ]
    && macAll.systemd.user.services.macbook-plasma-shortcuts.conflicts
      == [ "macbook-shortcuts.service" "driftwm-shortcuts.service" ]
    && macAll.systemd.user.services.driftwm-shortcuts.conflicts == [ "macbook-shortcuts.service" ]
    && !(macNoRemap.systemd.user.services ? driftwm-shortcuts)
    && ((driftKeys macNoRemap)."mod+s" or null) == null
    && renamed.security.wrappers.driftwm-xremap.owner == "fixtureuser"
    && (home renamed).home.homeDirectory == "/home/fixtureuser"
    && lib.hasInfix "Mod+Alt+C " (keybinds macNiri)
    && lib.all (key: (driftKeys macDrift).${key} == "none") [ "mod+a" "mod+c" "mod+s" "mod+t" "mod+w" ]
    && (driftKeys macDrift)."mod+f" == "toggle-fullscreen"
    && (driftKeys macDrift).XF86KbdBrightnessUp == "spawn macbook-backlight up"
    && lib.elem "macbook-backlight" (map lib.getName macPlasma.environment.systemPackages)
    && lib.hasInfix "suspend" macDrift.systemd.user.services.driftwm-lock.serviceConfig.ExecStart
    && lib.hasInfix " --off " macDrift.systemd.user.services.driftwm-lock.serviceConfig.ExecStart
    && macDrift.services.logind.settings.Login.HandleLidSwitch == "suspend"
    && !(macDrift.systemd.user.services ? dms)
  );

  macbook-shortcut-configs = let
    rules = search: pkgs.writeText "macbook-shortcuts.json" (builtins.toJSON {
      keymap = import ../modules/hardware/macbook-app-keymap.nix { inherit lib search; };
    });
  in pkgs.runCommand "macbook-shortcut-configs" { } ''
    ${lib.getExe pkgs.xremap.niri} --validate-config ${rules false}
    ${lib.getExe pkgs.xremap.wlroots} --validate-config ${rules false}
    ${lib.getExe pkgs.xremap.kde} --validate-config ${rules true}
    touch "$out"
  '';

  niri-optional-bindings = validateNiri "optional-bindings" (evaluate [{
    mySystem = {
      desktop = {
        dms.enable = lib.mkForce false;
        vicinae.enable = lib.mkForce false;
      };
      apps = {
        firefox.enable = lib.mkForce false;
        zen.enable = lib.mkForce false;
        kitty.enable = lib.mkForce false;
        nautilus.enable = lib.mkForce false;
        playerctl.enable = lib.mkForce false;
      };
    };
  }]);

  laptop-power = test "laptop-power-and-keyboard" (
    ((power macbook).batterySuspendTimeout == 900)
    && ((power macbook).acSuspendTimeout == 0)
    && ((power thinkpad).batterySuspendTimeout == 900)
    && ((power thinkpad).acSuspendTimeout == 0)
    && ((power thinkpad).batteryMonitorTimeout == 120)
    && ((power thinkpad).acMonitorTimeout == 600)
    && ((power thinkpad).batteryLockTimeout == 420)
    && ((power thinkpad).acLockTimeout == 900)
    && macbook.systemd.sleep.settings.Sleep.AllowSuspend
    && lib.any (lib.hasInfix "macbook-backlight-after-suspend")
        (macbook.systemd.services.systemd-suspend.serviceConfig.ExecStartPost or [ ])
    && !lib.any (lib.hasInfix "macbook-backlight-after-suspend")
        (thinkpad.systemd.services.systemd-suspend.serviceConfig.ExecStartPost or [ ])
    && macbook.services.logind.settings.Login.HandleLidSwitchExternalPower == "suspend"
    && macbook.services.logind.settings.Login.IdleAction == "ignore"
    && !macWithoutSuspend.systemd.sleep.settings.Sleep.AllowSuspend
    && ((power macWithoutSuspend).batterySuspendTimeout == 0)
    && macWithoutSuspend.services.logind.settings.Login.HandleLidSwitch == "ignore"
    && !(macbook.systemd.user.services ? swayidle)
    && !(thinkpad.systemd.user.services ? swayidle)
    && (macbook.security.wrappers.macbook-xremap.permissions == "u+rx,g+x,g-rw,o-rwx")
    && macbook.systemd.user.services.macbook-shortcuts.unitConfig.StartLimitBurst == 3
    && lib.hasInfix "Mod+Space repeat=false" (keybinds macbook)
    && lib.hasInfix "Mod+O                               repeat=false { toggle-overview; }" (keybinds macbook)
    && lib.hasInfix "Mod+Tab { next-window; }" (keybinds macbook)
    && lib.all (host: !host.config.programs.niri.enable || windowBindings host.config)
      (builtins.attrValues systems)
    && lib.hasInfix "Mod+Alt+TAB" (keybinds macbook)
    && lib.hasInfix "F24 repeat=false" (keybinds macbook)
    && lib.hasInfix "F24 repeat=false" (keybinds macWithFn)
    && lib.hasInfix ''spawn "macbook-backlight" "display-up"'' (keybinds macbook)
    && !lib.hasInfix ''spawn "macbook-backlight"'' (keybinds cases.niri)
    && lib.hasInfix "/-     XF86WakeUp" (keybinds (macWithKey "KEY_WAKEUP"))
    && !(macNoRemap.systemd.user.services ? macbook-shortcuts)
    && !lib.hasInfix "Mod+Space repeat=false" (keybinds macNoRemap)
    && !lib.hasInfix "Mod+Space repeat=false" (keybinds cases.niri)
  );

  laptop-power-fixtures = pkgs.runCommand "laptop-power-fixtures" { nativeBuildInputs = [ pkgs.bash pkgs.jq pkgs.python3 ]; } ''
    bash ${../.}/scripts/test-laptop-power.sh
    python3 ${../.}/scripts/test-power-audit.py
    touch "$out"
  '';

  niri-live = validateNiri "live" live;
  niri-macbook-suspend-test = validateNiri "macbook-suspend-test" experiment;
  niri-macbook-fn = validateNiri "macbook-fn" macWithFn;
  tg-ws-proxy = pkgs.callPackage ../pkgs/tg-ws-proxy.nix { };

  python-path = pkgs.runCommand "python-on-path" { nativeBuildInputs = [ pkgs.python3 ]; } ''
    python --version
    python3 --version
    printf '%s\n' 'assert 2 + 2 == 4' > example.py
    python example.py
    touch "$out"
  '';

  minegrub = pkgs.runCommand "minegrub-fixtures" {
    nativeBuildInputs = [ pkgs.patch pkgs.perl pkgs.python3 ];
    TZDIR = "${pkgs.tzdata}/share/zoneinfo";
  } ''
    cp ${pkgs.path}/nixos/modules/system/boot/loader/grub/install-grub.pl .
    chmod u+w install-grub.pl
    patch --batch --fuzz=0 install-grub.pl < ${../modules/boot/minegrub/generations.patch}
    grep -F 'nrFromGen($b) <=> nrFromGen($a)' install-grub.pl
    grep -F 'addGeneration($label, "", $link, $subEntryOptions, 0)' install-grub.pl
    perl ${./test-grub.pl} ${../modules/boot/minegrub/generation-labels.pl} "$PWD/install-grub.pl"
    python ${./test-minegrub.py} ${../modules/boot/minegrub/theme.txt}
    touch "$out"
  '';

  installer = pkgs.runCommand "installer-fixtures" { nativeBuildInputs = [ pkgs.bash pkgs.jq pkgs.shellcheck pkgs.python3 pkgs.git ]; } ''
    cd ${../.}
    for script in install.sh installer/*.sh installer/tests/*.sh scripts/*.sh; do bash -n "$script"; done
    shellcheck -x install.sh installer/tests/{run,efi,qemu,qemu-guest}.sh scripts/{build-macbook-suspend-test,verify-linux-esp,macbook-backlight,macbook-backlight-after-suspend,macbook-wake,test-macbook-wake,dms-defaults,test-laptop-power}.sh
    bash installer/tests/run.sh
    bash installer/tests/efi.sh
    python installer/tests/test_progress.py
    touch "$out"
  '';

  shell-config = pkgs.runCommand "shell-config" { nativeBuildInputs = [ pkgs.fish ]; } ''
    fish --no-config --no-execute ${../configs/fish/config.fish}
    bash -n ${./seed-config.sh}
    bash -n ${./apply-dms-wallpaper-default.sh}
    target="$PWD/config/settings.json"
    bash ${./seed-config.sh} ${../configs/dms/settings.json} "$target"
    cmp ${../configs/dms/settings.json} "$target"
    printf '%s\n' local-change > "$target"
    bash ${./seed-config.sh} ${../configs/dms/settings.json} "$target"
    grep -Fx local-change "$target"
    touch "$out"
  '';
}
// lib.mapAttrs' (name: host: lib.nameValuePair "niri-${name}" (validateNiri name host.config))
  (lib.filterAttrs (_: host: host.config.programs.niri.enable) hosts)

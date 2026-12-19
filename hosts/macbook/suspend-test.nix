{ config, inputs, lib, pkgs, ... }:

let
  source = inputs.kait2en;
  lockedNixpkgs = (builtins.fromJSON (builtins.readFile (source + "/flake.lock"))).nodes.nixpkgs.locked;
  buildPkgs = import (builtins.fetchTree lockedNixpkgs) { system = "x86_64-linux"; };
  kernel = import (source + "/nix/pkgs/kernel") { pkgs = buildPkgs; };
  drivers = buildPkgs.callPackage (source + "/modules") { inherit kernel; };
  # Read the series from the locked source even when --no-build only computes the patch store path.
  wirelessRecipe = builtins.scopedImport {
    builtins = builtins // {
      readFile = path:
        if lib.hasSuffix "-kait2en-wireless-patches/series" (toString path)
        then builtins.readFile (source + "/patches/runtime/wireless/series")
        else builtins.readFile path;
    };
  } (source + "/nix/pkgs/wireless/default.nix");
  wireless = buildPkgs.callPackage wirelessRecipe { inherit kernel; };
  modules = with drivers; [
    apple-t2-bridge
    t2touchbar
    t2smc
    t2sbs
    t2_trackpad_actuator
    t2_precision_trackpad
    wireless
  ];
  replaced = [
    "apple-bce" "apple_bce" "t2bce" "t2bce_core" "t2bce_vhci" "t2bce_audio" "t2bce_dma"
    "hid_apple" "hid_magicmouse" "applesmc" "macsmc" "sbs"
  ];
  cache = "https://nix.channings.me";
  cacheKey = "garage:JZet/fsItH8cJ6SKLci1+BuMIQGDfZSa/8GxGpKcxss=";
  wake = pkgs.writeShellScript "macbook-wake" ''
    export PATH=${lib.makeBinPath [ pkgs.coreutils ]}
    ${builtins.readFile ../../scripts/macbook-wake.sh}
  '';
  activeKernel = config.boot.kernelPackages.kernel;
in
{
  nix.settings = {
    extra-substituters = [ cache ];
    extra-trusted-public-keys = [ cacheKey ];
  };

  # brcmfmac re-arms PCI wake before registering the PHY on each firmware reload.
  services.udev.extraRules = ''
    ACTION=="add|change", SUBSYSTEM=="ieee80211", SUBSYSTEMS=="pci", DRIVERS=="brcmfmac", ATTRS{vendor}=="0x14e4", ATTRS{device}=="0x4488", TEST=="device/power/wakeup", ATTR{device/power/wakeup}="disabled"
  '';

  # PHY events do not cover every change to PCI wake policy.
  systemd.services.systemd-suspend.serviceConfig = {
    ExecStartPre = [ "-${wake} /sys pre" ];
    ExecStartPost = lib.mkBefore [ "-${wake} /sys post" ];
  };

  # Give fbcon a chance to finish the handoff before tty2 gets its font.
  systemd.services.display-manager = lib.mkIf config.services.displayManager.ly.enable {
    serviceConfig.ExecStartPre = lib.mkBefore [
      "-${pkgs.writeShellScript "wait-for-intel-fb" ''
        for ((i=0; i<30; i++)); do
          if [[ -r /sys/class/graphics/fb0/name ]] &&
             [[ $(</sys/class/graphics/fb0/name) == i915* ]]; then
            exit 0
          fi
          ${pkgs.coreutils}/bin/sleep 0.1
        done
        echo "i915 framebuffer unavailable before Ly" >&2
      ''}"
    ];
  };

  boot = {
    kernelPackages = lib.mkForce (pkgs.linuxPackagesFor kernel);
    extraModulePackages = modules;
    blacklistedKernelModules = replaced;

    # Keep disk and filesystem modules provided by the local hardware configuration.
    initrd.availableKernelModules = lib.genAttrs replaced (_: lib.mkForce false);
    initrd.kernelModules = lib.genAttrs replaced (_: lib.mkForce false) // {
      apple-t2-bridge = true;
      apple-t2-vhci-hcd = true;
      t2hid = true;
      t2smc = true;
      t2sbs = true;
    };
    kernelModules = lib.genAttrs replaced (_: lib.mkForce false) // {
      snd-apple-t2 = true;
      t2_precision_trackpad = true;
      t2_trackpad_actuator = true;
    };

    extraModprobeConfig = ''
      softdep apple-t2-vhci-hcd pre: t2hid
      softdep t2sbs pre: t2smc
      softdep t2_precision_trackpad pre: t2_trackpad_actuator
    '';

    kernelParams = [ "mem_sleep_default=deep" ]
      ++ lib.optional (config.mySystem.macbook.macOSKeybindings.enable && config.mySystem.desktop.niri.enable)
        "t2hid.fnmode=1";
  };

  assertions = [
    {
      assertion = activeKernel.outPath == kernel.outPath && kernel.modDirVersion == "7.3.8";
      message = "KaiT2en must use the exact cached 7.3.8 kernel with its matching binary modules.";
    }
    {
      assertion = map (package: package.outPath) config.boot.extraModulePackages
        == map (package: package.outPath) modules;
      message = "The MacBook experiment only supports the cached KaiT2en kernel modules.";
    }
    {
      assertion = !config.hardware.apple-t2.firmware.enable;
      message = "The MacBook experiment uses local Sequoia firmware. Disable upstream firmware extraction.";
    }
  ];

  system.build.kait2enBinaries = [ activeKernel.out activeKernel.modules ] ++ modules;
}

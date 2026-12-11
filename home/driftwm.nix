{ lib, nixosConfig, ... }:

let
  cfg = nixosConfig.mySystem;
  mac = cfg ? macbook;
  backlight = cfg.desktop.niri.enable && (cfg.macbook.keyboardBacklight.enable or false);
in
{
  wayland.windowManager.driftwm = {
    enable = true;
    package = nixosConfig.programs.driftwm.package;
    systemd.enable = false;
    extraPortals = [ ];
    xwaylandSatellitePackage = null;
    settings = {
      mod_key = "super";
      focus_follows_mouse = false;
      input.keyboard.layout_independent = true;
      navigation = {
        camera_speed = 0.15;
        drift = 0.40;
        trackpad_speed = 1.50;
        auto_navigate_on_click = true;
      };
      effects.animation_speed = 0.30;
      # Keep click-to-navigate available in deeply zoomed-out views.
      zoom.interact_min = 0.5;
      mouse.on-canvas."trackpad-scroll" = "zoom";
      mouse.anywhere."mod+trackpad-scroll" = "zoom";
      gestures.anywhere = {
        "3-finger-swipe" = "pan-viewport";
        "4-finger-swipe" = "focus-nearest";
      };
      session.restore_camera = false;
      window_rules = [{
        app_id = "drift-dashboard";
        position = [ 0 0 ];
        widget = true;
      }];
      input.keyboard.layout = "us,ru";
      input.trackpad.accel_speed = 0.1;
      cursor = { theme = "macOS"; size = cfg.cursor.size; };
      background = {
        type = "wallpaper";
        path = "${../assets/wallpapers/DriftWM.png}";
      };
      outputs = lib.optionals mac [{ name = "eDP-1"; scale = 1.6; }];
      keybindings = {
        "mod+return" = if cfg.apps.kitty.enable then "exec kitty" else "none";
        "mod+b" = if cfg.apps.zen.enable then "exec zen-beta"
          else if cfg.apps.firefox.enable then "exec firefox" else "none";
        "mod+e" = if cfg.apps.nautilus.enable then "exec nautilus" else "none";
        "mod+space" = if cfg.desktop.vicinae.enable then "spawn vicinae toggle" else "none";
        "alt+space" = if cfg.desktop.vicinae.enable then "spawn vicinae toggle" else "none";
        "mod+ctrl+return" = if cfg.desktop.vicinae.enable then "spawn vicinae toggle" else "none";
        "mod+d" = "none";
        "mod+o" = "zoom-to-fit";
        "mod+h" = "home-toggle";
        "mod+w" = "none";
        "mod+alt+w" = "zoom-to-fit-snapped";
        # DriftWM uses one hold modifier for the window cycle.
        "alt+tab" = "none";
        "alt+shift+tab" = "none";
        "mod+tab" = "cycle-windows forward";
        "mod+shift+tab" = "cycle-windows backward";
        "mod+ctrl+left" = "move-to-snap left";
        "mod+ctrl+right" = "move-to-snap right";
        "mod+ctrl+up" = "move-to-snap up";
        "mod+ctrl+down" = "move-to-snap down";
        "mod+ctrl+h" = "move-to-snap left";
        "mod+ctrl+l" = "move-to-snap right";
        "mod+ctrl+k" = "move-to-snap up";
        "mod+ctrl+j" = "move-to-snap down";
        "mod+minus" = "shrink-window right";
        "mod+equal" = "grow-window right";
        "mod+shift+minus" = "shrink-window down";
        "mod+shift+equal" = "grow-window down";
        "mod+f" = "toggle-fullscreen";
        "mod+ctrl+f" = "fill-window";
        "mod+alt+t" = "toggle-pin-to-screen";
        "mod+t" = "none";
        "mod+l" = "none";
        "mod+alt+l" = "spawn swaylock -f -c 30272b";
        "mod+shift+q" = "none";
        "ctrl+alt+delete" = "quit";
        "ctrl+shift+1" = ''spawn region=$(slurp -d) && grim -g "$region" - | wl-copy'';
        "ctrl+shift+2" = "spawn grim - | wl-copy";
        "ctrl+shift+3" = "spawn driftwm msg screenshot window -o - | wl-copy";
        "alt+shift" = "switch-layout next";
        "XF86AudioRaiseVolume" = "spawn wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+";
        "XF86AudioMicMute" = "spawn wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle";
      } // lib.optionalAttrs (cfg.macbook.macOSKeybindings.enable or false) {
        # The session remapper handles editing shortcuts before the compositor.
        "mod+a" = "none";
        "mod+c" = "none";
        "mod+v" = "none";
        "mod+x" = "none";
        "mod+z" = "none";
        "mod+shift+z" = "none";
        "mod+y" = "none";
      } // lib.optionalAttrs (!cfg.apps.playerctl.enable) {
        XF86AudioPlay = "none";
        XF86AudioPause = "none";
        XF86AudioNext = "none";
        XF86AudioPrev = "none";
        XF86AudioStop = "none";
      } // lib.optionalAttrs backlight {
        XF86KbdBrightnessUp = "spawn macbook-backlight up";
        XF86KbdBrightnessDown = "spawn macbook-backlight down";
        XF86MonBrightnessUp = "spawn macbook-backlight display-up";
        XF86MonBrightnessDown = "spawn macbook-backlight display-down";
      };
    };
  };
}

{ lib, search ? false }:

let
  mapFor = name: only: remap: {
    inherit name remap;
    exact_match = true;
    application.only = only;
  };
  browser = [ "/(?i)^(firefox|firefox-esr|org\\.mozilla\\.firefox|zen|zen-beta|app\\.zen_browser\\.zen|chromium|google-chrome)$/" ];
  editor = [ "/(?i)^(code|code-url-handler|com\\.visualstudio\\.code)$/" ];
  obsidian = [ "/(?i)^(obsidian|md\\.obsidian\\.obsidian)$/" ];
  tabs = { Super-t = "Ctrl-t"; Super-w = "Ctrl-w"; Super-Shift-t = "Ctrl-Shift-t"; };
in
[
  (mapFor "Kitty shortcuts" [ "kitty" "net.kovidgoyal.kitty" ] {
    Super-c = "Ctrl-Shift-c";
    Super-v = "Ctrl-Shift-v";
    Super-t = "Ctrl-Shift-t";
    Super-w = "Ctrl-Shift-q";
  })
  (mapFor "Browser tabs and navigation" browser (tabs // {
    Super-l = "Ctrl-l";
    Super-r = "Ctrl-r";
    Super-Shift-r = "Ctrl-Shift-r";
    Super-n = "Ctrl-n";
    Super-LEFTBRACE = "Alt-left";
    Super-RIGHTBRACE = "Alt-right";
  }))
  (mapFor "VS Code" editor (tabs // {
    # Ctrl+T opens Quick Symbols in VS Code.
    Super-t = "Ctrl-n";
    Super-n = "Ctrl-Shift-n";
  }))
  (mapFor "Obsidian tabs" obsidian tabs)
  {
    name = "Command editing shortcuts";
    exact_match = true;
    remap = {
      Super-a = "Ctrl-a";
      Super-c = "Ctrl-c";
      Super-v = "Ctrl-v";
      Super-x = "Ctrl-x";
      Super-z = "Ctrl-z";
      Super-Shift-z = "Ctrl-Shift-z";
      Super-y = "Ctrl-y";
      Super-s = "Ctrl-s";
    } // lib.optionalAttrs search {
      Super-f = "Ctrl-f";
    };
  }
]

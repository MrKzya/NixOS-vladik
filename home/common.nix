{ ... }:

{
  home.stateVersion = "26.05";
  xdg.enable = true;

  xdg.configFile."fish/config.fish".source = ../configs/fish/config.fish;
}

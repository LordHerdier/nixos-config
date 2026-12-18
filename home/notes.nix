# home/notes.nix
#
# charlotte's Home Manager on the Notes LXC: just what an editor-over-ssh
# box needs (nvf, the theme it draws from, zsh, tmux, git) rather than
# desktop-user.nix's full stack. Passed as `homeModules` in parts/hosts.nix.

{ hostName, ... }:

{
  imports = [
    ./modules/theme
    ./modules/nvf
    ./modules/git.nix
    ./modules/zsh
    ./modules/tmux
  ];

  my.theme.default = "kanagawa";

  home.username = "charlotte";
  home.homeDirectory = "/home/charlotte";

  programs.git.settings = {
    user.email = "charlotte@whittleman.net";
    user.name = "Charlotte Whittleman";
  };

  home.sessionVariables = {
    NIX_HOST = hostName;
    IS_WSL = "0";
  };

  home.stateVersion = "26.11";
  programs.home-manager.enable = true;
}

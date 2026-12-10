# modules/common/users.nix

{ pkgs, ... }:

{
  users = {
    users = {
      charlotte = {
        isNormalUser = true;
        description = "Charlotte";
        extraGroups = [
          "wheel"
          "input"
          "video"
          "cdrom"
        ];
        shell = pkgs.zsh;
      };
    };
  };

}

# home/modules/lupa.nix
#
# Points the Lupa CLI at the daemon (CT 408 on twm, `lupa` on the tailnet).
# The CLI itself is private, so it isn't a flake input (CI can't fetch it).
# Install it imperatively instead:
#   nix profile install git+ssh://git@git.lorscapa.com:2222/LordHerdier/lupa.git
#   nix profile upgrade lupa
# The API token is read from `pass lupa/api/token` per call (the CLI's
# default LUPA_TOKEN), so it never lands in the nix store.

{ config, lib, ... }:

# rivian imports hosts/Index.nix too.
lib.mkIf (config.home.username == "charlotte") {
  home.sessionVariables.LUPA_URL = "http://lupa:7340";
}

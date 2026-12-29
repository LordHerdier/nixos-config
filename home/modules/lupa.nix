# home/modules/lupa.nix
#
# CLI for Lupa, the homelab/ADHD assistant daemon (CT 408 on twm, `lupa` on
# the tailnet). The API token is read from `pass lupa/api/token` per call
# (the CLI's default LUPA_TOKEN), so it never lands in the nix store.
#
# Imported from hosts/Index.nix. Inputs are fetched lazily, so hosts that
# don't import this never fetch the (private, git+ssh) input. To enable it on
# another machine, import this module from that host's file; it needs an ssh key
# for git.lorscapa.com. rivian imports Index.nix too, hence the guard.

{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

lib.mkIf (config.home.username == "charlotte") {
  home.packages = [
    inputs.lupa.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];

  home.sessionVariables.LUPA_URL = "http://lupa:7340";
}

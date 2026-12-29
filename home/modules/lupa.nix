# home/modules/lupa.nix
#
# CLI for Lupa, the homelab/ADHD assistant daemon (CT 408 on twm, `lupa` on
# the tailnet). The API token is read from `pass lupa/api/token` per call
# (the CLI's default LUPA_TOKEN), so it never lands in the nix store.
#
# Imported from hosts/Index.nix only: the flake input is a local checkout
# (git+file) until the repo is pushed, and inputs are fetched lazily, so other
# hosts never touch it. rivian imports Index.nix too, hence the guard.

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

# Dump every documented option of one host as { "<option.path>" = "<type description>"; }.
# Pure evaluation (no builds). Used by flake-update-report.py to diff the option
# set of a host between two flake locks.
#
#   nix eval --impure --json --expr 'import ./host-options.nix { flake = "/path/to/checkout"; host = "Index"; }'
{ flake, host }:
let
  cfg = (builtins.getFlake flake).nixosConfigurations.${host};
  inherit (cfg.pkgs) lib;
  entries =
    prefix: docs:
    map (o: {
      name = prefix + o.name;
      value = toString (o.type or "unspecified");
    }) (builtins.filter (o: !(o.internal or false)) docs);

  # home-manager marks home-manager.users as visible = "shallow", so the NixOS
  # walk stops there; descend into the per-user submodule explicitly.
  hmPrefix = "home-manager.users.";
  hmDocs = lib.optionals (cfg.options ? home-manager) (
    lib.optionAttrSetToDocList (cfg.options.home-manager.users.type.getSubOptions [ ])
  );
in
builtins.listToAttrs (
  entries "" (lib.optionAttrSetToDocList cfg.options) ++ entries hmPrefix hmDocs
)

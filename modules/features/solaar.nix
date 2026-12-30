# modules/features/solaar.nix
#
# Logitech MX Master 3S: inspect/tune SmartShift, hi-res wheel and ratchet
# settings stored on the mouse. Over Bluetooth the wheel was sending streams
# of small hi-res events per notch (multiple scrolls per tick).

{ pkgs, ... }:

{
  # hid-parser pins flit_core<4, which nixpkgs moved past in Dec 2026.
  # Same fix as nixpkgs d3af01b570 (on nixos-unstable after our lock);
  # drop on the next bump.
  nixpkgs.overlays = [
    (final: prev: {
      pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
        (pyfinal: pyprev: {
          hid-parser = pyprev.hid-parser.overridePythonAttrs (old: {
            postPatch = (old.postPatch or "") + ''
              substituteInPlace pyproject.toml \
                --replace-fail "'flit_core >=3.2,<4'" "'flit_core'"
            '';
          });
        })
      ];
    })
  ];

  environment.systemPackages = [ pkgs.solaar ];
  programs.solaar = {
    enable = true;
  };
}

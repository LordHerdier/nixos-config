# pkgs/aurral-desktop/default.nix
#
# Aurral's native desktop client (Electron), repackaged from the upstream
# AppImage. nixpkgs' `aurral` is the self-hosted server, not this. The app
# connects to a server you already run (the homelab one).

{
  appimageTools,
  fetchurl,
  lib,
}:

let
  pname = "aurral-desktop";
  version = "3.4.0";
  src = fetchurl {
    url = "https://github.com/lklynet/aurral/releases/download/v${version}/Aurral-linux-x86_64.AppImage";
    hash = "sha256-Qmqdu5GoM55SWzqkjipS4KAECl0p1aDniMijK2+Hv+4=";
  };
  contents = appimageTools.extract { inherit pname version src; };
in
appimageTools.wrapType2 {
  inherit pname version src;
  extraInstallCommands = ''
    for f in ${contents}/*.desktop; do
      install -Dm444 "$f" "$out/share/applications/${pname}.desktop"
    done
    [ -d ${contents}/usr/share/icons ] && cp -r ${contents}/usr/share/icons $out/share/
    substituteInPlace $out/share/applications/${pname}.desktop \
      --replace-quiet 'Exec=AppRun' 'Exec=${pname}' \
      --replace-quiet 'Exec=Aurral' 'Exec=${pname}'
  '';
  meta = {
    description = "Aurral native desktop client (upstream AppImage)";
    homepage = "https://github.com/lklynet/aurral";
    platforms = [ "x86_64-linux" ];
    mainProgram = pname;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}

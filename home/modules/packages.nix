# home/modules/packages.nix

{
  pkgs,
  inputs,
  ...
}:

{
  home.packages = (
    with pkgs;
    [
      (python3.withPackages (ps: with ps; [ packaging ]))
      (ansible.overrideAttrs (old: {
        propagatedBuildInputs = old.propagatedBuildInputs ++ [ python3Packages.paramiko ];
      }))
      # nixpkgs' uefi-firmware-parser renames the uefi_firmware package,
      # which pythonMetadataCheckPhase (Dec 2026) rejects; drop once fixed.
      (binwalk.override {
        uefi-firmware-parser = uefi-firmware-parser.overrideAttrs { dontCheckPythonMetadata = true; };
      })
      concord
      deno # Peek nvim plugin requires this
      bun
      claude-code
      coreutils
      fastfetch
      ffmpegthumbnailer
      fzf
      gcc
      gh
      gnugrep
      gnupg
      gnused
      gron
      gum
      inetutils
      # Upstream flake lacks libgit2 now that nixpkgs sets LIBGIT2_NO_VENDOR.
      (inputs.forgejo-cli.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs (old: {
        nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkg-config ];
        buildInputs = (old.buildInputs or [ ]) ++ [ libgit2 ];
      }))
      inputs.pluralspace-cli.packages.${pkgs.stdenv.hostPlatform.system}.default
      jc
      jq
      lazydocker
      lazygit
      lazyrsync
      # mpris exposes mpv to playerctl (dwl-music, the media keys).
      (mpv.override { scripts = [ mpvScripts.mpris ]; })
      nerd-fonts.caskaydia-cove
      nmap
      nodejs
      oh-my-posh
      p7zip
      pass
      playerctl
      poppler-utils
      procps
      qemu
      ripgrep
      shellcheck
      shfmt
      sshpass
      stow
      stylua
      spotify-player
      tldr
      tmux
      unzip
      wl-clipboard
      yazi
      yt-dlp
      zoxide
    ]
  );
  #  ++ lib.optionals isWsl (with pkgs; [
  #    wslu
  #    win32yank
  #  ])
  #  ++ lib.optionals (!isWsl) [ pkgs.wl-clipboard ];
}

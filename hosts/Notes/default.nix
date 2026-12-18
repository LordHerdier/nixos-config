# hosts/Notes/default.nix — writing/notes box, LXC 304 on twm (Proxmox)
#
# 10.0.40.5 on the private VLAN, reached over the tailnet. `ssh
# charlotte@10.0.40.5` lands straight in neovim (charlotte's nvf build),
# inside a tmux session that survives disconnects: reconnecting reattaches
# to the same editor, and quitting neovim ends the session and the
# connection. Notes live in ~/notes on the CT's rootfs.
#
# Anything run with an explicit command bypasses that and runs as normal:
# scp/rsync/sftp/git all work, and `ssh -t charlotte@10.0.40.5 zsh` gets a
# shell. Admin (and deploys) stay on root, which ForceCommand doesn't touch.
#
# charlotte's Home Manager here is the slim home/notes.nix (theme, nvf, zsh,
# tmux, git), not the full desktop stack; see `homeModules` in
# parts/hosts.nix.
#
# Bring-up (on Index, then twm):
#
#   nix build /etc/nixos#nixosConfigurations.Notes.config.system.build.tarball
#   scp result/tarball/*.tar.xz root@192.168.50.116:/var/lib/vz/template/cache/notes.tar.xz
#   # on twm:
#   pct create 304 local:vztmpl/notes.tar.xz --ostype nixos --unprivileged 1 \
#     --features nesting=1 --hostname notes --cores 1 --memory 1024 --swap 512 \
#     --rootfs local-lvm:16 --onboot 1 \
#     --net0 name=eth0,bridge=private,ip=10.0.40.5/24,gw=10.0.40.1 \
#     --nameserver 10.0.10.2
#   pct start 304
#
# Then update in place:
#   nh os switch --target-host root@10.0.40.5 -H Notes /etc/nixos

{ pkgs, ... }:

let
  bin = "/etc/profiles/per-user/charlotte/bin";

  # sshd runs this (via charlotte's shell) for every charlotte login.
  notesSession = pkgs.writeShellScript "notes-session" ''
    # An explicit command (scp, sftp, rsync, git, `ssh -t ... zsh`) runs as
    # asked, so the box stays usable for file transfer and the odd shell.
    if [ -n "''${SSH_ORIGINAL_COMMAND:-}" ]; then
      exec ${pkgs.zsh}/bin/zsh -c "$SSH_ORIGINAL_COMMAND"
    fi

    # Attach to the running editor, or start one in ~/notes.
    exec ${bin}/tmux new-session -A -s notes -c "$HOME/notes" ${bin}/nvim
  '';
in
{
  imports = [
    ../../modules/profiles/server.nix
    ../../modules/profiles/proxmox-lxc.nix
  ];

  # No networking.hostName: proxmox-lxc.nix forces it empty and Proxmox
  # sets it from the CT (`--hostname notes`). Same as Builder.
  system.stateVersion = "26.11";

  # Network config comes from the CT's net0 (10.0.40.5/24 on the private
  # bridge); Proxmox applies it, so nothing is declared here.

  services.openssh.extraConfig = ''
    Match User charlotte
      ForceCommand ${notesSession}
  '';

  # Clients arrive with their own TERM (xterm-kitty, ...); without its
  # terminfo here tmux refuses to start.
  environment.enableAllTerminfo = true;

  systemd.tmpfiles.rules = [ "d /home/charlotte/notes 0700 charlotte users -" ];
}

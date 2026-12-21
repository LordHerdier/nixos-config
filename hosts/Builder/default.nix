# hosts/Builder/default.nix — headless remote build server, LXC 407 on twm (Proxmox)
#
# Built through mkHost with withHome = false: no home-manager, no desktop.
# Clients point at it with modules/features/remote-builder.nix.

{ ... }:

let
  # Dedicated key the clients' nix-daemons (root) use to reach `nixbuild`.
  # Public half only; the private half lives at /etc/nix/builder_ed25519
  # on each client.
  builderKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBpfQeupDsnUW+8O3JTGa3h/DhbbkrbgOFdtYsFvkXZn nix-remote-builder";
in
{
  imports = [
    ../../modules/profiles/server.nix
    ../../modules/profiles/proxmox-lxc.nix
    ./ci.nix
  ];

  # Lower-case on purpose: it's the CT's existing hostname, which the
  # nixos-config attribute (`Builder`) doesn't have to match.
  networking.hostName = "builder";
  system.stateVersion = "25.11";

  # Network config comes from the CT's net0 (10.0.10.8/24 on the infra
  # bridge); Proxmox applies it, so nothing is declared here.

  # profiles/server.nix covers sshd and root's keys; just let the build
  # user in too.
  services.openssh.settings.AllowUsers = [ "nixbuild" ];

  # Root from the WSL box as well (its key's comment says Charlie-Laptop),
  # for `nh os switch --target-host`. Builder only, not profiles/server.nix,
  # so it doesn't get root on the other servers. Added by hand on
  # 2026-12-21; once this is deployed it can come out of
  # /root/.ssh/authorized_keys.
  users.users.root.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBnFx+q0WVS8KZ9TGb1ba5Q9BPfi8Q6ylLnCQ/cnD2P7 charlie@Charlie-Laptop"
  ];

  users.users.nixbuild = {
    isNormalUser = true;
    description = "remote build target";
    openssh.authorizedKeys.keys = [ builderKey ];
  };

  # Binary cache for clients importing builder-cache.nix (which has the
  # public key). The signing key was generated once on the CT
  # (`nix-store --generate-binary-cache-key builder-1 ...`) and never
  # leaves it.
  services.harmonia.cache = {
    enable = true;
    signKeyPaths = [ "/var/lib/harmonia/cache-sk" ];
    settings.bind = "0.0.0.0:5000";
  };
  networking.firewall.allowedTCPPorts = [ 5000 ];

  nix.settings = {
    trusted-users = [ "nixbuild" ];
    # 4 jobs x 3 cores = 12 compile threads, one per CPU. `cores = 0` (every
    # job on every core) meant up to 48 and ran the CT out of memory.
    max-jobs = 4;
    cores = 3;
    # The disk is 120G: collect garbage mid-build instead of failing on it.
    min-free = 5 * 1024 * 1024 * 1024;
    max-free = 20 * 1024 * 1024 * 1024;
  };

  # The CT is capped at 12G in Proxmox: throttle builds before they hit
  # that, leaving headroom for harmonia and sshd.
  systemd.services.nix-daemon.serviceConfig.MemoryHigh = "10G";
}

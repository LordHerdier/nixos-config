# modules/profiles/wsl.nix

{ ... }:

{
  wsl = {
    enable = true;
    defaultUser = "charlotte";
    startMenuLaunchers = true;

    # resolv.conf is left to WSL: with DNS tunneling it points at
    # 10.255.255.254, which forwards to the Windows resolver, so tailnet
    # (MagicDNS) names resolve and the servers follow whatever network
    # Windows is on.
    wslConf.interop.appendWindowsPath = false;
  };

  # WSL has no display manager/seat to start the user systemd instance, so
  # without lingering there's no user manager/dbus session for nixos-rebuild
  # to reload user units against on switch.
  users.users.charlotte.linger = true;
}

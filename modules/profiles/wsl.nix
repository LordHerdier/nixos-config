# modules/profiles/wsl.nix

{ ... }:

{
  wsl = {
    enable = true;
    defaultUser = "charlotte";
    startMenuLaunchers = true;

    wslConf = {
      interop.appendWindowsPath = false;
      network.generateResolvConf = false;
    };
  };

  # WSL has no display manager/seat to start the user systemd instance, so
  # without lingering there's no user manager/dbus session for nixos-rebuild
  # to reload user units against on switch.
  users.users.charlotte.linger = true;
}

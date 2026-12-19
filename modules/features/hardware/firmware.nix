{...}: {
  flake.nixosModules.firmware = {...}: {
    services.fwupd.enable = true;
    systemd.timers.fwupd-refresh.enable = false;
  };
}

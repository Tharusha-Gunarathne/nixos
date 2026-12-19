{...}: {
  flake.nixosModules.system = {...}: {
    security.polkit.enable = true;

    # Cap persistent journal size so logs can't silently eat the root disk.
    services.journald.settings.Journal = {
      SystemMaxUse = "200M";
      SystemMaxFileSize = "50M";
      MaxRetentionSec = "1month";
    };

    systemd.settings.Manager = {
      DefaultTimeoutStopSec = "15s";
    };

    systemd.services.systemd-logind.restartIfChanged = false;
    systemd.services.display-manager.restartIfChanged = false;

    system.stateVersion = "25.11";
  };
}

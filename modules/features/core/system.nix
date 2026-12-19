{...}: {
  flake.nixosModules.system = {...}: {
    security.polkit.enable = true;

    # Dynamically resolve hardcoded /bin/* and /usr/bin/* paths from $PATH
    # for scripts, IDE extensions, and third-party dev tools.
    services.envfs.enable = true;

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

{...}: {
  flake.nixosModules.power = {
    config,
    lib,
    pkgs,
    ...
  }: let
    pl1Watts = 105;
    pl1WindowSec = 28;
    pl2Watts = 162;
    pl2WindowSec = 56;

    # Diagnostic helper to inspect MSR undervolt offsets and RAPL power limits.
    undervoltStatus = pkgs.writeShellScriptBin "undervolt-status" ''
      echo "=== MSR Undervolt & Power Limits ==="
      sudo ${pkgs.undervolt}/bin/undervolt --read
      echo ""
      echo "=== RAPL Sysfs Domains ==="
      for domain in /sys/class/powercap/intel-rapl:0 /sys/class/powercap/intel-rapl-mmio:0; do
        [ -d "$domain" ] || continue
        name="$(cat "$domain/name" 2>/dev/null || basename "$domain")"
        p1_uw="$(cat "$domain/constraint_0_power_limit_uw" 2>/dev/null || echo 0)"
        p1_us="$(cat "$domain/constraint_0_time_window_us" 2>/dev/null || echo 0)"
        p2_uw="$(cat "$domain/constraint_1_power_limit_uw" 2>/dev/null || echo 0)"
        p2_us="$(cat "$domain/constraint_1_time_window_us" 2>/dev/null || echo 0)"
        echo "$(basename "$domain") ($name): PL1=$((p1_uw / 1000000))W ($((p1_us / 1000000))s), PL2=$((p2_uw / 1000000))W ($((p2_us / 1000000))s)"
      done
    '';
  in {
    services.power-profiles-daemon.enable = true;
    services.upower.enable = true;
    services.thermald.enable = true;

    # Lid switch behavior
    services.logind.settings.Login = {
      HandleLidSwitch = "suspend"; # when battery powered
      HandleLidSwitchDocked = "ignore"; # when docked/external monitor
      HandleLidSwitchExternalPower = "ignore"; # when plugged in
    };

    # No hibernation: D:/E: (NTFS) stay mounted read-write, and a hibernated
    # NixOS + booting Windows (or a lost image; resume= isn't set) leaves
    # them inconsistent. A hybrid-sleep on Dec 12 preceded the E: MFT errors.
    systemd.sleep.settings.Sleep = {
      AllowHibernation = "no";
      AllowHybridSleep = "no";
      AllowSuspendThenHibernate = "no";
    };

    # CPU undervolt + PL1/PL2 power limits via native services.undervolt
    # (automatically loads `msr` and reapplies after sleep via undervolt-sleep).
    # Avoid writing directly to intel-rapl-mmio or running a 30s timer, which
    # can trip Lenovo Legion EC power-limit / 400 MHz clamping.
    services.undervolt = lib.mkIf config.myConfig.isUnderVoltEnabled {
      enable = true;
      coreOffset = -80;
      uncoreOffset = -80;
      gpuOffset = 0;
      p1 = {
        limit = pl1Watts;
        window = pl1WindowSec;
      };
      p2 = {
        limit = pl2Watts;
        window = pl2WindowSec;
      };
    };

    systemd.services.undervolt = lib.mkIf config.myConfig.isUnderVoltEnabled {
      after = ["systemd-modules-load.service"];
    };

    environment.systemPackages = lib.optionals config.myConfig.isUnderVoltEnabled [
      undervoltStatus
    ];
  };
}

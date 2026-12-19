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

    # Lenovo Legion EC / intel_rapl_mmio can clamp PL1/PL2 separately from MSR
    # 0x610 (the lower of MSR and MMIO always wins). Mirror the configured
    # limits to both intel-rapl:0 (MSR) and intel-rapl-mmio:0 (MMIO) sysfs
    # domains so power limits behave consistently like Windows ThrottleStop.
    syncRaplSysfs = pkgs.writeShellScript "sync-rapl-sysfs" ''
      pl1_uw=$(( ${toString pl1Watts} * 1000000 ))
      pl1_us=$(( ${toString pl1WindowSec} * 1000000 ))
      pl2_uw=$(( ${toString pl2Watts} * 1000000 ))
      pl2_us=$(( ${toString pl2WindowSec} * 1000000 ))

      for domain in /sys/class/powercap/intel-rapl:0 /sys/class/powercap/intel-rapl-mmio:0; do
        [ -d "$domain" ] || continue
        [ -w "$domain/constraint_0_power_limit_uw" ] && printf '%s\n' "$pl1_uw" > "$domain/constraint_0_power_limit_uw" 2>/dev/null || true
        [ -w "$domain/constraint_0_time_window_us" ] && printf '%s\n' "$pl1_us" > "$domain/constraint_0_time_window_us" 2>/dev/null || true
        [ -w "$domain/constraint_1_power_limit_uw" ] && printf '%s\n' "$pl2_uw" > "$domain/constraint_1_power_limit_uw" 2>/dev/null || true
        [ -w "$domain/constraint_1_time_window_us" ] && printf '%s\n' "$pl2_us" > "$domain/constraint_1_time_window_us" 2>/dev/null || true
        [ -w "$domain/enabled" ] && printf '1\n' > "$domain/enabled" 2>/dev/null || true
      done
    '';

    # Quick diagnostic helper to verify voltage offsets + MSR/MMIO power limits.
    undervoltStatus = pkgs.writeShellScriptBin "undervolt-status" ''
      echo "=== MSR Undervolt & Power Limits ==="
      sudo ${pkgs.undervolt}/bin/undervolt --read
      echo ""
      echo "=== RAPL Sysfs Domains (MSR & MMIO) ==="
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

    # Hardened CPU undervolt + PL1/PL2 power limits (ThrottleStop-style):
    # Requires BIOS "Legion Optimization" enabled & "Undervolt Protection" disabled.
    # services.undervolt automatically loads `msr` and installs `undervolt-sleep`
    # for wake-from-suspend; `useTimer = true` re-applies every 30s to counter
    # EC / power-profile resets, and ExecStartPost/ExecStopPost mirrors PL1/PL2
    # to both MSR and MMIO RAPL domains.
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
      useTimer = true;
    };

    systemd.services.undervolt = lib.mkIf config.myConfig.isUnderVoltEnabled {
      after = ["systemd-modules-load.service"];
      serviceConfig = {
        ExecStartPost = "+${syncRaplSysfs}";
        LogLevelMax = "warning";
      };
    };

    systemd.services.undervolt-sleep = lib.mkIf config.myConfig.isUnderVoltEnabled {
      serviceConfig = {
        ExecStopPost = "+${syncRaplSysfs}";
      };
    };

    environment.systemPackages = lib.optionals config.myConfig.isUnderVoltEnabled [
      undervoltStatus
    ];
  };
}

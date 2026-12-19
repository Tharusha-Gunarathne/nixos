{...}: {
  flake.nixosModules.storage = {...}: {
    services.fstrim.enable = true;

    # Match whole block devices (not partitions):
    # - NVMe multi-queue SSDs perform best with `none` (lowest latency/CPU).
    # - SATA/USB/MMC block devices use `mq-deadline`.
    services.udev.extraRules = ''
      ACTION=="add|change", KERNEL=="nvme[0-9]*n[0-9]*", ATTR{queue/scheduler}="none"
      ACTION=="add|change", KERNEL=="sd[a-z]|mmcblk[0-9]*", ATTR{queue/scheduler}="mq-deadline"
    '';
  };
}

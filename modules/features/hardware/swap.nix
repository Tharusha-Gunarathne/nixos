{...}: {
  flake.nixosModules.swap = {...}: {
    # Fast compressed in-RAM swap (8 GiB on 16 GiB RAM) takes priority over disk
    # swap, keeping normal memory pressure and background pages off the NVMe.
    zramSwap = {
      enable = true;
      algorithm = "zstd";
      memoryPercent = 50;
      priority = 100;
    };

    # 16 GiB NVMe overflow swapfile (total 24 GiB swap / ~40 GiB commit capacity)
    # so demanding AAA games (e.g. AC Valhalla via Proton) never OOM-crash.
    swapDevices = [
      {
        device = "/var/lib/swapfile";
        size = 16 * 1024; # 16 GiB in MiB
        priority = 10;
      }
    ];

    # Avoid multi-page swap readahead (optimal for zram and NVMe random I/O).
    boot.kernel.sysctl."vm.page-cluster" = 0;
  };
}

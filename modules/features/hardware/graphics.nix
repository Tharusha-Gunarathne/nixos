{...}: {
  flake.nixosModules.graphics = {
    config,
    pkgs,
    ...
  }: {
    services.xserver.videoDrivers = ["nvidia"];

    # Fix hung kworker deadlock on shutdown/reboot
    boot.kernel.sysctl = {
      "kernel.sysrq" = 1; # enable REISUB escape hatch
      "kernel.hung_task_timeout_secs" = 15; # don't hang forever
    };

    boot.kernelParams = [
      "nvidia.NVreg_PreserveVideoMemoryAllocations=0"
    ];

    systemd.services.display-manager.serviceConfig.TimeoutStopSec = "10s";

    hardware = {
      nvidia = {
        modesetting.enable = true;
        # Official NVIDIA open kernel modules for RTX 40-series (Ada Lovelace).
        open = true;
        nvidiaSettings = true;
        package = config.boot.kernelPackages.nvidiaPackages.stable;

        # Keep suspend VRAM preservation off (avoids shutdown hangs), while
        # enabling PCIe Runtime D3 (finegrained) so the RTX 4060 powers down
        # when idle and wakes on demand for nvidia-offload / games.
        powerManagement.enable = false;
        powerManagement.finegrained = true;

        # Enable nvidia-powerd Dynamic Boost so the laptop GPU can shift CPU headroom
        # up toward its full 140W TGP during GPU-bound games.
        dynamicBoost.enable = true;

        prime = {
          offload.enable = true;
          offload.enableOffloadCmd = true;
          intelBusId = config.myConfig.hardware.intelBusId;
          nvidiaBusId = config.myConfig.hardware.nvidiaBusId;
        };
      };

      graphics = {
        enable = true;
        enable32Bit = true;
        extraPackages = with pkgs; [
          intel-media-driver
          nvidia-vaapi-driver
          libva-utils
        ];
      };
    };

    environment.variables = {
      __GL_SHADER_DISK_CACHE_SIZE = "12000000000"; # 12GB, cuts stutter from shader recompiles
      __GL_SHADER_DISK_CACHE_SKIP_CLEANUP = "1"; # keep compiled game shaders from being pruned
    };
  };
}

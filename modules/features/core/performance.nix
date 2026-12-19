{...}: {
  flake.nixosModules.performance = {pkgs, ...}: let
    # Store closures of apps worth having hot in page cache right after login.
    prefetchClosure = pkgs.closureInfo {
      rootPaths = with pkgs; [microsoft-edge];
    };

    # Windows-Prefetch-style warmup: reads app binaries/libs and the Edge
    # profile into page cache so the first launch after login skips disk I/O.
    # Runs at idle I/O priority; the cache is reclaimable, so it never
    # pressures memory.
    appPrefetch = pkgs.writeShellScript "app-prefetch" ''
      vmtouch=${pkgs.vmtouch}/bin/vmtouch

      xargs -a ${prefetchClosure}/store-paths $vmtouch -tq -m 256M

      edge_dir="$HOME/.config/microsoft-edge"
      if [ -d "$edge_dir" ]; then
        $vmtouch -tq -m 64M \
          -i 'Cache' -i 'Code Cache' -i 'GPUCache' -i 'DawnGraphiteCache' \
          -i 'DawnWebGPUCache' -i 'GrShaderCache' -i 'ShaderCache' \
          -i 'File System' -i 'Service Worker' -i 'Shared Dictionary' \
          -i 'component_crx_cache' -i 'optimization_guide_model_store' \
          "$edge_dir"
      fi
    '';
  in {
    # Prevent ENOSPC watcher limits across IDEs, dev servers, and desktop sync.
    boot.kernel.sysctl = {
      "fs.inotify.max_user_watches" = 524288;
      "fs.inotify.max_user_instances" = 1024;
    };

    services.ananicy = {
      enable = true;
      package = pkgs.ananicy-cpp;
      rulesProvider = pkgs.ananicy-rules-cachyos;
    };

    # Conservative OOM protection: only acts right before a hard freeze
    # (< 5% RAM AND < 5% swap remaining) while protecting compositor and audio.
    # Disable duplicate systemd-oomd since earlyoom handles OOM protection.
    systemd.oomd.enable = false;
    services.earlyoom = {
      enable = true;
      freeMemThreshold = 5;
      freeSwapThreshold = 5;
      enableNotifications = true;
      extraArgs = [
        "--avoid"
        "(^|/)(niri|noctalia|pipewire|wireplumber|systemd|sshd)$"
        "--prefer"
        "(^|/)(cc1plus|clang|rustc|nix|java|node|msedge)$"
      ];
    };

    systemd.user.services.app-prefetch = {
      description = "Prefetch frequently used apps into page cache";
      wantedBy = ["graphical-session.target"];
      after = ["graphical-session.target"];
      partOf = ["graphical-session.target"];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = appPrefetch;
        Nice = 19;
        IOSchedulingClass = "idle";
      };
    };
  };
}

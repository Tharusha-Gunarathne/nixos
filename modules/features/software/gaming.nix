{...}: {
  flake.nixosModules.gaming = {
    config,
    lib,
    pkgs,
    ...
  }: let
    username = config.myConfig.primaryUser;
    hasNvidiaPrime = config.hardware.nvidia.prime.offload.enable;
    yamlFormat = pkgs.formats.yaml {};

    lutrisSystemYml = yamlFormat.generate "lutris-system.yml" {
      system =
        {
          # Disable Lutris's gamemoderun LD_PRELOAD wrapper globally: Valve's
          # steamrt4 pressure-vessel container isolates itself from host/FHS
          # libgamemode.so, causing dlopen errors on every Wine subprocess.
          # Enable per-game for native titles if desired.
          gamemode = false;

          # Keep Gamescope + experimental Plasma-only HDR off by default on Niri;
          # resolution/FPS presets stay ready if opted in per-game.
          gamescope = false;
          gamescope_hdr = false;
          gamescope_fps_limiter = "80";
          gamescope_game_res = "2560x1440";
          gamescope_output_res = "2560x1440";
        }
        // lib.optionalAttrs hasNvidiaPrime {
          # Force discrete NVIDIA GPU via PRIME offload on hybrid laptops
          # without hardcoding mutable DRM card0/card1 indices.
          env = {
            __GLX_VENDOR_LIBRARY_NAME = "nvidia";
            __NV_PRIME_RENDER_OFFLOAD = "1";
            __VK_LAYER_NV_optimus = "NVIDIA_only";
          };
        };
    };

    lutrisWineYml = yamlFormat.generate "lutris-wine.yml" {
      system = {};
      wine = {
        # Proton/GE-Proton via umu manages d3dcompiler/d3dx itself; Lutris's
        # d3d_extras injects 40 native-only (=n) overrides that can break games.
        d3d_extras = false;
        show_debug = "-all";
      };
    };
  in {
    # Native Linux NT synchronization driver (/dev/ntsync) for modern Proton/Wine builds
    boot.kernelModules = ["ntsync"];

    # Disable Intel #AC split-lock sleep throttling: Windows/Denuvo games trigger
    # frequent split locks across worker threads, and the 10-20ms kernel stalls
    # cause heavy stutter and thread-timing issues.
    boot.kernel.sysctl."kernel.split_lock_mitigate" = 0;

    # Valve/SteamOS sched_ext gaming scheduler (scx_lavd): improves 1% lows and
    # frame-time consistency in CPU-heavy games while auto-adapting on a laptop.
    services.scx-loader = {
      enable = true;
      config = {
        default_sched = "scx_lavd";
        default_mode = "Auto";
      };
    };

    # Steam + Proton
    programs.steam = {
      enable = true;
      remotePlay.openFirewall = true;
      localNetworkGameTransfers.openFirewall = true;
      # Ships Proton-GE and Proton-CachyOS alongside Valve's own Proton builds
      # in the Steam Play compatibility tool list.
      extraCompatPackages = [
        pkgs.proton-ge-bin
        pkgs.proton-cachyos-bin
      ];
      # Lets you install missing Windows runtimes (vcrun, fonts, etc.) into Proton prefixes.
      protontricks.enable = true;
    };

    # CPU governor bump + I/O priority while a game is running
    programs.gamemode.enable = true;

    # Backend Steam's gamescopeSession uses; capSysNice lets it renice itself
    programs.gamescope = {
      enable = true;
      capSysNice = true;
    };

    environment.systemPackages = with pkgs; [
      # FPS/frametime/temp overlay. Not forced on globally — add
      # `mangohud %command%` to a game's Steam launch options to use it
      # per-game, or run `mangohud <binary>` for non-Steam stuff.
      mangohud

      # Non-Steam Windows game support (GOG/Epic/manual installs) via
      # Proton through umu; Faugus and Lutris fetch their own runners.
      umu-launcher
      faugus-launcher
      # Expose libgamemode and winetricks inside Lutris's FHS bwrap sandbox
      # so GameMode (for native games) and Lutris's Winetricks action work cleanly.
      (lutris.override {
        extraLibraries = p: [p.gamemode.lib];
        extraPkgs = p: [p.winetricks];
      })
      protonup-qt
      winetricks
    ];

    environment.sessionVariables = {
      # Lets Steam pick up manually-dropped custom Proton/Wine builds
      # in addition to the nix-provided extraCompatPackages above.
      STEAM_EXTRA_COMPAT_TOOLS_PATHS = "\${HOME}/.steam/root/compatibilitytools.d";
    };

    home-manager.users.${username} = {
      config,
      lib,
      ...
    }: {
      # Expose Nix-managed Proton builds in ~/.local/share/Steam/compatibilitytools.d
      # so Lutris/umu can select them directly on any fresh machine without colliding
      # with user-installed builds from ProtonUp-Qt or Lutris.
      xdg.dataFile = {
        "Steam/compatibilitytools.d/GE-Proton-Nix".source = pkgs.proton-ge-bin.steamcompattool;
        "Steam/compatibilitytools.d/Proton-CachyOS-Nix".source = pkgs.proton-cachyos-bin.steamcompattool;
      };

      # Deploy Lutris global defaults as writable files on every switch instead
      # of read-only /nix/store symlinks, so saving preferences in Lutris's UI
      # never fails with EROFS while still reproducing cleanly on fresh machines.
      home.activation.lutrisDeclarativeDefaults = lib.hm.dag.entryAfter ["writeBoundary"] ''
        LUTRIS_DIR="${config.xdg.dataHome}/lutris"
        if [ -d "${config.xdg.configHome}/lutris" ]; then
          LUTRIS_DIR="${config.xdg.configHome}/lutris"
        fi
        $DRY_RUN_CMD ${pkgs.coreutils}/bin/mkdir -p "$LUTRIS_DIR/runners"
        $DRY_RUN_CMD ${pkgs.coreutils}/bin/install -m 644 "${lutrisSystemYml}" "$LUTRIS_DIR/system.yml"
        $DRY_RUN_CMD ${pkgs.coreutils}/bin/install -m 644 "${lutrisWineYml}" "$LUTRIS_DIR/runners/wine.yml"
      '';
    };
  };
}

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

    # Lutris desktop/menu shortcuts hardcode Icon=lutris_<slug>, which resolves to
    # ~/.local/share/icons/hicolor/*/apps/lutris_<slug>.png. When a game has no
    # square icon on lutris.net (common for manual/non-Steam titles), shortcuts
    # show blank in Vicinae and desktop menus. This script automatically populates
    # missing hicolor icons from Lutris coverart, the Windows .exe PE icon, or
    # Lutris banners for any current or future game.
    syncLutrisIcons = pkgs.writeShellScript "sync-lutris-icons" ''
      set -euo pipefail
      shopt -s nullglob

      export PATH="${lib.makeBinPath (with pkgs; [coreutils gnugrep gnused findutils imagemagick icoutils systemd])}:$PATH"

      DATA_HOME="''${XDG_DATA_HOME:-$HOME/.local/share}"
      LUTRIS_DIR="$DATA_HOME/lutris"
      ICON_ROOT="$DATA_HOME/icons/hicolor"
      DIR_256="$ICON_ROOT/256x256/apps"
      DIR_128="$ICON_ROOT/128x128/apps"

      mkdir -p "$DIR_256" "$DIR_128"
      chmod 755 "$ICON_ROOT" "$ICON_ROOT/256x256" "$DIR_256" "$ICON_ROOT/128x128" "$DIR_128" 2>/dev/null || true

      declare -A slugs=()

      # Collect slugs from Lutris-generated desktop/menu shortcuts
      for f in "$DATA_HOME/applications"/net.lutris.*.desktop "$HOME/Desktop"/net.lutris.*.desktop; do
        icon=$(sed -n 's/^Icon=lutris_//p' "$f" | head -n 1)
        [ -n "$icon" ] && slugs["$icon"]=1
      done

      # Also collect slugs from Lutris coverart/banners so icons are ready upfront
      for f in "$LUTRIS_DIR/coverart"/* "$LUTRIS_DIR/banners"/*; do
        [ -f "$f" ] || continue
        base=$(basename "$f")
        slug="''${base%.*}"
        [ -n "$slug" ] && slugs["$slug"]=1
      done

      changed=0
      tmpdir=$(mktemp -d)
      trap 'rm -rf "$tmpdir"' EXIT

      render_square() {
        local src="$1" gravity="$2" dst256="$3" dst128="$4"
        magick "$src" -gravity "$gravity" -resize 256x256^ -extent 256x256 "$dst256" \
          && magick "$dst256" -resize 128x128 "$dst128" \
          && chmod 644 "$dst256" "$dst128"
      }

      for slug in "''${!slugs[@]}"; do
        dst256="$DIR_256/lutris_''${slug}.png"
        dst128="$DIR_128/lutris_''${slug}.png"
        if [ -s "$dst256" ] && [ -s "$dst128" ]; then
          continue
        fi

        created=0

        # 1. Prefer Lutris coverart (high-res portrait art, top-aligned square crop)
        for ext in png jpg jpeg webp; do
          src="$LUTRIS_DIR/coverart/''${slug}.''${ext}"
          if [ -s "$src" ] && render_square "$src" north "$dst256" "$dst128" 2>/dev/null; then
            created=1
            break
          fi
        done

        # 2. Fallback: extract embedded PE icon from the game's Windows .exe
        if [ "$created" -eq 0 ]; then
          for yml in "$LUTRIS_DIR/games/''${slug}"-*.yml "$LUTRIS_DIR/games/''${slug}.yml"; do
            [ -f "$yml" ] || continue
            exe=$(sed -n 's/^[[:space:]]*exe:[[:space:]]*//p' "$yml" | head -n 1 | sed "s/^['\"]//; s/['\"]$//")
            if [ -n "$exe" ] && [ -f "$exe" ]; then
              rm -rf "$tmpdir/ico" && mkdir -p "$tmpdir/ico"
              if wrestool -x -t 14 "$exe" -o "$tmpdir/ico/game.ico" 2>/dev/null \
                && [ -s "$tmpdir/ico/game.ico" ] \
                && icotool -x -o "$tmpdir/ico" "$tmpdir/ico/game.ico" 2>/dev/null; then
                best=$(ls -S "$tmpdir/ico"/*.png 2>/dev/null | head -n 1 || true)
                if [ -n "$best" ] && magick "$best" -background none -gravity center -resize 256x256 -extent 256x256 "$dst256" 2>/dev/null \
                  && magick "$dst256" -resize 128x128 "$dst128" 2>/dev/null; then
                  chmod 644 "$dst256" "$dst128"
                  created=1
                  break
                fi
              fi
            fi
          done
        fi

        # 3. Last fallback: Lutris banner art
        if [ "$created" -eq 0 ]; then
          for ext in png jpg jpeg webp; do
            src="$LUTRIS_DIR/banners/''${slug}.''${ext}"
            if [ -s "$src" ] && render_square "$src" center "$dst256" "$dst128" 2>/dev/null; then
              created=1
              break
            fi
          done
        fi

        if [ "$created" -eq 1 ]; then
          changed=1
        fi
      done

      if [ "$changed" -eq 1 ]; then
        # Remove stale hicolor icon-theme.cache so GTK/Qt/Vicinae see new icons
        rm -f "$ICON_ROOT/icon-theme.cache"
        if systemctl --user is-active --quiet vicinae.service 2>/dev/null; then
          systemctl --user restart vicinae.service || true
        fi
      fi
    '';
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

      # Automatically backfill missing hicolor icons whenever Lutris creates
      # shortcuts or adds games, so Vicinae and desktop menus always show icons.
      systemd.user.services.lutris-shortcut-icons = {
        Unit.Description = "Generate missing hicolor icons for Lutris game shortcuts";
        Service = {
          Type = "oneshot";
          ExecStart = "${syncLutrisIcons}";
        };
        Install.WantedBy = ["graphical-session.target"];
      };

      systemd.user.paths.lutris-shortcut-icons = {
        Unit.Description = "Watch Lutris shortcuts and artwork for missing icons";
        Path = {
          PathChanged = [
            "%h/.local/share/applications"
            "%h/.local/share/lutris/coverart"
            "%h/.local/share/lutris/banners"
            "%h/.local/share/lutris/games"
          ];
        };
        Install.WantedBy = ["graphical-session.target"];
      };
    };
  };
}

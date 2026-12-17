{inputs, ...}: {
  flake.nixosModules.noctaliaSpotify = {
    config,
    pkgs,
    lib,
    ...
  }: let
    username = config.myConfig.primaryUser;
    shell = config.myConfig.shell;

    spicetifyBin = "${pkgs.spicetify-cli}/bin/spicetify";

    comfyPin = inputs.sources.sourcePins.spicetify-comfy;
    comfySrc = pkgs.fetchFromGitHub comfyPin;

    spicetifyColorHook = pkgs.writeShellScriptBin "spicetify-noctalia-color-hook" ''
      set -euo pipefail
      PGREP="${pkgs.procps}/bin/pgrep"
      UMBRIEL="${lib.getExe config.programs.umbriel.package}"
      NIRI="${lib.getExe config.programs.niri.package}"
      JQ="${pkgs.jq}/bin/jq"
      WTYPE="${pkgs.wtype}/bin/wtype"
      RUNTIME_DIR="''${XDG_RUNTIME_DIR:-/tmp}"
      LOCK_DIR="$RUNTIME_DIR/spicetify-noctalia-color-hook.lock"

      # Do nothing unless Spotify is currently running.
      if ! "$PGREP" -f 'spotify|\.spotify-wrapped' >/dev/null 2>&1; then
        exit 0
      fi

      # Avoid overlapping key-injection runs.
      if ! mkdir "$LOCK_DIR" 2>/dev/null; then
        exit 0
      fi
      trap 'rmdir "$LOCK_DIR"' EXIT

      reload_spotify_window_niri() {
        focused_id="$($NIRI msg -j focused-window 2>/dev/null | $JQ -r '.id // empty' || true)"
        spotify_id="$($NIRI msg -j windows 2>/dev/null | $JQ -r 'map(select((((.app_id // "") | ascii_downcase | test("spotify")) or ((.title // "") | ascii_downcase | test("spotify")))) ) | first | .id // empty' || true)"

        if [ -n "$spotify_id" ]; then
          if [ "$focused_id" != "$spotify_id" ]; then
            $NIRI msg action focus-window --id "$spotify_id" >/dev/null 2>&1 || true
          fi
          sleep 0.02
          $WTYPE -k F5 >/dev/null 2>&1 || true
          if [ -n "$focused_id" ] && [ "$focused_id" != "$spotify_id" ]; then
            $NIRI msg action focus-window --id "$focused_id" >/dev/null 2>&1 || true
          fi
        fi
      }

      reload_spotify_window() {
        focused_id="$($UMBRIEL focused-window --json 2>/dev/null | $JQ -r '.id // empty' || true)"
        spotify_id="$($UMBRIEL windows --json 2>/dev/null | $JQ -r 'map(select((((.app_id // "") | ascii_downcase | test("spotify")) or ((.title // "") | ascii_downcase | test("spotify")))) ) | first | .id // empty' || true)"

        if [ -n "$spotify_id" ]; then
          if [ "$focused_id" != "$spotify_id" ]; then
            $UMBRIEL msg window-focus "$spotify_id" >/dev/null 2>&1 || true
          fi

          # Tiny delay so key event lands after focus transition.
          sleep 0.02
          $WTYPE -k F5 >/dev/null 2>&1 || true

          if [ -n "$focused_id" ] && [ "$focused_id" != "$spotify_id" ]; then
            $UMBRIEL msg window-focus "$focused_id" >/dev/null 2>&1 || true
          fi
        fi
      }

      if [ -n "''${NIRI_SOCKET:-}" ]; then
        reload_spotify_window_niri
      else
        reload_spotify_window
      fi
    '';

    comfySetupScript = pkgs.writeShellScript "spicetify-comfy-setup" ''
      set -euo pipefail
      SPICE="${spicetifyBin}"
      SPICE_CFG="$HOME/.config/spicetify"
      THEME_DIR="$SPICE_CFG/Themes/Comfy"
      SPICE_INI="$SPICE_CFG/config-xpui.ini"
      NEEDS_APPLY=0

      if [ ! -f "$THEME_DIR/user.css" ]; then
        ${pkgs.coreutils}/bin/rm -rf "$THEME_DIR"
        mkdir -p "$THEME_DIR"
        ${pkgs.coreutils}/bin/cp -r "${comfySrc}/Comfy/." "$THEME_DIR/"
        chmod -R u+w "$THEME_DIR"
        NEEDS_APPLY=1
      fi

      if [ ! -f "$SPICE_INI" ] || \
         ! ${pkgs.gnugrep}/bin/grep -Eq '^current_theme\s*=\s*Comfy$' "$SPICE_INI" || \
         ! ${pkgs.gnugrep}/bin/grep -Eq '^color_scheme\s*=\s*Comfy$' "$SPICE_INI" || \
         ! ${pkgs.gnugrep}/bin/grep -Eq '^custom_apps\s*=\s*marketplace$' "$SPICE_INI"; then
        NEEDS_APPLY=1
      fi

      "$SPICE" config current_theme Comfy
      "$SPICE" config color_scheme  Comfy

      if [ -f "$SPICE_INI" ]; then
        ${pkgs.gnused}/bin/sed -i -E \
          's|^custom_apps\s*=.*$|custom_apps           = marketplace|' \
          "$SPICE_INI"
      fi

      if [ "$NEEDS_APPLY" -eq 1 ]; then
        "$SPICE" -n restore backup apply 2>/dev/null || \
          "$SPICE" -n backup apply 2>/dev/null || true
      else
        echo "[spicetify] No setup changes detected; skipping apply."
      fi
    '';
  in {
    config = lib.mkMerge [
      (lib.mkIf shell.noctalia {
        home-manager.users.${username} = {lib, ...}: {
          home.packages = [
            spicetifyColorHook
            pkgs.wtype
            pkgs.jq
          ];

          home.activation.noctaliaSpotifySetup = lib.hm.dag.entryAfter ["writeBoundary"] ''
            ${comfySetupScript}
          '';

          home.activation.noctaliaTemplateCleanup = lib.hm.dag.entryAfter ["writeBoundary"] ''
            rm -f "$HOME/.config/noctalia/user-templates.toml"
            rm -f "$HOME/.config/noctalia/templates/comfy-color.ini.tmpl"
          '';
        };
      })

      (lib.mkIf (!shell.noctalia) {
        home-manager.users.${username} = {lib, ...}: {
          home.activation.noctaliaSpotifyCleanup = lib.hm.dag.entryAfter ["writeBoundary"] ''
            rm -rf "$HOME/.config/spicetify/Themes/Comfy"
          '';
        };
      })
    ];
  };
}

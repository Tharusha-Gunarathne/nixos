{inputs, ...}: {
  flake.nixosModules.umbriel = {
    config,
    pkgs,
    ...
  }: let
    username = config.myConfig.primaryUser;
    configPath = "${config.myConfig.repoRoot}/modules/features/software/umbriel/config.toml";

    # Umbriel has no double-tap binds. The bare "Mod" bind (fires on release,
    # cancelled by any other key) runs this; the second tap within 400 ms
    # opens Vicinae, a lone tap does nothing.
    superDoubleTap = pkgs.writeShellApplication {
      name = "umbriel-super-double-tap";
      runtimeInputs = [pkgs.coreutils];
      text = ''
        stamp="''${XDG_RUNTIME_DIR:-/tmp}/umbriel-super-tap"
        now=$(date +%s%3N)
        last=$(cat "$stamp" 2>/dev/null || echo 0)
        if (( now - last < 400 )); then
          rm -f "$stamp"
          exec vicinae toggle
        fi
        echo "$now" > "$stamp"
      '';
    };
  in {
    imports = [inputs.umbriel.nixosModules.default];

    programs.umbriel.enable = true;

    # Linked to the checkout (not the store) so live edits and Noctalia's
    # theme hook, which rewrites [include.optional], keep working.
    home-manager.users.${username} = {config, ...}: {
      home.packages = [superDoubleTap];

      xdg.configFile."umbriel/config.toml".source =
        config.lib.file.mkOutOfStoreSymlink configPath;
    };
  };
}

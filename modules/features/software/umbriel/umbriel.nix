{inputs, ...}: {
  flake.nixosModules.umbriel = {config, ...}: let
    username = config.myConfig.primaryUser;
    configPath = "${config.myConfig.repoRoot}/modules/features/software/umbriel/config.toml";
  in {
    imports = [inputs.umbriel.nixosModules.default];

    programs.umbriel.enable = true;

    # Linked to the checkout (not the store) so live edits and Noctalia's
    # theme hook, which rewrites [include.optional], keep working.
    home-manager.users.${username} = {config, ...}: {
      xdg.configFile."umbriel/config.toml".source =
        config.lib.file.mkOutOfStoreSymlink configPath;
    };
  };
}

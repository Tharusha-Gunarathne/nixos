{...}: {
  flake.nixosModules.niri = {
    config,
    pkgs,
    ...
  }: let
    username = config.myConfig.primaryUser;
    configPath = "${config.myConfig.repoRoot}/modules/features/desktop/niri/config.kdl";
  in {
    programs.niri = {
      enable = true;
      # nixpkgs niri: built with the system graphics stack and served by
      # cache.nixos.org.
      package = pkgs.niri;
    };

    home-manager.users.${username} = {config, ...}: {
      xdg.configFile."niri/config.kdl" = {
        source = config.lib.file.mkOutOfStoreSymlink configPath;
      };
    };
  };
}

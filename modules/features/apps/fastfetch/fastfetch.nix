{...}: {
  flake.nixosModules.fastfetch = {config, ...}: let
    username = config.myConfig.primaryUser;
  in {
    home-manager.users.${username} = {...}: {
      programs.fastfetch.enable = true;
      xdg.configFile."fastfetch/config.jsonc".source = ./config.jsonc;
    };
  };
}

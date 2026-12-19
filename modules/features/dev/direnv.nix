{...}: {
  flake.nixosModules.direnv = {config, ...}: let
    username = config.myConfig.primaryUser;
  in {
    home-manager.users.${username} = {...}: {
      programs.direnv = {
        enable = true;
        nix-direnv.enable = true;
        enableFishIntegration = true;
        enableGitIntegration = true;
      };
    };
  };
}

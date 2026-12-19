{...}: {
  flake.nixosModules.fish = {config, ...}: let
    username = config.myConfig.primaryUser;
  in {
    # Enables vendor completions from nixpkgs packages
    programs.fish.enable = true;

    home-manager.users.${username} = {...}: {
      programs.fish = {
        enable = true;
        interactiveShellInit = "set fish_greeting";
      };

      programs.oh-my-posh = {
        enable = true;
        enableFishIntegration = true;
        useTheme = "hul10";
      };
    };
  };
}

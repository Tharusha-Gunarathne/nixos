{localConfig, ...}: {
  flake.nixosModules.git = {config, ...}: let
    username = config.myConfig.primaryUser;
  in {
    home-manager.users.${username} = {...}: {
      # gh can't write the credential helper itself: ~/.config/git/config
      # is a read-only nix store link, so declare it here.
      programs.gh = {
        enable = true;
        gitCredentialHelper.enable = true;
      };

      programs.delta = {
        enable = true;
        enableGitIntegration = true;
        options = {
          navigate = true;
          line-numbers = true;
        };
      };

      programs.git = {
        enable = true;
        ignores = [
          ".envrc"
          ".devenv/"
          "devenv.local.nix"
        ];
        settings = {
          user = {
            name = localConfig.user.git_name;
            email = localConfig.user.git_email;
          };
          init.defaultBranch = "main";
          pull.rebase = true;
          push.autoSetupRemote = true;
          rerere.enabled = true;
          merge.conflictStyle = "zdiff3";
          diff.algorithm = "histogram";
          fetch.prune = true;
        };
      };
    };
  };
}

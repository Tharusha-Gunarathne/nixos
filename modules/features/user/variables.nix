{...}: {
  flake.nixosModules.variables = {
    config,
    lib,
    pkgs,
    ...
  }: let
    username = config.myConfig.primaryUser;
  in {
    home-manager.users.${username} = {...}: {
      xdg.userDirs = {
        enable = true;
        createDirectories = true;
        setSessionVariables = true;
        desktop = "$HOME/Desktop";
        download = "$HOME/Downloads";
        templates = "$HOME/Templates";
        publicShare = "$HOME/Public";
        documents = "$HOME/Documents";
        music = "$HOME/Music";
        pictures = "$HOME/Pictures";
        videos = "$HOME/Videos";
      };

      home.sessionPath = [
        "$HOME/.local/bin"
        "$HOME/.local/share/npm/bin"
        "$HOME/.bun/bin"
        "$HOME/.local/share/go/bin"
        "$HOME/.local/share/cargo/bin"
      ];

      home.sessionVariables = {
        XDG_SESSION_TYPE = "wayland";
        NIXOS_OZONE_WL = "1";
        GI_TYPELIB_PATH = "/run/current-system/sw/lib/girepository-1.0";
        NPM_CONFIG_PREFIX = "$HOME/.local/share/npm";
        GOPATH = "$HOME/.local/share/go";
        CARGO_HOME = "$HOME/.local/share/cargo";
        RUSTUP_HOME = "$HOME/.local/share/rustup";
      };

      # Read the GitHub PAT at shell startup from .env.local so it never
      # enters /nix/store. Falls back to "" if absent.
      home.sessionVariablesExtra = ''
        if [ -r ${lib.escapeShellArg "${config.myConfig.repoRoot}/.env.local"} ]; then
          export GITHUB_PERSONAL_ACCESS_TOKEN="$(
            ${pkgs.python3}/bin/python3 ${../core/local-value.py} \
              ${lib.escapeShellArg "${config.myConfig.repoRoot}/.env.local"} github access_token
          )"
        fi
      '';
    };
  };
}

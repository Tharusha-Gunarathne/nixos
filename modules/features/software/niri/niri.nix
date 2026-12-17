{inputs, ...}: {
  flake.nixosModules.niri = {
    config,
    pkgs,
    ...
  }: let
    username = config.myConfig.primaryUser;
    shell = config.myConfig.shell;
    configPath = "${config.myConfig.repoRoot}/modules/features/software/niri/config.kdl";
  in {
    programs.niri = {
      enable = true;
      # nixpkgs niri: built with the system graphics stack and served by
      # cache.nixos.org (niri-flake's niri-unstable had no cached build).
      package = pkgs.niri;
    };

    home-manager.users.${username} = {
      config,
      lib,
      pkgs,
      ...
    }: {
      xdg.configFile."niri/config.kdl" = {
        source = config.lib.file.mkOutOfStoreSymlink "${configPath}";
      };

      home.activation.niriCleanupShellIncludes = lib.hm.dag.entryAfter ["writeBoundary"] ''
        NIRI_CONFIG="${configPath}"
        if [ -f "$NIRI_CONFIG" ] && [ "${
          if shell.noctalia
          then "true"
          else "false"
        }" != "true" ]; then
          ${pkgs.gnused}/bin/sed -i '/^[[:space:]]*include "\(\.\/\)\?noctalia\.kdl"[[:space:]]*$/d' "$NIRI_CONFIG"
        fi
      '';
    };
  };
}

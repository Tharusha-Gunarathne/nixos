{...}: {
  flake.nixosModules.homeManager = {
    config,
    utils,
    ...
  }: let
    username = config.myConfig.primaryUser;
  in {
    home-manager = {
      useGlobalPkgs = true;
      useUserPackages = true;
      backupFileExtension = "backup";

      users.${username} = {
        home.username = username;
        home.homeDirectory = "/home/${username}";
        home.stateVersion = "25.11";
        systemd.user.startServices = "sd-switch";
      };
    };

    systemd.services."home-manager-${utils.escapeSystemdPath username}" = {
      after = ["dbus.service" "network-online.target"];
      wants = ["dbus.service" "network-online.target"];
      serviceConfig = {
        Restart = "on-failure";
        RestartSec = "3s";
      };
    };
  };
}

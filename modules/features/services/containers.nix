{...}: {
  flake.nixosModules.containers = {
    config,
    pkgs,
    ...
  }: let
    username = config.myConfig.primaryUser;
  in {
    # Rootless, socket-activated Podman (0 MB RAM at boot) with Docker CLI
    # compatibility, DNS for Compose networks, and GPU passthrough via CDI.
    virtualisation.containers.enable = true;
    virtualisation.podman = {
      enable = true;
      dockerCompat = true;
      dockerSocket.enable = true;
      defaultNetwork.settings.dns_enabled = true;
    };

    hardware.nvidia-container-toolkit.enable = true;

    home-manager.users.${username} = {...}: {
      home.packages = with pkgs; [
        podman-compose
        distrobox
      ];
    };
  };
}

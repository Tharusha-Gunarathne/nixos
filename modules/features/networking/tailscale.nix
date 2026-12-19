{localConfig, ...}: {
  flake.nixosModules.tailscale = {
    config,
    lib,
    pkgs,
    ...
  }: let
    username = config.myConfig.primaryUser;

    tsConfig = localConfig.tailscale or {};
    authKey = tsConfig.auth_key or "";
    hasKey = authKey != "";
  in {
    services.tailscale = {
      enable = true;
      openFirewall = true;
      useRoutingFeatures = "client";
      authKeyFile = lib.mkIf hasKey "/run/tailscale-authkey";
    };

    boot.kernel.sysctl."net.ipv4.ip_forward" = 1;

    networking.firewall.trustedInterfaces = ["tailscale0"];

    # Write the key to /run (tmpfs) at activation so it never touches /nix/store;
    # NixOS's built-in tailscaled-autoconnect.service consumes authKeyFile on boot.
    system.activationScripts.tailscaleAuthKey = lib.mkIf hasKey (
      lib.stringAfter ["etc"] ''
        set -euo pipefail
        KEY_FILE="/run/tailscale-authkey"
        install -m 0600 /dev/null "$KEY_FILE"
        ${pkgs.python3}/bin/python3 ${../core/local-value.py} \
          ${lib.escapeShellArg "${config.myConfig.repoRoot}/.env.local"} tailscale auth_key > "$KEY_FILE"
      ''
    );

    environment.systemPackages = [
      (pkgs.writeShellScriptBin "ts-up" ''
        exec sudo ${pkgs.tailscale}/bin/tailscale up "$@"
      '')
      (pkgs.writeShellScriptBin "ts-down" ''
        exec sudo ${pkgs.tailscale}/bin/tailscale down "$@"
      '')
      (pkgs.writeShellScriptBin "ts-status" ''
        exec ${pkgs.tailscale}/bin/tailscale status "$@"
      '')
      (pkgs.writeShellScriptBin "ts-ip" ''
        exec ${pkgs.tailscale}/bin/tailscale ip "$@"
      '')
      (pkgs.writeShellScriptBin "ts-logout" ''
        exec sudo ${pkgs.tailscale}/bin/tailscale logout "$@"
      '')
    ];

    home-manager.users.${username} = {...}: {
      xdg.desktopEntries.tailscale-admin = {
        name = "Tailscale Admin";
        comment = "Open Tailscale admin console";
        exec = "xdg-open https://login.tailscale.com/admin";
        icon = "network-vpn";
        terminal = false;
        categories = ["Network" "System"];
      };
    };
  };
}

{...}: {
  flake.nixosModules.network = {
    config,
    lib,
    pkgs,
    ...
  }: let
    net = config.myConfig.network;
    wifiIface = net.wifiInterface;
    hasStaticIp = net.staticIp != "";
  in {
    environment.systemPackages = with pkgs; [iw pciutils];

    networking.hostName = "nixos";
    networking.networkmanager.enable = true;
    networking.modemmanager.enable = false;
    networking.enableIPv6 = false;

    # Don't block boot / login waiting for Wi-Fi association.
    systemd.services.NetworkManager-wait-online.enable = false;

    services.resolved.enable = true;

    # Allow TUN VPN/proxy traffic (Throne, ProtonVPN, VPS routing) without
    # accumulating duplicate rules across firewall reloads.
    networking.firewall = {
      allowedTCPPorts = net.extraTcpPorts;

      extraCommands = ''
        iptables -I INPUT   -i tun+ -j ACCEPT
        iptables -I FORWARD -i tun+ -j ACCEPT
        iptables -I FORWARD -o tun+ -j ACCEPT
      '';

      extraStopCommands = ''
        iptables -D INPUT   -i tun+ -j ACCEPT 2>/dev/null || true
        iptables -D FORWARD -i tun+ -j ACCEPT 2>/dev/null || true
        iptables -D FORWARD -o tun+ -j ACCEPT 2>/dev/null || true
      '';
    };

    networking.interfaces.${wifiIface}.ipv4.addresses = lib.optionals hasStaticIp [
      {
        address = net.staticIp;
        prefixLength = net.prefixLength;
      }
    ];

    # Recover Wi-Fi if NetworkManager misses the radio on boot.
    # Uses `after` only (no bindsTo) so it never blocks multi-user.target.
    systemd.services.networkmanager-wifi-recover = {
      description = "Recover WiFi if NetworkManager missed ${wifiIface} on boot";
      after = [
        "sys-subsystem-net-devices-${wifiIface}.device"
        "NetworkManager.service"
      ];
      wants = ["sys-subsystem-net-devices-${wifiIface}.device"];
      wantedBy = ["multi-user.target"];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = pkgs.writeShellScript "wifi-recover" ''
          sleep 3
          WIFI_STATE=$(${pkgs.networkmanager}/bin/nmcli radio wifi 2>/dev/null || echo "unknown")
          if [ "$WIFI_STATE" = "disabled" ] || [ "$WIFI_STATE" = "unknown" ]; then
            ${pkgs.networkmanager}/bin/nmcli radio wifi on
            sleep 1
          fi
          WIFI_DEV=$(${pkgs.networkmanager}/bin/nmcli -t -f DEVICE,TYPE dev 2>/dev/null | grep ":wifi" | cut -d: -f1)
          if [ -z "$WIFI_DEV" ]; then
            ${pkgs.systemd}/bin/systemctl try-restart NetworkManager.service
          fi
        '';
      };
    };
  };
}

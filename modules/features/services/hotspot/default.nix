# WiFi hotspot with concurrent AP + STA on a single radio.
#
# Commands:
#   sudo start-hotspot [-id <ssid>] [-pw <password> | -nopw]
#   sudo stop-hotspot
#   hotspot-status [--json]
#   hotspot-clients
#   sudo hotspot-kick <mac>
#   sudo hotspot-secret [--default]
#   sudo hotspot-reset
{localConfig, ...}: {
  flake.nixosModules.hotspot = {
    config,
    lib,
    pkgs,
    ...
  }: let
    hs = localConfig.hotspot or {};
    ssid = hs.ssid or "MyHotspot";
    staIface = config.myConfig.network.wifiInterface;
    apIface = "ap0";
    hotspotUser = config.myConfig.primaryUser;

    apGateway = "10.42.0.1";
    apCidr = "10.42.0.0/24";
    dhcpStart = "10.42.0.10";
    dhcpEnd = "10.42.0.100";

    readPassword = "${pkgs.python3}/bin/python3 ${../../core/local-value.py} ${lib.escapeShellArg "${config.myConfig.repoRoot}/.env.local"} hotspot password";

    scriptPath = lib.makeBinPath (with pkgs; [
      coreutils
      dnsmasq
      gawk
      gnugrep
      gnused
      hostapd
      iproute2
      iptables
      iw
      jq
    ]);

    scriptEnv = ''
      export PATH="${scriptPath}:/run/wrappers/bin:/run/current-system/sw/bin"
      STA=${lib.escapeShellArg staIface}
      AP=${lib.escapeShellArg apIface}
      DEFAULT_SSID=${lib.escapeShellArg ssid}
      READ_PASSWORD=${lib.escapeShellArg readPassword}
      AP_GATEWAY=${lib.escapeShellArg apGateway}
      AP_CIDR=${lib.escapeShellArg apCidr}
      DHCP_START=${lib.escapeShellArg dhcpStart}
      DHCP_END=${lib.escapeShellArg dhcpEnd}
      source ${./scripts/common.sh}
    '';

    mkHotspotScript = name: scriptFile:
      pkgs.writeShellScriptBin name ''
        ${scriptEnv}
        ${builtins.readFile scriptFile}
      '';

    startHotspot = mkHotspotScript "start-hotspot" ./scripts/start-hotspot.sh;
    stopHotspot = mkHotspotScript "stop-hotspot" ./scripts/stop-hotspot.sh;
    hotspotStatus = mkHotspotScript "hotspot-status" ./scripts/hotspot-status.sh;

    removeApInterface = pkgs.writeShellScript "remove-ap0" ''
      ${pkgs.iw}/bin/iw dev "${apIface}" del 2>/dev/null || true
    '';

    # Create ap0 once when the STA interface first comes up each boot so the
    # single radio's one-time reassociation blip happens silently at connect.
    createApOnConnect = pkgs.writeShellScript "hotspot-dispatcher" ''
      #!/bin/sh
      INTERFACE="$1"
      ACTION="$2"
      if [ "$INTERFACE" = "${staIface}" ] && [ "$ACTION" = "up" ]; then
        ${pkgs.iw}/bin/iw dev "${staIface}" interface add "${apIface}" type __ap 2>/dev/null || true
        ${pkgs.iproute2}/bin/ip link set "${apIface}" down 2>/dev/null || true
      fi
    '';

    hotspotClients = pkgs.writeShellScriptBin "hotspot-clients" ''
      echo "[hotspot] Clients on ${apIface}:"
      ${pkgs.iproute2}/bin/ip neigh show dev "${apIface}" 2>/dev/null \
        | ${pkgs.gnugrep}/bin/grep -v FAILED \
        || echo "  (none yet, or hotspot not active)"
    '';

    hotspotStations = pkgs.writeShellScriptBin "hotspot-stations" ''
      set -o pipefail
      AP="''${1:-${apIface}}"
      case "$AP" in (*[!a-zA-Z0-9_-]*) echo "hotspot-stations: bad interface" >&2; exit 1 ;; esac
      ${pkgs.iw}/bin/iw dev "$AP" station dump
    '';

    hotspotKick = pkgs.writeShellScriptBin "hotspot-kick" ''
      set -o pipefail
      MAC="''${1:-}"
      H="[0-9a-fA-F][0-9a-fA-F]"
      case "$MAC" in
        $H:$H:$H:$H:$H:$H) : ;;
        *) echo "hotspot-kick: expected a MAC address, got: $MAC" >&2; exit 1 ;;
      esac
      if [ ! -S /run/hostapd/${apIface} ]; then
        echo "hotspot-kick: hostapd control socket not found; is the hotspot running?" >&2
        exit 1
      fi
      ${pkgs.hostapd}/bin/hostapd_cli -p /run/hostapd -i ${apIface} deauthenticate "$MAC"
    '';

    hotspotSecret = pkgs.writeShellScriptBin "hotspot-secret" ''
      set -o pipefail
      if [ "''${1:-}" = "--default" ]; then
        ${readPassword}
        printf '\n'
        exit 0
      fi
      CONF=/run/hostapd-ap0.conf
      [ -f "$CONF" ] || exit 0
      ${pkgs.gnused}/bin/sed -n 's/^wpa_passphrase=//p' "$CONF" | head -n1
    '';

    hotspotReset = pkgs.writeShellScriptBin "hotspot-reset" ''
      set -euo pipefail
      echo "[hotspot] Resetting ${apIface} (stop and remove)..."
      ${stopHotspot}/bin/stop-hotspot || true
      ${removeApInterface}
      echo "[hotspot] Done. ${apIface} will be recreated automatically next"
      echo "time ${staIface} reconnects, or run start-hotspot now to recreate it immediately."
    '';
  in {
    # Self-contained NAT forwarding (does not rely on tailscale.nix).
    boot.kernel.sysctl."net.ipv4.ip_forward" = lib.mkDefault 1;

    environment.systemPackages = [
      pkgs.hostapd
      pkgs.dnsmasq
      pkgs.iptables
      startHotspot
      stopHotspot
      hotspotStatus
      hotspotClients
      hotspotReset
      hotspotSecret
      hotspotStations
      hotspotKick
    ];

    # Passwordless sudo for the 6 privileged hotspot helpers driven by the
    # Noctalia hotspot plugin. hotspot-status stays unprivileged.
    security.sudo.extraRules = [
      {
        users = [hotspotUser];
        commands = let
          paths = [
            "/run/current-system/sw/bin/start-hotspot"
            "/run/current-system/sw/bin/stop-hotspot"
            "/run/current-system/sw/bin/hotspot-reset"
            "/run/current-system/sw/bin/hotspot-secret"
            "/run/current-system/sw/bin/hotspot-stations"
            "/run/current-system/sw/bin/hotspot-kick"
            "${startHotspot}/bin/start-hotspot"
            "${stopHotspot}/bin/stop-hotspot"
            "${hotspotReset}/bin/hotspot-reset"
            "${hotspotSecret}/bin/hotspot-secret"
            "${hotspotStations}/bin/hotspot-stations"
            "${hotspotKick}/bin/hotspot-kick"
          ];
        in
          map (command: {
            inherit command;
            options = ["NOPASSWD" "SETENV"];
          })
          paths;
      }
    ];

    networking.networkmanager.unmanaged = ["interface-name:${apIface}"];
    networking.firewall.trustedInterfaces = [apIface];
    networking.networkmanager.dispatcherScripts = [
      {
        source = createApOnConnect;
        type = "basic";
      }
    ];
  };
}

{inputs, ...}: {
  flake.nixosModules.kdeconnect = {
    config,
    lib,
    pkgs,
    ...
  }: let
    username = config.myConfig.primaryUser;
    bridge = pkgs.kdeconnect-portal-fix;
  in {
    # Colocated overlay for RemoteDesktop portal backend under Niri.
    nixpkgs.overlays = [
      (final: _: {
        kdeconnect-portal-fix =
          final.callPackage ./kdeconnect-portal-fix/_package.nix
          {
            src = final.fetchFromGitHub {
              inherit (inputs.sources.sourcePins.kdeconnectPortalFix) owner repo rev hash;
            };
          };
      })
    ];

    # Opens required firewall ports and installs the kdeconnect package.
    programs.kdeconnect.enable = true;

    # Noctalia phone-operate plugin shells out to gdbus for KDE Connect
    # devices and scrcpy for screen casting.
    environment.systemPackages = [(lib.getBin pkgs.glib) pkgs.scrcpy];

    # Route RemoteDesktop to the bridge under Niri (shadows packaged
    # niri-portals.conf, so its defaults + Luciole file chooser are repeated).
    xdg.portal.config.niri = {
      default = ["gnome" "gtk"];
      "org.freedesktop.impl.portal.Access" = ["gtk"];
      "org.freedesktop.impl.portal.Notification" = ["gtk"];
      "org.freedesktop.impl.portal.Secret" = ["gnome-keyring"];
      "org.freedesktop.impl.portal.FileChooser" = ["luciole" "gtk"];
      "org.freedesktop.impl.portal.RemoteDesktop" = ["hypr-kdeconnect"];
    };

    home-manager.users.${username} = {...}: {
      # Ensures kdeconnectd runs in the user session on non-KDE desktops.
      services.kdeconnect.enable = true;

      # RemoteDesktop portal bridge — makes remote input work under Niri.
      home.packages = [bridge];

      xdg.dataFile."xdg-desktop-portal/portals/hypr-kdeconnect.portal".source = "${bridge}/share/xdg-desktop-portal/portals/hypr-kdeconnect.portal";
      xdg.dataFile."dbus-1/services/org.freedesktop.impl.portal.desktop.hypr_kdeconnect.service".source = "${bridge}/share/dbus-1/services/org.freedesktop.impl.portal.desktop.hypr_kdeconnect.service";

      systemd.user.services.hypr-kdeconnect-portal = {
        Unit = {
          Description = "KDE Connect RemoteDesktop portal bridge";
          After = ["graphical-session.target"];
          PartOf = ["graphical-session.target"];
        };
        Service = {
          ExecStart = "${bridge}/bin/hypr-kdeconnect-portal";
          Restart = "on-failure";
          RestartSec = 2;
        };
        Install.WantedBy = ["graphical-session.target"];
      };
    };
  };
}

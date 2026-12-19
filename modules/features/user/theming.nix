{...}: {
  flake.nixosModules.theming = {
    pkgs,
    config,
    ...
  }: let
    username = config.myConfig.primaryUser;
  in {
    # Exposed in /run/current-system/sw/share/icons for /usr/share/icons symlink
    # (needed by Flatpaks / legacy apps) and desktop schemas.
    environment.systemPackages = with pkgs; [
      adwaita-icon-theme
      papirus-icon-theme
      adw-gtk3
      gsettings-desktop-schemas
      bibata-cursors
    ];

    programs.dconf.enable = true;

    environment.pathsToLink = [
      "/share/gsettings-schemas/gsettings-desktop-schemas-${pkgs.gsettings-desktop-schemas.version}"
    ];

    systemd.tmpfiles.rules = [
      "d /usr/share 0755 root root -"
      "L+ /usr/share/icons - - - - /run/current-system/sw/share/icons"
    ];

    home-manager.users.${username} = {
      pkgs,
      lib,
      ...
    }: {
      home.packages = [pkgs.qt6Packages.qt6ct];

      home.sessionVariables.QT_QPA_PLATFORMTHEME = "qt6ct";
      systemd.user.sessionVariables = {
        QT_QPA_PLATFORMTHEME = "qt6ct";
        ICON_THEME = "Papirus-Dark";
      };

      gtk = {
        enable = true;
        font = {
          name = "Ubuntu Sans";
          size = 11;
          package = pkgs.ubuntu-sans;
        };
        theme = {
          name = "adw-gtk3-dark";
          package = pkgs.adw-gtk3;
        };
        iconTheme = {
          name = "Papirus-Dark";
          package = pkgs.papirus-icon-theme;
        };
        cursorTheme = {
          name = "Bibata-Modern-Ice";
          package = pkgs.bibata-cursors;
          size = 20;
        };
        gtk4.theme = null;
      };

      home.pointerCursor = {
        enable = true;
        name = "Bibata-Modern-Ice";
        package = pkgs.bibata-cursors;
        size = 20;
        gtk.enable = true;
        x11.enable = true;
      };

      dconf.settings."org/gnome/desktop/interface" = {
        color-scheme = "prefer-dark";
        gtk-theme = "adw-gtk3-dark";
        icon-theme = "Papirus-Dark";
        font-name = lib.mkForce "Ubuntu Sans 11";
        document-font-name = "Ubuntu Sans 11";
        monospace-font-name = "JetBrains Mono Nerd Font 10";
        cursor-theme = "Bibata-Modern-Ice";
        cursor-size = 20;
      };

      xdg.configFile."qt6ct/qt6ct.conf".text = ''
        [Appearance]
        icon_theme=Papirus-Dark
        style=adwaita-dark
        standard_dialogs=default

        [Fonts]
        fixed="JetBrainsMono Nerd Font,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
        general="Ubuntu Sans,11,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"

        [Interface]
        activate_item_on_single_click=1
        buttonbox_layout=0
        cursor_flash_time=1000
        dialog_buttons_have_icons=1
        double_click_interval=400
        keyboard_scheme=2
        menus_have_icons=true
        show_shortcuts_in_context_menus=true
        toolbutton_style=4
        wheel_scroll_lines=3
      '';
    };
  };
}

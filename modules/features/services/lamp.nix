{...}: {
  flake.nixosModules.lamp = {
    config,
    lib,
    pkgs,
    ...
  }: let
    username = config.myConfig.primaryUser;
    php = pkgs.php83.buildEnv {
      extensions = {
        enabled,
        all,
      }:
        pkgs.lib.unique (enabled ++ (with all; [pdo_mysql mysqli mbstring curl zip gd]));
    };

    lampStart = pkgs.writeShellScriptBin "lamp-start" ''
      exec sudo ${pkgs.systemd}/bin/systemctl start mysql.service httpd.service
    '';
    lampStop = pkgs.writeShellScriptBin "lamp-stop" ''
      exec sudo ${pkgs.systemd}/bin/systemctl stop httpd.service mysql.service
    '';
    lampStatus = pkgs.writeShellScriptBin "lamp-status" ''
      exec ${pkgs.systemd}/bin/systemctl status httpd.service mysql.service --no-pager
    '';
  in {
    # Apache (on-demand via lamp-start / lamp-stop to save RAM at boot)
    services.httpd = {
      enable = true;
      enablePHP = true;
      phpPackage = php;
      adminAddr = "admin@localhost";

      virtualHosts."localhost" = {
        listen = [
          {
            ip = "127.0.0.1";
            port = 80;
          }
        ];
        documentRoot = "/var/www/html";
        extraConfig = ''
          <Directory "/var/www/html">
            Options Indexes FollowSymLinks
            AllowOverride All
            Require all granted
          </Directory>

          # adminer — general phpMyAdmin-equivalent, not tied to any one project
          Alias /adminer ${pkgs.adminer}/share/adminer
          <Directory "${pkgs.adminer}/share/adminer">
            DirectoryIndex adminer.php
            Options FollowSymLinks
            AllowOverride All
            Require all granted
          </Directory>
        '';
      };
    };

    # MariaDB (MySQL drop-in, on-demand via lamp-start / lamp-stop)
    services.mysql = {
      enable = true;
      package = pkgs.mariadb;
      settings.mysqld = {
        bind-address = "127.0.0.1";
      };
    };

    # Keep Apache and MariaDB stopped at boot until explicitly started.
    systemd.services.httpd.wantedBy = lib.mkForce [];
    systemd.services.mysql.wantedBy = lib.mkForce [];

    # Web root with correct permissions
    systemd.tmpfiles.rules = [
      "d /var/www/html 0755 wwwrun wwwrun -"
    ];

    # CLI tools & on-demand helpers
    environment.systemPackages = with pkgs; [
      php
      php83Packages.composer
      mariadb
      adminer
      lampStart
      lampStop
      lampStatus
    ];

    # Give primary user access to web root
    users.users.${username}.extraGroups = ["wwwrun"];
  };
}

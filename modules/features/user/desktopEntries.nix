{localConfig, ...}: {
  flake.nixosModules.desktopEntries = {config, lib, pkgs, ...}: {
    home-manager.users.${config.myConfig.primaryUser} = {lib, ...}: {
      # Optional private launchers live only in the ignored local TOML file.
      xdg.desktopEntries =
        lib.mapAttrs (_: entry:
          builtins.removeAttrs entry ["command"]
          // lib.optionalAttrs (entry ? command) {
            exec = toString (pkgs.writeShellScript "local-desktop-launcher" entry.command);
          }) (localConfig.desktop_entries or {});

      # "Open With > Use as default" writes mimeapps.list; a store symlink is read-only.
      # shortcut: GUI-set defaults reset on rebuild, declare lasting ones in xdg.mimeApps.
      xdg.configFile."mimeapps.list".force = true;
      home.activation.writableMimeapps = lib.hm.dag.entryAfter ["linkGeneration"] ''
        f="$HOME/.config/mimeapps.list"
        if [ -L "$f" ]; then
          run cp --remove-destination "$(readlink -f "$f")" "$f"
          run chmod u+w "$f"
        fi
      '';
    };
  };
}

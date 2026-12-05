{inputs, ...}: {
  flake.nixosModules.luciole = {config, ...}: let
    username = config.myConfig.primaryUser;
  in {
    imports = [inputs.luciole.nixosModules.default];

    programs.luciole.enable = true;
    # Trash and remote folders (sftp, smb, WebDAV) need GVfs.
    services.gvfs.enable = true;

    # Folders open in Luciole (Nautilus is not installed).
    home-manager.users.${username} = {...}: {
      xdg.mimeApps.defaultApplications."inode/directory" = ["dev.noctalia.luciole.desktop"];
    };
  };
}

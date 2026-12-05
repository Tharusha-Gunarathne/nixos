{inputs, ...}: {
  flake.nixosModules.luciole = {...}: {
    imports = [inputs.luciole.nixosModules.default];

    programs.luciole.enable = true;
    # Trash and remote folders (sftp, smb, WebDAV) need GVfs.
    services.gvfs.enable = true;
  };
}

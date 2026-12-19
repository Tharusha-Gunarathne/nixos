{self, ...}: {
  flake.nixosModules.development = {
    pkgs,
    config,
    lib,
    ...
  }: let
    # Wrap uv with nix-ld libraries on LD_LIBRARY_PATH so Nix-built Python
    # binaries invoked under uv can dlopen manylinux wheels without polluting
    # global LD_LIBRARY_PATH.
    nixLdPath = lib.makeLibraryPath config.programs.nix-ld.libraries;
    uvWrapped = pkgs.symlinkJoin {
      name = "uv-wrapped-${pkgs.uv.version}";
      paths = [pkgs.uv];
      nativeBuildInputs = [pkgs.makeWrapper];
      postBuild = ''
        wrapProgram "$out/bin/uv" --prefix LD_LIBRARY_PATH : "${nixLdPath}"
        if [ -e "$out/bin/uvx" ]; then
          wrapProgram "$out/bin/uvx" --prefix LD_LIBRARY_PATH : "${nixLdPath}"
        fi
      '';
    };
  in {
    imports = [
      self.nixosModules.gns3
      # Disabled for now while cross-OS sync is stabilized (kept in dev/claudeSync/).
      # self.nixosModules.claudeSync
      self.nixosModules.python
      self.nixosModules.vscode
      self.nixosModules.adb
      self.nixosModules.arduino
      self.nixosModules.lamp
      self.nixosModules.neovim
    ];

    environment.systemPackages = with pkgs; [
      # Compilers / build toolchain
      gcc
      gnumake
      gdb
      pkg-config
      nil # nix language server
      javaPackages.compiler.temurin-bin.jre-25
    ];

    home-manager.users.${config.myConfig.primaryUser} = {pkgs, ...}: {
      home.packages = with pkgs; [
        # Language runtimes / package managers
        uvWrapped
        nodejs
        bun
        devenv
        octaveFull
        go

        # IDEs
        webstorm
        pycharm
        intellij-idea
        datagrip
        rust-rover
        antigravity-ide

        # Dev-adjacent tooling
        postman
        firebase-tools
        devtoolbox
        nasm
        binutils

        # CLI tooling
        claude-code
        codex
        antigravity-cli

        antlr

        # Miscellaneous
        lmstudio
      ];
    };
  };
}

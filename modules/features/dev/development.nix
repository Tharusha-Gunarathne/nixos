{self, ...}: {
  flake.nixosModules.development = {
    pkgs,
    config,
    ...
  }: {
    imports = [
      self.nixosModules.gns3
      # Disabled for now while cross-OS sync is stabilized (kept in dev/claudeSync/).
      # self.nixosModules.claudeSync
      self.nixosModules.python
      self.nixosModules.vscode
      self.nixosModules.direnv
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
      javaPackages.compiler.temurin-bin.jdk-25
    ];

    home-manager.users.${config.myConfig.primaryUser} = {pkgs, ...}: {
      home.packages = with pkgs; [
        # Language runtimes / package managers
        uv
        nodejs
        bun
        devenv
        octaveFull
        go
        rustup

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

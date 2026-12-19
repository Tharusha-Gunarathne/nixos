{...}: {
  flake.nixosModules.python = {
    config,
    lib,
    pkgs,
    ...
  }: let
    basePython = pkgs.python313.withPackages (ps:
      with ps; [
        pip
        jupyterlab
        sympy
      ]);
    nixLdPath = lib.makeLibraryPath config.programs.nix-ld.libraries;

    # Wrap Nix-built Python entrypoints with nix-ld libraries so dlopened
    # manylinux wheels work without polluting global LD_LIBRARY_PATH.
    pythonEnv = pkgs.symlinkJoin {
      name = "python313-wrapped-env";
      paths = [basePython];
      nativeBuildInputs = [pkgs.makeWrapper];
      postBuild = ''
        for bin in python python3 python3.13 pip pip3 jupyter jupyter-lab; do
          if [ -e "$out/bin/$bin" ]; then
            wrapProgram "$out/bin/$bin" --prefix LD_LIBRARY_PATH : "${nixLdPath}"
          fi
        done
      '';
    };
  in {
    myConfig.pythonPackage = pythonEnv;

    home-manager.users.${config.myConfig.primaryUser} = {...}: {
      home.packages = [pythonEnv];

      # Always use uv's standalone dynamically-linked Python builds so .venv
      # interpreters automatically pick up programs.nix-ld across Fish, VS Code,
      # and PyCharm without LD_LIBRARY_PATH wrappers.
      xdg.configFile."uv/uv.toml".text = ''
        python-preference = "only-managed"
        python-downloads = "automatic"
      '';
    };
  };
}

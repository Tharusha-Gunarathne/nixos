{...}: {
  flake.nixosModules.python = {
    config,
    lib,
    pkgs,
    ...
  }: let
    basePython = pkgs.python314.withPackages (ps:
      with ps; [
        pip
        jupyterlab
        sympy
      ]);
    nixLdPath = lib.makeLibraryPath config.programs.nix-ld.libraries;

    # Wrap Nix-built Python entrypoints with nix-ld libraries so dlopened
    # manylinux wheels (e.g. onnxruntime) work without global LD_LIBRARY_PATH.
    pythonEnv = pkgs.symlinkJoin {
      name = "python314-wrapped-env";
      paths = [basePython];
      nativeBuildInputs = [pkgs.makeWrapper];
      postBuild = ''
        for bin in python python3 python3.14 pip pip3 jupyter jupyter-lab; do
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
    };
  };
}

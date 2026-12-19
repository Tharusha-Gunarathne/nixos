{...}: {
  flake.nixosModules.overlays = {...}: {
    nixpkgs.overlays = [
      # nixpkgs workaround: wheel METADATA lags the derivation's declared version.
      (final: prev: {
        pythonPackagesExtensions =
          prev.pythonPackagesExtensions
          ++ [
            (pyfinal: pyprev: {
              textstat = pyprev.textstat.overridePythonAttrs (_: {
                version = "0.7.13";
              });
            })
          ];
      })
    ];
  };
}

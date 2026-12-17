{inputs, ...}: {
  flake.nixosModules.overlays = {...}: {
    nixpkgs.overlays = [
      # packages.nix: nixpkgs bug workaround, wheel METADATA lags the
      # derivation's declared version
      (final: prev: {
        pythonPackagesExtensions =
          prev.pythonPackagesExtensions
          ++ [
            (pyfinal: pyprev: {
              textstat = pyprev.textstat.overridePythonAttrs (old: {
                version = "0.7.13";
              });
            })
          ];
      })

      # kdeconnect-portal-fix: RemoteDesktop portal backend for niri/umbriel
      (final: prev: {
        kdeconnect-portal-fix = final.callPackage
          ../software/kdeconnect/kdeconnect-portal-fix/_package.nix
          {
            src = final.fetchFromGitHub {
              inherit (inputs.sources.sourcePins.kdeconnectPortalFix) owner repo rev hash;
            };
          };
      })
    ];
  };
}
{inputs, ...}: {
  flake.nixosModules.lotion = {
    config,
    pkgs,
    ...
  }: let
    username = config.myConfig.primaryUser;
    lotionAsset = inputs.sources.releaseAssets.lotion;

    lotion = pkgs.stdenv.mkDerivation {
      pname = "lotion";
      version = lotionAsset.version;

      src = pkgs.fetchurl {
        inherit (lotionAsset) url sha256;
      };

      nativeBuildInputs = with pkgs; [
        dpkg
        autoPatchelfHook
        makeWrapper
      ];

      buildInputs = with pkgs; [
        stdenv.cc.cc.lib
        alsa-lib
        libdrm
        mesa
        nss
        nspr
        atk
        cups
        expat
        libxkbcommon
        gtk3
        pango
        cairo
        glib
        dbus
        libx11
        libxcomposite
        libxdamage
        libxext
        libxfixes
        libxrandr
        libxcb
      ];

      unpackPhase = ''
        dpkg-deb --fsys-tarfile $src | tar x --no-same-permissions --no-same-owner
      '';

      installPhase = ''
        mkdir -p $out/lib $out/bin $out/share/applications $out/share/pixmaps

        cp -r usr/lib/lotion $out/lib/lotion
        cp usr/share/applications/lotion.desktop $out/share/applications/lotion.desktop
        cp usr/share/pixmaps/lotion.png $out/share/pixmaps/lotion.png

        substituteInPlace $out/share/applications/lotion.desktop \
          --replace-fail "Icon=lotion" "Icon=$out/share/pixmaps/lotion.png"
        sed -i "s|^Exec=.*|Exec=$out/bin/lotion %U|" \
          $out/share/applications/lotion.desktop

        makeWrapper $out/lib/lotion/lotion $out/bin/lotion \
          --add-flags "--no-sandbox" \
          --add-flags "--ozone-platform-hint=auto" \
          --add-flags "--enable-wayland-ime" \
          --add-flags "--enable-features=WaylandWindowDecorations"
      '';
    };
  in {
    home-manager.users.${username} = {...}: {
      home.packages = [lotion];
    };
  };
}

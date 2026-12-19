{inputs, ...}: {
  flake.nixosModules.xdm = {
    pkgs,
    config,
    lib,
    ...
  }: let
    username = config.myConfig.primaryUser;
    xdmAsset = inputs.sources.releaseAssets.xdm;

    runtimeLibs = with pkgs; [
      gtk3
      glib
      gdk-pixbuf
      librsvg
      pango
      cairo
      atk
      libGL
      openssl
      zlib
      icu
    ];

    xdmanScript = pkgs.writeShellScript "xdman" ''
      ${pkgs.procps}/bin/pkill -x xdm-app 2>/dev/null || true
      sleep 0.5
      cd @out@/opt/xdman
      exec @out@/opt/xdman/xdm-app "$@"
    '';

    xdm = pkgs.stdenv.mkDerivation {
      pname = "xdm";
      version = xdmAsset.version;

      src = pkgs.fetchurl {
        inherit (xdmAsset) url sha256;
      };

      nativeBuildInputs = with pkgs; [
        autoPatchelfHook
        wrapGAppsHook3
      ];

      buildInputs = runtimeLibs;

      unpackPhase = ''
        ar x $src
        tar xf data.tar.xz
      '';

      dontConfigure = true;
      dontBuild = true;
      autoPatchelfIgnoreMissingDeps = ["liblttng-ust.so.0"];

      installPhase = ''
        runHook preInstall

        mkdir -p $out/opt/xdman $out/bin $out/share/applications $out/share/pixmaps \
          $out/share/icons/hicolor/scalable/apps

        cp -r opt/xdman/. $out/opt/xdman/
        cp opt/xdman/xdm-logo.svg $out/share/icons/hicolor/scalable/apps/xdm-app.svg
        cp opt/xdman/xdm-logo-512.png $out/share/pixmaps/xdm.png
        cp opt/xdman/xdm-app.desktop $out/share/applications/xdm-app.desktop

        sed -i \
          -e "s|^Exec=.*|Exec=$out/bin/xdman %U|" \
          -e "s|^Icon=.*|Icon=$out/share/icons/hicolor/scalable/apps/xdm-app.svg|" \
          -e "s|^MimeType=.*|MimeType=application/xdm-app;x-scheme-handler/xdm-app;x-scheme-handler/xdm+app;|" \
          $out/share/applications/xdm-app.desktop

        sed "s|@out@|$out|g" ${xdmanScript} > $out/bin/xdman
        chmod +x $out/bin/xdman

        runHook postInstall
      '';

      preFixup = ''
        gappsWrapperArgs+=(
          --chdir "$out/opt/xdman"
          --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath runtimeLibs}
        )
      '';

      meta = with lib; {
        description = "Xtreme Download Manager";
        homepage = "https://xtremedownloadmanager.com";
        license = licenses.lgpl21Only;
        platforms = ["x86_64-linux"];
        mainProgram = "xdman";
      };
    };
  in {
    home-manager.users.${username} = {
      config,
      lib,
      ...
    }: let
      chromiumExtensionPath = "${config.home.homeDirectory}/.local/share/xdm";
    in {
      home.packages = [xdm];

      # Remove XDM autostart entries so it never starts without a Wayland session.
      home.activation.removeXdmAutostart = lib.hm.dag.entryAfter ["writeBoundary"] ''
        rm -f "${config.home.homeDirectory}/.config/autostart/xdm-app.desktop"
        rm -f "${config.home.homeDirectory}/.config/autostart/xdman.desktop"
      '';

      # Stable symlink for Chromium browser extension across rebuilds.
      home.activation.xdmExtensionLink = lib.hm.dag.entryAfter ["writeBoundary"] ''
        mkdir -p "${chromiumExtensionPath}"
        ln -sfn "${xdm}/opt/xdman/chrome-extension" \
          "${chromiumExtensionPath}/chrome-extension"
      '';

      xdg.mimeApps.defaultApplications = {
        "x-scheme-handler/xdm+app" = ["xdm-app.desktop"];
        "x-scheme-handler/xdm-app" = ["xdm-app.desktop"];
        "application/xdm-app" = ["xdm-app.desktop"];
      };
    };
  };
}

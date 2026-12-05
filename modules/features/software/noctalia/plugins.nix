{inputs, ...}: {
  flake.nixosModules.noctaliaPlugins = {
    config,
    lib,
    pkgs,
    ...
  }: let
    pluginsToEnable = [
      "noctalia/notes"
      "noctalia/timer"
      "noctalia/wallpaper_depth"
      "noctalia/bitwarden"
      "alexander/screen-toolkit"
      "icefish/phone-operate"
      "kenn/keybind-cheatsheet"
      "nirusaki/clearclock"
      # "cleboost/hotspot"
    ];

    # Locally authored plugins, installed by placing files rather than by
    # `noctalia msg plugins enable` -- that IPC only knows about the official
    # and community registries below, not a plugin that lives in its own repo.
    #
    # Each value must resolve to the directory that directly contains
    # plugin.toml. noctalia-hotspot's repo nests the plugin under hotspot/,
    # hence the appended path; a future plugin repo laid out flat wouldn't
    # need one.
    #
    # To add another: give it its own `flake = false` input inside
    # plugins/noctalia/flake.nix, then add one line here. Nothing in
    # configuration.nix ever needs to change for this.
    # phone-operate shows "No devices" in the bar when nothing is paired;
    # hide the widget instead until a phone is connected.
    communityPlugins = pkgs.runCommand "noctalia-community-plugins-patched" {} ''
      cp -r --no-preserve=mode ${inputs.noctalia.inputs.noctalia-community-plugins} $out
      substituteInPlace $out/phone-operate/widget.luau \
        --replace-fail '	barWidget.render(container(' '	barWidget.setVisible(d ~= nil)
      	barWidget.render(container('

      # ClearClock's frosted-glass font is drawn by render.py, which needs
      # Pillow. Point it at a pinned Python that has it instead of whatever
      # bare `python3` is on PATH (the system one has no Pillow).
      substituteInPlace $out/clearclock/wallpaper.luau \
        --replace-fail '{"python3", ' '{"${pkgs.python3.withPackages (ps: [ps.pillow])}/bin/python3", '
    '';

    # Nothing-style desktop widgets, authored in this repo. Fonts come from the
    # upstream Nothing KDE theme (SIL OFL); render.py/devices.py run under a
    # pinned Pillow Python. @envfile@ is only a path: the GitHub token is read
    # from it at runtime, so it never enters the store.
    nothingKdeTheme = pkgs.fetchFromGitHub {
      owner = "Contraill";
      repo = "Nothing-Kde-Theme";
      rev = "156f19ab9f4e499d341475bbf891985e0d5d865a";
      hash = "sha256-6fSKOXwqPY6RD6helHJ1NlmYlOKFMTXHLsmOAWz6h7E=";
    };
    nothingPython = pkgs.python3.withPackages (ps: [ps.pillow]);
    nothingWidgets = pkgs.runCommand "noctalia-nothing-widgets" {} ''
      cp -r --no-preserve=mode ${./local-plugins/_nothing-widgets} $out
      ${nothingPython}/bin/python3 -I ${./local-plugins/_nothing-widgets/tools/split_sheets.py} \
        ${nothingKdeTheme}/widgets/packages/pet/contents/sprites $out/pets
      rm -rf $out/tests $out/tools
      mkdir -p $out/fonts
      cp ${nothingKdeTheme}/widgets/shared/fonts/* $out/fonts/
      find $out -name '*.luau' -exec sed -i \
        -e 's|@python@|${nothingPython}/bin/python3|g' \
        -e 's|@envfile@|${config.myConfig.repoRoot}/.env.local|g' {} +
    '';

    localPlugins = {
      nothing-widgets = "${nothingWidgets}";
      hotspot = "${inputs.noctalia.inputs.noctalia-hotspot-plugin}/hotspot";
    };
  in {
    config = lib.mkIf config.myConfig.shell.noctalia {
      home-manager.users.${config.myConfig.primaryUser} = {
        config,
        lib,
        ...
      }: {
        xdg.configFile."noctalia/config.toml".text = ''
          [[plugins.source]]
          name = "official"
          kind = "path"
          location = "${inputs.noctalia.inputs.noctalia-official-plugins}"

          [[plugins.source]]
          name = "community"
          kind = "path"
          location = "${communityPlugins}"
        '';

        home.file =
          lib.mapAttrs' (name: source: {
            name = ".local/share/noctalia/plugins/${name}";
            value = {
              inherit source;
              recursive = true;
            };
          })
          localPlugins;

        home.activation.noctaliaPluginsEnable = lib.hm.dag.entryAfter ["writeBoundary" "reloadSystemd"] ''
          export PATH="${config.home.profileDirectory}/bin:$PATH"

          if ! command -v noctalia >/dev/null 2>&1; then
            echo "[noctalia-plugins] noctalia binary not found on PATH, skipping"
          else
            PLUGINS_WANTED="${lib.concatStringsSep " " pluginsToEnable}"
            # A newly restarted shell may not have its IPC socket/catalog ready.
            CATALOG_READY=0
            for i in $(seq 1 30); do
              CURRENT=$(noctalia msg plugins list 2>/dev/null || true)
              MISSING=0
              for p in $PLUGINS_WANTED; do
                echo "$CURRENT" | grep -qE "^$p " || MISSING=1
              done
              if [ "$MISSING" -eq 0 ]; then
                CATALOG_READY=1
                break
              fi
              sleep 1
            done

            if [ "$CATALOG_READY" -eq 1 ]; then
            for p in $PLUGINS_WANTED; do
              if echo "$CURRENT" | grep -qE "^$p .*enabled\$"; then
                echo "[noctalia-plugins] $p already enabled, skipping"
              else
                ENABLE_OUT=$(noctalia msg plugins enable "$p" 2>&1) || true
                echo "[noctalia-plugins] enabling $p: $ENABLE_OUT"
              fi
            done

            for i in $(seq 1 60); do
              CURRENT=$(noctalia msg plugins list 2>/dev/null || true)
              MISSING=0
              for p in $PLUGINS_WANTED; do
                echo "$CURRENT" | grep -qE "^$p .*enabled\$" || MISSING=1
              done
              if [ "$MISSING" -eq 0 ]; then
                echo "[noctalia-plugins] all enabled after ''${i}s"
                break
              fi
              [ "$i" -eq 60 ] && echo "[noctalia-plugins] timed out after 60s, some plugins may still be exporting"
              sleep 1
            done
            else
              echo "[noctalia-plugins] catalog not ready after 30s; enable deferred"
            fi
          fi
        '';
      };
    };
  };
}

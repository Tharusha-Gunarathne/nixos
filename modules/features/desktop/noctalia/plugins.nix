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
      "noctalia/bitwarden"
      "alexander/screen-toolkit"
      "icefish/phone-operate"
      "kenn/keybind-cheatsheet"
      "nirusaki/clearclock"
    ];

    pillowPython = pkgs.python3.withPackages (ps: [ps.pillow]);

    # phone-operate:
    # - Hide the bar widget until a phone is connected ("No devices" otherwise).
    # - Cache pc.trTable in lib/common.luau instead of copying the 175-key
    #   table across FFI on every tr() call (~45x per panel render).
    # - Skip panel.luau background renders while the panel is closed; without
    #   both fixes, KDE Connect / ADB state bursts exceed Noctalia's Luau CPU
    #   budget and Noctalia disables icefish/phone-operate:main.
    # ClearClock's frosted-glass font uses render.py, which needs Pillow.
    communityPlugins = pkgs.runCommand "noctalia-community-plugins-patched" {} ''
      cp -r --no-preserve=mode ${inputs.noctalia.inputs.noctalia-community-plugins} $out
      substituteInPlace $out/phone-operate/widget.luau \
        --replace-fail '	barWidget.render(container(' '	barWidget.setVisible(d ~= nil)
      	barWidget.render(container('

      substituteInPlace $out/phone-operate/lib/common.luau \
        --replace-fail $'function M.t(key)\n\tlocal table = noctalia.state.get("pc.trTable") or {}\n\treturn table[key] or key\nend' \
        $'local cachedTrLang, cachedTrTable = nil, nil\nfunction M.t(key)\n\tlocal lang = noctalia.state.get("pc.lang")\n\tif not cachedTrTable or lang ~= cachedTrLang then\n\t\tlocal tbl = noctalia.state.get("pc.trTable")\n\t\tif tbl then\n\t\t\tcachedTrLang = lang\n\t\t\tcachedTrTable = tbl\n\t\telse\n\t\t\treturn key\n\t\tend\n\tend\n\treturn cachedTrTable[key] or key\nend'

      substituteInPlace $out/phone-operate/panel.luau \
        --replace-fail $'local lastMediaSync = 0\nfunction update()\n' \
        $'local lastMediaSync = 0\nlocal panelOpen = false\nfunction update()\n\tif not panelOpen then noctalia.setUpdateInterval(3000); return end\n' \
        --replace-fail $'function onOpen()\n' \
        $'function onOpen()\n\tpanelOpen = true\n' \
        --replace-fail 'function onClose() noctalia.setUpdateInterval(3000) end' \
        'function onClose() panelOpen = false; noctalia.setUpdateInterval(3000) end' \
        --replace-fail $'noctalia.state.watch("pc.devices", render)\nnoctalia.state.watch("pc.order", render)\nnoctalia.state.watch("pc.selected", render)\nnoctalia.state.watch("pc.backend", render)\nnoctalia.state.watch("pc.imageMap", render)\nnoctalia.state.watch("pc.trTable", render)\nnoctalia.state.watch("pc.aliasMap", render)\nnoctalia.state.watch("pc.running", render)' \
        $'local function renderIfOpen() if panelOpen then render() end end\nnoctalia.state.watch("pc.devices", renderIfOpen)\nnoctalia.state.watch("pc.order", renderIfOpen)\nnoctalia.state.watch("pc.selected", renderIfOpen)\nnoctalia.state.watch("pc.backend", renderIfOpen)\nnoctalia.state.watch("pc.imageMap", renderIfOpen)\nnoctalia.state.watch("pc.trTable", renderIfOpen)\nnoctalia.state.watch("pc.aliasMap", renderIfOpen)\nnoctalia.state.watch("pc.running", renderIfOpen)'

      substituteInPlace $out/clearclock/wallpaper.luau \
        --replace-fail '{"python3", ' '{"${pillowPython}/bin/python3", '
    '';

    # Nothing-style desktop widgets, authored in this repo. Fonts come from the
    # upstream Nothing KDE theme (pinned in plugins/sources/flake.nix).
    nothingKdeTheme = pkgs.fetchFromGitHub inputs.sources.sourcePins.nothingKdeTheme;
    nothingSpec = builtins.fromJSON (builtins.readFile ./local-plugins/_nothing-widgets/widgets.json);
    nothingWidgets = pkgs.runCommand "noctalia-nothing-widgets" {} ''
      src=$TMPDIR/src
      cp -r --no-preserve=mode ${./local-plugins/_nothing-widgets} $src
      ${pillowPython}/bin/python3 -I ${./local-plugins/_nothing-widgets/tools/split_sheets.py} \
        ${nothingKdeTheme}/widgets/packages/pet/contents/sprites $src/pets
      mkdir -p $src/fonts
      cp ${nothingKdeTheme}/widgets/shared/fonts/* $src/fonts/
      find $src -name '*.luau' -exec sed -i \
        -e 's|@python@|${pillowPython}/bin/python3|g' \
        -e 's|@envfile@|${config.myConfig.repoRoot}/.env.local|g' {} +
      ${pillowPython}/bin/python3 -I $src/tools/split_plugins.py $src $src/widgets.json $out
    '';

    localPlugins =
      {
        hotspot = "${inputs.noctalia.inputs.noctalia-hotspot-plugin}/hotspot";
      }
      // lib.mapAttrs' (id: _: {
        name = "nothing-${id}";
        value = "${nothingWidgets}/nothing-${id}";
      })
      nothingSpec.widgets;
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
          elif ! ${pkgs.systemd}/bin/systemctl --user is-active --quiet noctalia.service 2>/dev/null; then
            echo "[noctalia-plugins] noctalia.service is not active, skipping"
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

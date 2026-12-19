{
  inputs,
  localConfig,
  ...
}: {
  flake.nixosModules.vicinae = {
    config,
    lib,
    pkgs,
    ...
  }: let
    username = config.myConfig.primaryUser;
    shell = config.myConfig.shell;
    vicinaePackage = inputs.vicinae.vicinae-main.packages.${pkgs.stdenv.hostPlatform.system}.default;

    # Hidden apps: removed from every Vicinae search, reachable only through
    # the reveal command plus a secret phrase. Kept in the gitignored
    # .env.local so the public repo does not list them.
    #   [vicinae]
    #   hidden_apps = ["steam"]            # desktop IDs without ".desktop"
    #   reveal_title = "Unlock"            # innocuous name of the command
    #   reveal_phrase_sha256 = "<hash>"    # printf %s 'phrase' | sha256sum
    vicinaeLocal = localConfig.vicinae or {};
    hiddenApps = vicinaeLocal.hidden_apps or [];
    revealHash = vicinaeLocal.reveal_phrase_sha256 or "";
    revealTitle = vicinaeLocal.reveal_title or "Unlock";
    revealEnabled = hiddenApps != [] && revealHash != "";

    revealScript = pkgs.writeShellScript "vicinae-reveal" ''
      # @vicinae.schemaVersion 1
      # @vicinae.title ${revealTitle}
      # @vicinae.mode silent
      # @vicinae.icon 🔒
      # @vicinae.argument1 { "type": "password", "placeholder": "phrase" }
      set -eu
      PATH=${lib.makeBinPath [pkgs.coreutils vicinaePackage]}:$PATH
      hash=$(printf %s "$1" | sha256sum | cut -d" " -f1)
      [ "$hash" = "${revealHash}" ] || exit 0
      app=$(printf '%s\n' ${lib.escapeShellArgs hiddenApps} \
        | vicinae dmenu -n "${revealTitle}" -p "Hidden apps" --no-quick-look) || exit 0
      [ -n "$app" ] && exec vicinae app launch "$app.desktop"
    '';
  in {
    environment.systemPackages = with pkgs; [
      cliphist  # clipboard history backend used by Noctalia and Vicinae
    ];

    # Vicinae v0.20.3+ uses uinput for paste support instead of wtype.
    # It hardcodes /run/wrappers/bin/vicinae-input-server as the binary path,
    # so a setuid wrapper must be created at exactly that location.
    security.wrappers.vicinae-input-server = {
      source = "${vicinaePackage}/libexec/vicinae/vicinae-input-server";
      owner = "root";
      group = "root";
      permissions = "a+rx";
      setuid = false;
      setgid = false;
    };

    home-manager.users.${username} = {pkgs, ...}: {
      imports = [inputs.vicinae.vicinae-main.homeManagerModules.default];

      # Vicinae scans $XDG_DATA_HOME/vicinae/scripts for script commands.
      xdg.dataFile."vicinae/scripts/reveal.sh" = lib.mkIf revealEnabled {
        source = revealScript;
      };
      programs.vicinae = {
        enable = true;
        package = vicinaePackage;
        systemd = {
          enable = true;
          autoStart = true;
          environment = {
            USE_LAYER_SHELL = 1;
          };
        };
        settings = {
          close_on_focus_loss = true;
          activate_on_single_click = true;
          launcher_window = {
            opacity = 1.0;
            material = "none";
            layer_shell = {
              keyboard_interactivity = "on_demand";
            };
          };
          providers = {
            # Keep background file indexing enabled, but scope it to user
            # content directories instead of all of $HOME (avoids indexing
            # .cache/.local/.arduino15/Steam/npm into a multi-GiB DB).
            files = {
              enabled = true;
              preferences = {
                autoIndexing = true;
                indexingPaths = [
                  "/home/${username}/Desktop"
                  "/home/${username}/Documents"
                  "/home/${username}/Downloads"
                  "/home/${username}/Music"
                  "/home/${username}/Pictures"
                  "/home/${username}/Videos"
                  "/home/${username}/dev"
                  config.myConfig.repoRoot
                ];
                excludedIndexingPaths = [
                  "/home/${username}/.cache"
                  "/home/${username}/.local"
                  "/home/${username}/.config"
                  "/home/${username}/.arduino15"
                  "/home/${username}/.npm"
                  "/home/${username}/.bun"
                ];
              };
            };
            applications = {
              preferences = {
                defaultAction = "launch";
              };
              entrypoints = lib.genAttrs hiddenApps (_: {enabled = false;});
            };
            clipboard = {
              entrypoints = {
                history = {
                  preferences = {
                    defaultAction = "paste";
                  };
                };
              };
            };
          };
          theme = {
            dark = {
              name =
                if shell.noctalia
                then "noctalia"
                else "dark";
              icon_theme = "Papirus-Dark";
            };
            light = {
              name =
                if shell.noctalia
                then "noctalia"
                else "light";
              icon_theme = "Papirus-Light";
            };
          };
          font = {
            normal = {
              family = "Ubuntu Sans";
              size = 10.5;
            };
          };
          extensions = let
            exts = inputs.vicinae.vicinae-extensions.packages.${pkgs.stdenv.hostPlatform.system};
          in [
            exts.nix
            exts.power-profile
            exts.process-manager
            exts.noctalia-shell-wallpaper-selector
            exts.fuzzy-files
            exts.it-tools
            exts.port-killer
            exts.brotab
            exts.vscode-recents
            exts.chromium-bookmarks
          ];
        };
      };
    };
  };
}

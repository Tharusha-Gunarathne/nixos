{localConfig, ...}: {
  flake.nixosModules.boot = {
    lib,
    pkgs,
    ...
  }: let
    # Windows lives on its own ESP on the other NVMe drive. Limine cannot
    # auto-detect it, so chainload bootmgfw.efi by that partition's GPT
    # PARTUUID (find it with: lsblk -o NAME,PARTTYPENAME,PARTUUID).
    windowsEsp = (localConfig.storage or {}).windows_esp_partuuid or "";

    # Catppuccin Frappé (pink accent), from github.com/catppuccin/limine.
    frappe = {
      base = "303446";
      surface2 = "626880";
      text = "c6d0f5";
      pink = "f4b8e4";
      red = "e78284";
      green = "a6d189";
      yellow = "e5c890";
      blue = "8caaee";
      teal = "81c8be";
    };

    # Recreates catppuccin/limine's preview art: four parallel diagonal
    # bands in the Latte, Frappé, Macchiato and Mocha base colours. Rendered
    # at the panel's native 2560x1600 so it is never scaled.
    width = 2560;
    height = 1600;
    band = i: let
      top = width * i / 4 + width / 8;
      bottom = width * i / 4 - width / 8;
    in "polygon ${toString top},0 ${toString width},0 ${toString width},${toString height} ${toString bottom},${toString height}";
    wallpaper =
      pkgs.runCommand "catppuccin-limine-stripes.png" {
        nativeBuildInputs = [pkgs.imagemagick];
      } ''
        magick -size ${toString width}x${toString height} xc:'#eff1f5' \
          -fill '#303446' -draw '${band 1}' \
          -fill '#24273a' -draw '${band 2}' \
          -fill '#1e1e2e' -draw '${band 3}' \
          -strip PNG24:$out
      '';
  in {
    # The installer writes the generations group as "/+NixOS generations",
    # which Limine shows expanded, so every generation clutters the menu.
    # Write "/" instead: the group starts collapsed and opens on Enter.
    nixpkgs.overlays = [
      (_: prev: {
        limine-install-ng = prev.limine-install-ng.overrideAttrs (old: {
          postPatch =
            (old.postPatch or "")
            + ''
              substituteInPlace src/install/conf.rs \
                --replace-fail '"/+{distro} generations"' '"/{distro} generations"' \
                --replace-fail "\"/+{distro} profile '{name}'\"" "\"/{distro} profile '{name}'\""
              # Keep the upstream expected-output test in step.
              sed -i 's|^/+NixOS |/NixOS |' src/tests.rs
            '';
        });
      })
    ];

    hardware.uinput.enable = true;
    boot.kernelModules = ["uinput"];

    boot.loader = {
      timeout = 5;

      efi = {
        canTouchEfiVariables = true;
        efiSysMountPoint = "/boot";
      };

      grub.enable = false;
      systemd-boot.enable = false;

      limine = {
        enable = true;
        enableNg = true;
        efiSupport = true;
        maxGenerations = 10;
        # Kernel cmdline editing allows init=/bin/sh root access.
        enableEditor = false;

        style = {
          wallpapers = [wallpaper];
          wallpaperStyle = "stretched";

          interface = {
            resolution = "${toString width}x${toString height}";
            branding = "";
            brandingColor = frappe.pink;
            helpColor = frappe.pink;
            helpColorBright = frappe.pink;
          };

          graphicalTerminal = with frappe; {
            # 8x16 font doubled, so the menu matches the 1280x800 preview.
            font.scale = "2x2";
            palette = "${base};${red};${green};${yellow};${blue};${pink};${teal};${text}";
            brightPalette = "${surface2};${red};${green};${yellow};${blue};${pink};${teal};${text}";
            foreground = text;
            brightForeground = text;
            # Fully transparent text cells: draw straight onto the stripes
            # instead of Limine's default dimmed box.
            background = "ff${base}";
            brightBackground = surface2;
            margin = 0;
            marginGradient = 0;
          };
        };

        extraEntries = lib.optionalString (windowsEsp != "") ''
          /Windows
              protocol: efi
              path: guid(${windowsEsp}):/EFI/Microsoft/Boot/bootmgfw.efi
        '';
      };
    };
  };
}

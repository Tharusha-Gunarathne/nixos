<div align="center">

# NixOS · Niri · Noctalia

A personal NixOS desktop, configured with flakes and Home Manager.

A scrolling Wayland desktop, a coordinated shell, and modular system configuration in one repository.

[Desktop](#desktop) · [Setup](#setup) · [Daily use](#daily-use) · [Customization](#customization) · [Troubleshooting](#troubleshooting)

![Desktop with Noctalia’s top bar, desktop clock, and dock over a forest wallpaper](assets/desktop.png)

</div>

## Desktop

### A coordinated workspace

[Niri](https://github.com/YaLTeR/niri) provides the scrollable tiling Wayland compositor and [Luciole](https://docs.noctalia.dev/luciole/) the file manager. [Noctalia](https://github.com/noctalia-dev/noctalia-shell) supplies the bar, dock, desktop widgets, greeter, and shell integrations. Vicinae provides an application launcher, with Kitty and Fish for terminal work.

### Applications and development tools

The configuration includes Microsoft Edge, Spotify with Spicetify, MPV, Luciole, OBS, Ferdium, Lotion, and other desktop applications. Development, gaming, virtualization, Tailscale, Wi-Fi hotspot sharing, and KDE Connect are configured through separate modules. The enabled modules are listed in [the host configuration](modules/hosts/nixos/configuration.nix).

### One configuration, separate responsibilities

NixOS manages the system; Home Manager manages user applications and settings. `flake-parts` and `import-tree` organize the modules. Local subflakes pin Noctalia, Vicinae, and additional upstream sources. Machine values live in an ignored TOML file.

## Setup

This is a personal configuration for an **x86_64 Linux laptop with Intel/NVIDIA hybrid graphics**, UEFI boot, an ext4 root filesystem, and a FAT32 EFI partition mounted at `/boot`. It is intended to be adapted to an existing NixOS installation; it does not partition disks or install NixOS for you.

### 1. Prepare your NixOS installation

You need an existing user with `sudo` access, internet access, Git, and Nix with `nix-command` and `flakes` enabled. If needed, add this to your existing NixOS configuration and rebuild it before continuing:

```nix
nix.settings.experimental-features = [ "nix-command" "flakes" ];
```

Back up your current configuration and keep a working boot generation available.

### 2. Clone into your home directory

```bash
cd "$HOME"
git clone https://github.com/Tharusha-Gunarathne/nixos.git nixos
cd nixos
cp .env.local.example .env.local
chmod 600 .env.local
git config core.hooksPath .githooks
git config filter.noctalia-settings.required true
```

### 3. Fill in your local configuration

Edit `.env.local` as **TOML**, not as a shell script. Do not `source` it. Keep the template’s sections and keys, and replace the machine values.

| Section | What to configure |
| --- | --- |
| `[user]` | Existing login name, UID, Git identity, and repository directory name (`repo_dir = "nixos"`). |
| `[storage]` | Real root, EFI, and optional Windows ESP partition UUIDs (`lsblk -f`). |
| `[[storage.data_drives]]` | Actual NTFS data partitions and mount names (or `data_drives = []`). |
| `[hardware]` | Intel/NVIDIA PCI bus IDs (`PCI:0:2:0`, `PCI:1:0:0`) and display resolution. |
| `[network]`, `[hotspot]` | Optional static IP, private TCP ports, Wi-Fi interface, and hotspot settings. |
| `[paths]` | Optional avatar image path (defaults to `/home/<username>/avatar.png`). |
| `[locale]` | Your time zone, such as `Asia/Colombo`. |
| Credential sections | Supply credentials only for services you intend to use (`[github]`, `[tailscale]`, `[vicinae]`). |

Export the local file path in **each terminal used for manual Nix commands**:

```bash
export NIXOS_LOCAL_CONFIG="$PWD/.env.local"
```

### 4. Adapt the host before building

Review these files against your hardware and existing NixOS configuration:

- [Host hardware](modules/hosts/nixos/hardware.nix): filesystem types, mounts, initrd modules, Intel microcode, and virtualization support.
- [Graphics](modules/features/hardware/graphics.nix): NVIDIA driver and PRIME offload.
- [Boot](modules/features/hardware/boot.nix): Limine boot menu with NixOS generations and an optional Windows chainload entry.
- [Power](modules/features/hardware/power.nix): machine-specific undervolting and PL1/PL2 power limits. For another machine, set `myConfig.isUnderVoltEnabled = false;` before applying.
- [Swap](modules/features/hardware/swap.nix): `zramSwap` (50% RAM) backed by a 16 GiB swapfile at `/var/lib/swapfile`.
- [Enabled features](modules/hosts/nixos/configuration.nix): remove imports for applications or services you do not want.

New source files must be added with `git add <file>` before a Git flake can see them. **Do not add `.env.local`.**

### 5. Check, build, and activate

Run from the repository root:

```bash
# Inspect the build/download plan without building.
nix build '.#nixosConfigurations.nixos.config.system.build.toplevel' \
  --impure --dry-run --no-link

# Build the system without activating it.
nix build '.#nixosConfigurations.nixos.config.system.build.toplevel' \
  --impure --no-link

# Activate the configuration and add its boot generation.
sudo --preserve-env=NIXOS_LOCAL_CONFIG nixos-rebuild switch \
  --flake '.#nixos' --impure
```

After a successful first activation, reboot to load the configured kernel and graphics driver, then log into the Niri session. Home Manager is integrated into the system rebuild; no separate `home-manager switch` is needed.

## Daily use

After the first activation, these installed helpers operate from the configured repository path:

```bash
nix-switch --plan          # Preview builds and downloads
nix-switch --show-trace    # Start a rebuild in a detached systemd service
nix-switch --logs          # Follow the rebuild; Ctrl-C stops the log viewer
nix-switch --status        # Inspect progress or the recent result
nix-update                 # Update flake inputs (exports NIXOS_LOCAL_CONFIG automatically)
nix-clean                  # Collect unused store paths, retaining generations
lamp-start / lamp-stop     # Start/stop on-demand Apache + MariaDB
undervolt-status           # Inspect live MSR undervolt and RAPL power limits
```

`nix-switch` checks desktop binary-cache availability first. On a cache miss, retry later or explicitly allow local compilation with `nix-switch --allow-source-builds`. It temporarily disconnects an active Tailscale connection during rebuilding and attempts to restore it afterward. Successful switches schedule background garbage collection while retaining rollback generations. Separate weekly garbage collection removes generations older than **7 days**.

### Keyboard shortcuts

On this desktop, `Mod` is the Super/Windows key. See [the Niri configuration](modules/features/desktop/niri/config.kdl) for the full bindings.

| Shortcut | Action |
| --- | --- |
| `Mod + Return` / `Mod + T` | Open Kitty |
| `Mod + Space` | Toggle Vicinae launcher |
| `Mod + B` | Noctalia launcher |
| `Mod + D` | App launcher menu (`wk-apps`) |
| `Print` / `Mod + Print` / `Alt + Print` | Screenshot region / screen / window |
| `Mod + Shift + /` | Keybind overlay |
| `Mod + O` | Toggle overview |
| `Mod + Q` | Close the focused window |
| `Mod + H / J / K / L` | Focus left / down / up / right |

## Customization

```text
.
├── flake.nix                    # Inputs and local TOML loading
├── flake.lock                   # Pinned input revisions
├── .env.local.example           # Machine configuration template
├── modules/
│   ├── systems.nix              # Supported build system
│   ├── hosts/nixos/             # Host wiring and hardware
│   └── features/
│       ├── core/                # Options, Nix, system, rebuild, packages, performance, Home Manager
│       ├── hardware/            # Audio, boot, graphics, networking, power, storage, swap
│       ├── desktop/             # Niri, Noctalia (+ integrations), Luciole, Vicinae, portals
│       ├── dev/                 # Dev toolchain, Git, Fish, Kitty, Neovim, VS Code, Python, GNS3
│       ├── apps/                # Edge, Ferdium, Flatpak, KDE Connect, Lotion, Loupe, OBS, XDM
│       ├── media/               # MPV, Spotify
│       ├── networking/          # Tailscale, Throne
│       ├── services/            # Cockpit, Hotspot, on-demand LAMP, socket-activated libvirtd
│       ├── user/                # Theming (GTK + Qt), XDG/MIME, environment variables
│       └── gaming.nix           # Steam, Proton, Lutris, Gamescope, scx_lavd
├── plugins/
│   ├── noctalia/                # Shell and plugin input pins
│   ├── vicinae/                 # Launcher input pins
│   └── sources/                 # Source pins and binary release metadata
├── scripts/                     # Public-source checks
└── assets/                      # README desktop screenshot
```

`import-tree` discovers Nix files under `modules/`. Feature files expose named `flake.nixosModules` attributes; the host explicitly imports the features it uses.

### Update pinned inputs

```bash
nix-update                   # Update all top-level inputs
nix-update noctalia          # Refresh the local Noctalia input
nix-update vicinae           # Refresh the local Vicinae input
nix-update sources           # Refresh the local source registry input
nix fmt                      # Format Nix files
nix-switch --plan
nix-switch --show-trace
```

## Private configuration

Keep credentials and machine-specific details in the ignored `.env.local` with mode `0600`. Use the Git flake (`.#nixos`) and `NIXOS_LOCAL_CONFIG` as documented above. **Do not use `path:.` for this checkout:** it can copy ignored private files into the Nix store.

After the first activation, Home Manager supplies the required `noctalia-settings` Git clean filter. Before staging synchronized Noctalia settings, confirm it is available:

```bash
git config --get filter.noctalia-settings.clean
python3 scripts/check-public-source.py
python3 scripts/check-public-source.py --history
git diff --cached
```

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| “Local configuration not found” | Export the absolute `NIXOS_LOCAL_CONFIG` path, confirm the file exists, and pass `--impure`. Preserve the variable when using `sudo`. |
| A new module is missing | Add the source file to Git (`git add <file>`) and import its module in the host configuration. |
| A desktop cache is unavailable | Retry later or use `nix-switch --allow-source-builds` if you are prepared to compile. |
| Rebuild terminal closes | The helper runs in `nix-switch.service`; reconnect and use `nix-switch --status` or `--logs`. |
| Login succeeds but the screen stays black | Inspect `journalctl -b -u display-manager` and `journalctl --user -b`. Run `niri validate` to check the compositor configuration. |
| Low disk space | Run `df -h /nix/store` and `nix-clean`. `nix-clean -d` also deletes old generations and their rollback options. |

To return to the previous system generation from a working terminal:

```bash
sudo nixos-rebuild switch --rollback
```

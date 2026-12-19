{...}: {
  flake.nixosModules.nix = {
    config,
    lib,
    pkgs,
    ...
  }: {
    nix.settings = {
      trusted-users = ["root" config.myConfig.primaryUser];
      experimental-features = ["nix-command" "flakes"];
      auto-optimise-store = true;
      # Keep devshell build inputs/outputs across GC runs so project shells
      # stay cached alongside nix-direnv GC roots.
      keep-outputs = true;
      keep-derivations = true;
      # Large IDE/browser builds duplicate several GiB in their work trees.
      # Avoid exhausting disk and RAM by building all of them concurrently.
      max-jobs = 2;
      cores = 2;
      # Try reclaiming unreferenced store paths before the filesystem fills.
      # GC roots keep installed systems and retained generations protected.
      min-free = 10 * 1024 * 1024 * 1024;
      max-free = 20 * 1024 * 1024 * 1024;

      # Declared at system level so these caches are always trusted for
      # nixos-rebuild, nix-switch, etc. without needing --accept-flake-config.
      substituters = [
        "https://cache.nixos.org"
        "https://vicinae.cachix.org"
        "https://noctalia.cachix.org"
        "https://nix-community.cachix.org"
        "https://devenv.cachix.org"
      ];
      trusted-public-keys = [
        "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
        "vicinae.cachix.org-1:1kDrfienkGHPYbkpNj1mWTr7Fm1+zcenzgTizIcI3oc="
        "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
        "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
        "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="
      ];
    };

    nixpkgs.config.allowUnfree = true;

    nix.gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 7d";
    };

    # Keep the desktop responsive while nix-daemon does heavy builds.
    nix.daemonCPUSchedPolicy = "batch";
    nix.daemonIOSchedClass = "best-effort";
    nix.daemonIOSchedPriority = 7;

    # Write /etc/nix/access-tokens.conf at activation time from .env.local so
    # the GitHub PAT never enters /nix/store. Only restart nix-daemon on change.
    system.activationScripts.nixAccessTokens = lib.stringAfter ["etc"] ''
      set -euo pipefail

      ENV_FILE=${lib.escapeShellArg "${config.myConfig.repoRoot}/.env.local"}
      OUT_FILE="/etc/nix/access-tokens.conf"
      CHANGED=0

      token="$(${pkgs.python3}/bin/python3 ${./local-value.py} "$ENV_FILE" github access_token)"

      if [ -n "$token" ]; then
        ${pkgs.coreutils}/bin/install -d -m 0755 /etc/nix
        tmp="$(${pkgs.coreutils}/bin/mktemp)"
        trap '${pkgs.coreutils}/bin/rm -f "$tmp"' EXIT
        umask 077
        printf 'access-tokens = github.com=%s\n' "$token" > "$tmp"
        if [ ! -f "$OUT_FILE" ] || ! ${pkgs.diffutils}/bin/cmp -s "$tmp" "$OUT_FILE"; then
          ${pkgs.coreutils}/bin/install -m 0600 "$tmp" "$OUT_FILE"
          CHANGED=1
        fi
      elif [ -f "$OUT_FILE" ]; then
        ${pkgs.coreutils}/bin/rm -f "$OUT_FILE"
        CHANGED=1
      fi

      if [ "$CHANGED" -eq 1 ] && ${pkgs.systemd}/bin/systemctl is-active --quiet nix-daemon; then
        ${pkgs.systemd}/bin/systemctl restart nix-daemon || true
      fi
    '';

    nix.extraOptions = ''
      warn-dirty = false
      keep-going = false
      log-lines = 20
    '';

    # Only the root daemon reads the token, not every unprivileged client.
    systemd.services.nix-daemon.environment.NIX_CONFIG = "!include /etc/nix/access-tokens.conf";
  };

  perSystem = {pkgs, ...}: {
    formatter = pkgs.alejandra;
  };
}

{localConfig, ...}: {
  flake.nixosModules.noctaliaGit = {
    config,
    lib,
    pkgs,
    ...
  }: let
    username = config.myConfig.primaryUser;
    displayName = config.myConfig.displayName;
    homeDir = "/home/${username}";

    # Literal strings replaced anywhere in settings.toml on git stage.
    # Restored on fresh checkout by expandPlaceholdersScript in noctalia.nix.
    baseRedactedValues = {
      "${homeDir}" = "REDACTED-HOME";
      "${username}" = "REDACTED-USERNAME";
      "${displayName}" = "REDACTED-DISPLAY-NAME";
    };
    extraRedactedValues = localConfig.git.redacted_values or {};
    redactedValues = baseRedactedValues // extraRedactedValues;

    # Dotted TOML paths blanked on stage (one-way; regenerated at runtime).
    baseRedactedPaths = [
      "wallpaper.default.path"
      "wallpaper.last.path"
      "wallpaper.monitors.*.path"
      "calendar.account.*.name"
    ];
    extraRedactedPaths = localConfig.git.redacted_paths or [];
    redactedPaths = baseRedactedPaths ++ extraRedactedPaths;

    noctaliaSettingsCleanFilter = pkgs.writers.writePython3 "noctalia-settings-clean-filter" {
      libraries = [pkgs.python3Packages.tomlkit];
      flakeIgnore = ["E231" "E501" "E302" "E305"];
    } ''
      import sys
      import tomlkit

      REDACTED_VALUES = ${builtins.toJSON redactedValues}
      REDACTED_PATHS = ${builtins.toJSON redactedPaths}
      PLACEHOLDER = "REDACTED-BY-GIT-FILTER"

      text = sys.stdin.read()
      for real, placeholder in REDACTED_VALUES.items():
          if real:
              text = text.replace(real, placeholder)

      doc = tomlkit.parse(text)

      def redact_path(node, parts):
          if node is None or not hasattr(node, "get"):
              return
          key, rest = parts[0], parts[1:]
          if key == "*":
              for k in list(node.keys()):
                  if rest:
                      redact_path(node.get(k), rest)
                  else:
                      node[k] = PLACEHOLDER
              return
          if key not in node:
              return
          if rest:
              redact_path(node.get(key), rest)
          else:
              node[key] = PLACEHOLDER

      for path in REDACTED_PATHS:
          redact_path(doc, path.split("."))

      sys.stdout.write(tomlkit.dumps(doc))
    '';
  in {
    config = lib.mkIf config.myConfig.shell.noctalia {
      home-manager.users.${username}.programs.git.settings.filter.noctalia-settings = {
        clean = "${noctaliaSettingsCleanFilter}";
        smudge = "cat";
        required = true;
      };
    };
  };
}

{localConfig, ...}: {
  flake.nixosModules.options = {
    lib,
    config,
    pkgs,
    ...
  }: let
    lUser = localConfig.user;
    lRepoDir = lUser.repo_dir;
    lStorage = localConfig.storage;
    lHardware = localConfig.hardware or {};
    lNetwork = localConfig.network or {};
    lHotspot = localConfig.hotspot or {};
    lPaths = localConfig.paths or {};

    capitalize = s:
      if s == ""
      then s
      else lib.toUpper (builtins.substring 0 1 s) + builtins.substring 1 (builtins.stringLength s - 1) s;

    configuredDisplayName = lUser.display_name or "";
    defaultDisplayName =
      if configuredDisplayName != ""
      then configuredDisplayName
      else lib.concatStringsSep "-" (map capitalize (lib.splitString "-" lUser.username));

    configuredAvatar = lPaths.avatar_image or "";
  in {
    options.myConfig = {
      primaryUser = lib.mkOption {
        type = lib.types.str;
        default = lUser.username;
        description = "Primary user account name.";
      };

      primaryUid = lib.mkOption {
        type = lib.types.int;
        default = lUser.uid;
        description = "UID of the primary user account.";
      };

      displayName = lib.mkOption {
        type = lib.types.str;
        default = defaultDisplayName;
        description = "Human display name used across Noctalia sync and Git redaction.";
      };

      repoRoot = lib.mkOption {
        type = lib.types.str;
        default = "/home/${config.myConfig.primaryUser}/${lRepoDir}";
        description = "Absolute path to the nixos configuration repository root.";
      };

      isUnderVoltEnabled = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable CPU undervolting and power limits. Requires BIOS Undervolt Protection disabled.";
      };

      pythonPackage = lib.mkOption {
        type = lib.types.package;
        default = pkgs.python3;
        description = "Primary user Python environment (shared with editor defaults).";
      };

      storage = lib.mkOption {
        type = lib.types.submodule {
          options = {
            rootUuid = lib.mkOption {
              type = lib.types.str;
              default = lStorage.root_uuid;
              description = "Root filesystem UUID.";
            };
            bootUuid = lib.mkOption {
              type = lib.types.str;
              default = lStorage.boot_uuid;
              description = "Boot filesystem UUID.";
            };
            windowsEspPartuuid = lib.mkOption {
              type = lib.types.str;
              default = lStorage.windows_esp_partuuid or "";
              description = "Optional Windows ESP GPT PARTUUID for Limine chainloading.";
            };
            dataDrives = lib.mkOption {
              type = lib.types.listOf (lib.types.submodule {
                options = {
                  name = lib.mkOption {
                    type = lib.types.str;
                    description = "Mount name under /mnt.";
                  };
                  uuid = lib.mkOption {
                    type = lib.types.str;
                    description = "Drive UUID for /dev/disk/by-uuid.";
                  };
                };
              });
              default = map (d: {inherit (d) name uuid;}) (lStorage.data_drives or []);
              description = "Additional NTFS data drives mounted under /mnt.";
            };
          };
        };
        default = {};
        description = "System-specific storage identifiers and mounts.";
      };

      hardware = lib.mkOption {
        type = lib.types.submodule {
          options = {
            intelBusId = lib.mkOption {
              type = lib.types.str;
              default = lHardware.intel_bus_id or "";
              description = "Intel iGPU PCI bus ID for NVIDIA PRIME.";
            };
            nvidiaBusId = lib.mkOption {
              type = lib.types.str;
              default = lHardware.nvidia_bus_id or "";
              description = "NVIDIA dGPU PCI bus ID for NVIDIA PRIME.";
            };
            displayWidth = lib.mkOption {
              type = lib.types.int;
              default = lHardware.display_width or 2560;
              description = "Primary display width in physical pixels.";
            };
            displayHeight = lib.mkOption {
              type = lib.types.int;
              default = lHardware.display_height or 1600;
              description = "Primary display height in physical pixels.";
            };
          };
        };
        default = {};
        description = "Machine-specific GPU and display parameters.";
      };

      network = lib.mkOption {
        type = lib.types.submodule {
          options = {
            wifiInterface = lib.mkOption {
              type = lib.types.str;
              default = lHotspot.interface or "wlan0";
              description = "Primary Wi-Fi interface name.";
            };
            staticIp = lib.mkOption {
              type = lib.types.str;
              default = lNetwork.static_ip or "";
              description = "Optional static IPv4 address (empty = DHCP).";
            };
            prefixLength = lib.mkOption {
              type = lib.types.int;
              default = lNetwork.prefix_length or 24;
              description = "IPv4 CIDR prefix length when staticIp is set.";
            };
            extraTcpPorts = lib.mkOption {
              type = lib.types.listOf lib.types.port;
              default = lNetwork.extra_tcp_ports or [];
              description = "Additional private TCP ports opened in the firewall.";
            };
          };
        };
        default = {};
        description = "Machine-specific network parameters.";
      };

      paths = lib.mkOption {
        type = lib.types.submodule {
          options = {
            avatarImage = lib.mkOption {
              type = lib.types.str;
              default =
                if configuredAvatar != ""
                then configuredAvatar
                else "/home/${config.myConfig.primaryUser}/avatar.png";
              description = "Path to user avatar image copied to AccountsService.";
            };
          };
        };
        default = {};
        description = "Machine-specific file paths.";
      };

      shell = lib.mkOption {
        type = lib.types.submodule {
          options = {
            noctalia = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = "Enable Noctalia shell integrations.";
            };
          };
        };
        default = {};
        description = "Feature flags for shell-specific integrations.";
      };
    };
  };
}

{...}: {
  flake.nixosModules.nixosHardware = {
    config,
    lib,
    modulesPath,
    ...
  }: let
    username = config.myConfig.primaryUser;
    uid = toString config.users.users.${username}.uid;

    root = config.myConfig.storage.rootUuid;
    boot = config.myConfig.storage.bootUuid;
    drives = config.myConfig.storage.dataDrives;

    # Helper function to create NTFS data mounts with consistent options.
    # ntfs-3g (FUSE), not the ntfs3 kernel driver: ntfs3 corrupted D:/E:
    # (MFT/index damage Windows chkdsk had to repair, Dec 2026).
    mkNtfsDataMount = {
      name,
      uuid,
    }: {
      "/mnt/${name}" = {
        device = "/dev/disk/by-uuid/${uuid}";
        fsType = "ntfs-3g";
        options = [
          "uid=${uid}"
          "gid=100"
          "rw"
          "noatime"
          "nofail"
          "umask=022"
          "windows_names"
          "x-gvfs-show"
          "x-gvfs-name=${name}"
        ];
      };
    };
  in {
    imports = [(modulesPath + "/installer/scan/not-detected.nix")];

    boot.initrd.availableKernelModules = ["xhci_pci" "nvme" "thunderbolt" "usbhid" "usb_storage" "sd_mod" "sdhci_pci"];
    boot.initrd.kernelModules = [];
    boot.kernelModules = ["kvm-intel" "bridge"];
    boot.extraModulePackages = [];

    fileSystems = lib.mkMerge ([
        {
          "/" = {
            device = "/dev/disk/by-uuid/${root}";
            fsType = "ext4";
          };

          "/boot" = {
            device = "/dev/disk/by-uuid/${boot}";
            fsType = "vfat";
            options = ["fmask=0022" "dmask=0022"];
          };
        }
      ]
      ++ map mkNtfsDataMount drives);

    swapDevices = [];

    # Removable NTFS drives mounted from the file manager also use ntfs-3g.
    services.udisks2.settings."mount_options.conf".defaults.ntfs_drivers = "ntfs";

    # Hide the other internal NTFS/ESP partitions (Windows C:, Windows ESP)
    # from udisks so the file manager can't mount and write to them.
    # D:/E: (fstab) and the NixOS /boot stay visible.
    services.udev.extraRules = ''
      SUBSYSTEM=="block", KERNEL=="nvme*", ENV{DEVTYPE}=="partition", ENV{ID_FS_TYPE}=="ntfs", ENV{ID_FS_UUID}!="${lib.concatMapStringsSep "|" (d: d.uuid) drives}", ENV{UDISKS_IGNORE}="1"
      SUBSYSTEM=="block", KERNEL=="nvme*", ENV{DEVTYPE}=="partition", ENV{ID_FS_TYPE}=="vfat", ENV{ID_FS_UUID}!="${boot}", ENV{UDISKS_IGNORE}="1"
    '';

    nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
    hardware.cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
  };
}

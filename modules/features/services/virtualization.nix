{...}: {
  flake.nixosModules.virtualization = {
    config,
    lib,
    pkgs,
    ...
  }: {
    virtualisation.libvirtd = {
      enable = true;
      # Socket-activated: libvirtd stays idle at boot (0 MB RAM) and starts
      # transparently the moment virt-manager or virsh connects.
      onBoot = "ignore";
      qemu = {
        package = pkgs.qemu_kvm;
        runAsRoot = true;
        swtpm.enable = true;
        vhostUserPackages = [pkgs.virtiofsd];
      };
    };

    # Ensure libvirtd is only socket-activated, not started unconditionally at boot.
    systemd.services.libvirtd.wantedBy = lib.mkForce [];

    programs.virt-manager.enable = true;

    users.users.${config.myConfig.primaryUser}.extraGroups = ["libvirtd" "kvm"];

    environment.variables.LIBVIRT_DEFAULT_URI = "qemu:///system";

    environment.systemPackages = with pkgs; [
      spice-gtk
      virtio-win
    ];

    # Declaratively (re)define + start the default NAT network automatically
    # whenever libvirtd starts on demand.
    systemd.services.libvirt-default-network = {
      description = "Ensure libvirt default NAT network is defined and running";
      after = ["libvirtd.service"];
      requires = ["libvirtd.service"];
      partOf = ["libvirtd.service"];
      wantedBy = ["libvirtd.service"];
      path = [pkgs.libvirt];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      script = let
        networkXml = pkgs.writeText "default-network.xml" ''
          <network>
            <name>default</name>
            <forward mode="nat"/>
            <bridge name="virbr0" stp="on" delay="0"/>
            <ip address="192.168.122.1" netmask="255.255.255.0">
              <dhcp>
                <range start="192.168.122.2" end="192.168.122.254"/>
              </dhcp>
            </ip>
          </network>
        '';
      in ''
        if ! virsh net-info default >/dev/null 2>&1; then
          virsh net-define ${networkXml}
        fi
        virsh net-autostart default
        virsh net-start default || true
      '';
    };
  };
}

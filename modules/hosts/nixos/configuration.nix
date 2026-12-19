{self, ...}: {
  flake.nixosModules.nixosConfiguration = {...}: {
    imports = [
      # core
      self.nixosModules.options
      self.nixosModules.nix
      self.nixosModules.system
      self.nixosModules.nixLd
      self.nixosModules.packages
      self.nixosModules.overlays
      self.nixosModules.performance
      self.nixosModules.rebuild
      self.nixosModules.users
      self.nixosModules.homeManager

      # hardware
      self.nixosModules.audio
      self.nixosModules.bluetooth
      self.nixosModules.boot
      self.nixosModules.displayManager
      self.nixosModules.fonts
      self.nixosModules.graphics
      self.nixosModules.locale
      self.nixosModules.network
      self.nixosModules.power
      self.nixosModules.storage
      self.nixosModules.swap
      self.nixosModules.firmware
      self.nixosModules.keyboardLeds
      self.nixosModules.fingerprint

      # desktop
      self.nixosModules.niri
      self.nixosModules.portals
      self.nixosModules.luciole
      self.nixosModules.noctalia
      self.nixosModules.vicinae
      self.nixosModules.wlrWhichKey

      # dev
      self.nixosModules.development
      self.nixosModules.fish
      self.nixosModules.git
      self.nixosModules.kitty

      # apps
      self.nixosModules.edge
      self.nixosModules.ferdium
      self.nixosModules.flatpak
      self.nixosModules.kdeconnect
      self.nixosModules.lotion
      self.nixosModules.loupe
      self.nixosModules.obs
      self.nixosModules.xdm
      self.nixosModules.fastfetch

      # media
      self.nixosModules.mpv
      self.nixosModules.spotify

      # networking
      self.nixosModules.tailscale
      self.nixosModules.throne

      # gaming
      self.nixosModules.gaming

      # services
      self.nixosModules.cockpit
      self.nixosModules.containers
      self.nixosModules.hotspot
      self.nixosModules.virtualization

      # user
      self.nixosModules.theming
      self.nixosModules.variables
      self.nixosModules.xdg
    ];
  };
}

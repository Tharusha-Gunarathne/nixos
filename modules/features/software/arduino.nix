{...}: {
  flake.nixosModules.arduino = {config, pkgs, ...}: let
    username = config.myConfig.primaryUser;
  in {
    environment.systemPackages = with pkgs; [
      # Arduino IDE 2.x. Runs in an FHS env, so board cores and toolchains
      # downloaded by Boards Manager (avr-gcc, esptool, ...) work on NixOS.
      # Libraries from Library Manager / "Add .ZIP Library" land in
      # ~/Arduino/libraries — nothing to declare here.
      arduino-ide

      # CLI for terminal / editor workflows (also FHS-wrapped):
      #   arduino-cli core install arduino:avr
      #   arduino-cli lib install "Servo"
      #   arduino-cli compile -b arduino:avr:uno . && arduino-cli upload -p /dev/ttyACM0 -b arduino:avr:uno .
      arduino-cli

      # Standalone serial monitor: picocom -b 9600 /dev/ttyACM0
      picocom
    ];

    # /dev/ttyACM* and /dev/ttyUSB* (Uno, Nano, CH340/FTDI clones, ESP boards)
    # are owned by group dialout; membership needed to upload and use serial.
    users.users.${username}.extraGroups = ["dialout"];

    # ModemManager probes new serial devices and can grab the board mid-upload.
    services.udev.extraRules = ''
      ATTRS{idVendor}=="2341", ENV{ID_MM_DEVICE_IGNORE}="1"
      ATTRS{idVendor}=="2a03", ENV{ID_MM_DEVICE_IGNORE}="1"
      ATTRS{idVendor}=="1a86", ENV{ID_MM_DEVICE_IGNORE}="1"
      ATTRS{idVendor}=="0403", ENV{ID_MM_DEVICE_IGNORE}="1"
      ATTRS{idVendor}=="10c4", ENV{ID_MM_DEVICE_IGNORE}="1"
    '';
  };
}

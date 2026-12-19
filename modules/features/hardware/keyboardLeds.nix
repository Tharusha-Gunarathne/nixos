{...}: {
  flake.nixosModules.keyboardLeds = {pkgs, ...}: let
    # Pure-Bash scroll-lock LED keeper (zero subprocess forks per tick).
    # Uses direct globbing, skips redundant sysfs writes, and waits via a
    # self-owned FIFO so SIGUSR1 toggles take effect immediately.
    ledsDaemon = pkgs.writeShellScript "keyboard-leds-daemon" ''
      shopt -s nullglob

      leds_value=1

      apply_leds() {
        local led_path current
        for led_path in /sys/class/leds/*input*scrolllock*/brightness; do
          [ -f "$led_path" ] || continue
          IFS= read -r current < "$led_path" 2>/dev/null || current=""
          if [ "$current" != "$leds_value" ]; then
            printf '%s\n' "$leds_value" > "$led_path" 2>/dev/null || true
          fi
        done
      }

      sigusr1_handler() {
        if [ "$leds_value" -eq 1 ]; then
          leds_value=0
        else
          leds_value=1
        fi
        apply_leds
      }

      trap sigusr1_handler USR1

      fifo="$(${pkgs.coreutils}/bin/mktemp -u /run/keyboard-leds.XXXXXX)"
      ${pkgs.coreutils}/bin/mkfifo "$fifo"
      exec 3<>"$fifo"
      ${pkgs.coreutils}/bin/rm -f "$fifo"

      while true; do
        apply_leds
        IFS= read -r -t 0.5 -u 3 || true
      done
    '';

    # Sends SIGUSR1 to the running daemon via systemctl (no sudo needed)
    ledsToggle = pkgs.writeShellScriptBin "keyboard-leds-toggle" ''
      echo "Toggling keyboard LEDs..."
      exec ${pkgs.systemd}/bin/systemctl kill -s USR1 keyboard-leds.service
    '';
  in {
    systemd.services.keyboard-leds = {
      description = "Keyboard scroll-lock LED keeper for Wayland";
      after = ["multi-user.target"];
      wantedBy = ["multi-user.target"];

      serviceConfig = {
        Type = "simple";
        Nice = 19;
        ExecStart = "${ledsDaemon}";
        Restart = "on-failure";
        RestartSec = "3s";
        StandardOutput = "journal";
        StandardError = "journal";
      };
    };

    security.polkit.extraConfig = ''
      polkit.addRule(function(action, subject) {
        if (action.id == "org.freedesktop.systemd1.manage-units" &&
            action.lookup("unit") == "keyboard-leds.service" &&
            action.lookup("verb") == "kill" &&
            subject.isInGroup("wheel")) {
          return polkit.Result.YES;
        }
      });
    '';

    environment.systemPackages = [ledsToggle];
  };
}

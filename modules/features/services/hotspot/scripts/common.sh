# Shared helpers sourced by hotspot scripts.

freq_to_channel() {
  local f="${1:-}"
  case "$f" in
    ""|*[!0-9]*) echo 0; return ;;
  esac
  if [ "$f" -eq 2484 ]; then
    echo 14
  elif [ "$f" -ge 2412 ] && [ "$f" -le 2472 ]; then
    echo $(( (f - 2407) / 5 ))
  elif [ "$f" -ge 5000 ]; then
    echo $(( (f - 5000) / 5 ))
  else
    echo 0
  fi
}

# `kill -0 <pid>` fails with EPERM when an unprivileged user probes a root-owned
# process. Test /proc directly and compare comm to guard against PID reuse.
pid_alive() {
  local p="${1:-}" expected="${2:-hostapd}" c
  case "$p" in
    ""|*[!0-9]*) return 1 ;;
  esac
  [ -d "/proc/$p" ] || return 1
  read -r c < "/proc/$p/comm" 2>/dev/null || return 0
  [ "$c" = "$expected" ]
}

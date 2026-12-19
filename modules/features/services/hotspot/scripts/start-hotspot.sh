set -euo pipefail

SSID="$DEFAULT_SSID"
PASS="$($READ_PASSWORD)"
PW_SET=0
NOPW_SET=0

usage() {
  cat <<'USAGE'
Usage: start-hotspot [-id <ssid>] [-pw <password> | -nopw]

  -id <ssid>      custom network name (default: from .env.local)
  -pw <password>  custom password, min 8 chars (default: from .env.local)
  -nopw           start an open network, no password
  -h, --help      show this message

-pw and -nopw cannot be used together.
USAGE
}

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    -id)
      if [ $# -lt 2 ]; then
        echo "[hotspot] -id requires a value." >&2
        usage >&2
        exit 1
      fi
      SSID="$2"
      shift 2
      ;;
    -pw)
      if [ $# -lt 2 ]; then
        echo "[hotspot] -pw requires a value." >&2
        usage >&2
        exit 1
      fi
      PASS="$2"
      PW_SET=1
      shift 2
      ;;
    -nopw)
      NOPW_SET=1
      shift
      ;;
    *)
      echo "[hotspot] Unknown argument: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [ "$PW_SET" -eq 1 ] && [ "$NOPW_SET" -eq 1 ]; then
  echo "[hotspot] -pw and -nopw cannot be used together." >&2
  usage >&2
  exit 1
fi

if [ "$NOPW_SET" -eq 1 ]; then
  PASS=""
fi

if [ "$NOPW_SET" -eq 0 ] && [ -z "$PASS" ]; then
  echo "[hotspot] No password configured. Set password under [hotspot] in .env.local, or pass -pw <password>, or pass -nopw to deliberately start an open network." >&2
  exit 1
fi

if [ -n "$PASS" ] && [ ${#PASS} -lt 8 ]; then
  echo "[hotspot] Password must be at least 8 characters." >&2
  exit 1
fi

# Reject non-printable characters that could inject directives into hostapd.conf.
case "$SSID" in
  "") echo "[hotspot] SSID must not be empty." >&2; exit 1 ;;
  *[![:print:]]*) echo "[hotspot] SSID contains non-printable characters." >&2; exit 1 ;;
esac
if [ ${#SSID} -gt 32 ]; then
  echo "[hotspot] SSID must be at most 32 characters." >&2
  exit 1
fi
case "$PASS" in
  *[![:print:]]*) echo "[hotspot] Password contains non-printable characters." >&2; exit 1 ;;
esac
if [ -n "$PASS" ] && [ ${#PASS} -gt 63 ]; then
  echo "[hotspot] Password must be at most 63 characters." >&2
  exit 1
fi

if [ -f /run/hostapd-ap0.pid ] && pid_alive "$(cat /run/hostapd-ap0.pid 2>/dev/null)" hostapd; then
  echo "[hotspot] Already running. Stop it first with: stop-hotspot" >&2
  exit 1
fi

FREQ=$(iw dev "$STA" link | grep -oP 'freq: \K[0-9]+' || true)
if [ -z "$FREQ" ]; then
  echo "[hotspot] $STA is not connected to WiFi. Connect first, then retry." >&2
  exit 1
fi

CHANNEL="$(freq_to_channel "$FREQ")"
if [ "$CHANNEL" -eq 0 ]; then
  echo "[hotspot] Could not map frequency $FREQ to a channel." >&2
  exit 1
fi

if [ "$FREQ" -ge 5000 ]; then
  HW_MODE="a"
else
  HW_MODE="g"
fi
echo "[hotspot] Piggybacking on $STA's current channel: $CHANNEL ($FREQ MHz, hw_mode=$HW_MODE)"

iw dev "$STA" interface add "$AP" type __ap 2>/dev/null || true

for _ in $(seq 1 15); do
  ip link show "$AP" &>/dev/null && break
  sleep 0.2
done
if ! ip link show "$AP" &>/dev/null; then
  echo "[hotspot] $AP never appeared. Try: sudo hotspot-reset" >&2
  exit 1
fi

# Down/flush only — never delete and re-add (avoids STA reassociation blip).
ip link set "$AP" down 2>/dev/null || true
ip addr flush dev "$AP" 2>/dev/null || true

ip link set "$AP" up
ip addr flush dev "$AP"
ip addr add "$AP_GATEWAY/24" dev "$AP"

mkdir -p /run/hostapd
cat > /run/hostapd-ap0.conf <<EOF
interface=$AP
driver=nl80211
ssid=$SSID
hw_mode=$HW_MODE
channel=$CHANNEL
ieee80211n=1
macaddr_acl=0
ctrl_interface=/run/hostapd
ctrl_interface_group=0
EOF
if [ -n "$PASS" ]; then
  cat >> /run/hostapd-ap0.conf <<EOF
wpa=2
wpa_passphrase=$PASS
wpa_key_mgmt=WPA-PSK
rsn_pairwise=CCMP
EOF
else
  echo "auth_algs=1" >> /run/hostapd-ap0.conf
fi

# Keep passphrase conf root-only; expose non-secret metadata in a public file.
chmod 600 /run/hostapd-ap0.conf
if [ -n "$PASS" ]; then SECURED=yes; else SECURED=no; fi
printf 'ssid=%s\nchannel=%s\nsecured=%s\n' "$SSID" "$CHANNEL" "$SECURED" > /run/hotspot-ap0.info
chmod 644 /run/hotspot-ap0.info
hostapd -B /run/hostapd-ap0.conf -P /run/hostapd-ap0.pid

sleep 1
if [ ! -f /run/hostapd-ap0.pid ] || ! pid_alive "$(cat /run/hostapd-ap0.pid 2>/dev/null)" hostapd; then
  echo "[hotspot] hostapd exited during startup on channel $CHANNEL." >&2
  echo "[hotspot] To see why, run it in the foreground:" >&2
  echo "[hotspot]   sudo hostapd /run/hostapd-ap0.conf" >&2
  rm -f /run/hostapd-ap0.pid
  ip addr flush dev "$AP" 2>/dev/null || true
  ip link set "$AP" down 2>/dev/null || true
  exit 1
fi

dnsmasq \
  --interface="$AP" --bind-interfaces --except-interface=lo \
  --dhcp-range="$DHCP_START,$DHCP_END,12h" \
  --no-resolv --server=1.1.1.1 --server=8.8.8.8 \
  --pid-file=/run/dnsmasq-ap0.pid

iptables -t nat -A POSTROUTING -s "$AP_CIDR" -o "$STA" -j MASQUERADE
iptables -A FORWARD -i "$AP" -o "$STA" -j ACCEPT
iptables -A FORWARD -i "$STA" -o "$AP" -m state --state RELATED,ESTABLISHED -j ACCEPT

echo "[hotspot] Active. SSID: $SSID  |  Stop with: stop-hotspot"

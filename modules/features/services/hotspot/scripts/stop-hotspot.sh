set -euo pipefail

echo "[hotspot] Stopping hotspot..."

iptables -t nat -D POSTROUTING -s "$AP_CIDR" -o "$STA" -j MASQUERADE 2>/dev/null || true
iptables -D FORWARD -i "$AP" -o "$STA" -j ACCEPT 2>/dev/null || true
iptables -D FORWARD -i "$STA" -o "$AP" -m state --state RELATED,ESTABLISHED -j ACCEPT 2>/dev/null || true

if [ -f /run/dnsmasq-ap0.pid ]; then
  kill "$(cat /run/dnsmasq-ap0.pid)" 2>/dev/null || true
  rm -f /run/dnsmasq-ap0.pid
fi
if [ -f /run/hostapd-ap0.pid ]; then
  kill "$(cat /run/hostapd-ap0.pid)" 2>/dev/null || true
  rm -f /run/hostapd-ap0.pid
fi
rm -f /run/hotspot-ap0.info /run/hostapd-ap0.conf

ip addr flush dev "$AP" 2>/dev/null || true
ip link set "$AP" down 2>/dev/null || true

echo "[hotspot] Hotspot stopped. $STA's connection is untouched."

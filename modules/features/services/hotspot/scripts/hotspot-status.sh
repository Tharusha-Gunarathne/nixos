set -o pipefail

JSON=0

while [ $# -gt 0 ]; do
  case "$1" in
    --json) JSON=1; shift ;;
    --ap)   [ $# -ge 2 ] || { echo "hotspot-status: --ap requires a value" >&2; exit 1; }; AP="$2"; shift 2 ;;
    --sta)  [ $# -ge 2 ] || { echo "hotspot-status: --sta requires a value" >&2; exit 1; }; STA="$2"; shift 2 ;;
    -h|--help) echo "Usage: hotspot-status [--json] [--ap <iface>] [--sta <iface>]"; exit 0 ;;
    *) echo "hotspot-status: unknown argument: $1" >&2; exit 1 ;;
  esac
done

ACTIVE=false
if [ -f /run/hostapd-ap0.pid ] && pid_alive "$(cat /run/hostapd-ap0.pid 2>/dev/null)" hostapd; then
  ACTIVE=true
fi

AP_SSID=""
AP_CHANNEL=0
SECURED=no
if [ "$ACTIVE" = true ] && [ -f /run/hotspot-ap0.info ]; then
  AP_SSID=$(sed -n 's/^ssid=//p' /run/hotspot-ap0.info | head -n1)
  AP_CHANNEL=$(sed -n 's/^channel=//p' /run/hotspot-ap0.info | head -n1)
  SECURED=$(sed -n 's/^secured=//p' /run/hotspot-ap0.info | head -n1)
fi
case "$AP_CHANNEL" in (""|*[!0-9]*) AP_CHANNEL=0 ;; esac
case "$SECURED" in (yes) SECURED=true ;; (*) SECURED=false ;; esac

GATEWAY=$(ip -4 -o addr show dev "$AP" 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -n1)

UP_CONNECTED=false
UP_SSID=""
UP_CHANNEL=0
LINK=$(iw dev "$STA" link 2>/dev/null || true)
if [ -n "$LINK" ] && ! printf '%s\n' "$LINK" | grep -qi '^Not connected'; then
  UP_CONNECTED=true
  UP_SSID=$(printf '%s\n' "$LINK" | sed -n 's/^[[:space:]]*SSID: //p' | head -n1)
  UP_FREQ=$(printf '%s\n' "$LINK" | sed -n 's/^[[:space:]]*freq: //p' | head -n1 | awk '{print $1}')
  UP_CHANNEL=$(freq_to_channel "${UP_FREQ:-}")
fi

CLIENTS='[]'
if [ "$ACTIVE" = true ]; then
  NEIGH=$(ip -4 neigh show dev "$AP" 2>/dev/null | grep -v -e FAILED -e INCOMPLETE || true)

  STATIONS_OK=1
  if ! STATIONS=$(iw dev "$AP" station dump 2>/dev/null); then
    if ! STATIONS=$(sudo -n hotspot-stations "$AP" 2>/dev/null); then
      STATIONS=""
      STATIONS_OK=0
    fi
  fi

  CLIENTS=$( {
      printf '%s\n' "$STATIONS" | sed 's/^/S /'
      printf '%s\n' "$NEIGH"    | sed 's/^/N /'
    } | awk -v stations_ok="$STATIONS_OK" '
        $1=="S" && $2=="Station" { mac=tolower($3); assoc[mac]=1 }
        $1=="S" && $2=="signal:" { if (mac != "") sig[mac]=$3 }
        $1=="N" && $3=="lladdr"  { m=tolower($4); ip[m]=$2; neigh[m]=1 }
        END {
          if (stations_ok == "1") { for (m in assoc) show[m]=1 }
          else                    { for (m in neigh) show[m]=1 }
          for (m in show)
            printf "%s\t%s\t%s\n", m, (m in ip ? ip[m] : ""), (m in sig ? sig[m] : "")
        }
      ' | jq -R -s '
        split("\n") | map(select(length > 0) | split("\t") | {
          mac:    .[0],
          ip:     .[1],
          signal: (if .[2] == "" then null else (.[2] | tonumber? // null) end)
        })')
  case "$CLIENTS" in ("") CLIENTS='[]' ;; esac
fi

if [ "$JSON" -eq 1 ]; then
  jq -n \
    --argjson available true \
    --argjson active "$ACTIVE" \
    --arg     ssid "$AP_SSID" \
    --arg     ap_interface "$AP" \
    --arg     sta_interface "$STA" \
    --argjson channel "$AP_CHANNEL" \
    --arg     gateway "${GATEWAY:-}" \
    --argjson up_connected "$UP_CONNECTED" \
    --arg     up_ssid "$UP_SSID" \
    --argjson up_channel "$UP_CHANNEL" \
    --argjson clients "$CLIENTS" \
    --argjson secured "$SECURED" \
    --arg     default_ssid "$DEFAULT_SSID" \
    '{
       available: $available,
       active: $active,
       ssid: $ssid,
       ap_interface: $ap_interface,
       sta_interface: $sta_interface,
       channel: $channel,
       secured: $secured,
       default_ssid: $default_ssid,
       gateway: $gateway,
       uplink: { connected: $up_connected, ssid: $up_ssid, channel: $up_channel },
       clients: $clients,
       error: ""
     }'
  exit 0
fi

if [ "$ACTIVE" = true ]; then
  echo "[hotspot] Active. SSID: ${AP_SSID:-$DEFAULT_SSID}  |  channel: $AP_CHANNEL"
  [ -n "${GATEWAY:-}" ] && echo "[hotspot] Gateway: $GATEWAY"
  echo "[hotspot] Clients: $(printf '%s' "$CLIENTS" | jq 'length')"
else
  echo "[hotspot] Not active."
fi
if [ "$UP_CONNECTED" = true ]; then
  echo "[hotspot] Uplink: $UP_SSID on $STA (channel $UP_CHANNEL)"
else
  echo "[hotspot] Uplink: $STA is not connected."
fi

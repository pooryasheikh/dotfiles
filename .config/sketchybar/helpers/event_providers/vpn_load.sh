#!/bin/bash
# Detects an active VPN tunnel (Pritunl/OpenVPN tun0 or any tun/utun with peer)
# and pings the real gateway to verify connectivity beyond just "connected" status.
EVENT_NAME="${1:-vpn_update}"
INTERVAL="${2:-5}"
SELECT_FILE="$HOME/.cache/sketchybar_vpn_iface"

GP_LOG="/Library/Logs/PaloAltoNetworks/GlobalProtect/PanGPS.log"

# Best-effort guess of which VPN client owns an interface. The tunnel owner
# is a root process, so lsof can't see it; GlobalProtect logs its interface
# when it runs a HIP check, and anything else is Pritunl if its openvpn runs.
app_for() {
  if [ "$1" = "$gp_iface" ]; then echo GlobalProtect
  elif pgrep -qf pritunl-openvpn; then echo Pritunl
  else echo "$1"; fi
}

while true; do
  gp_iface=$(tail -n 3000 "$GP_LOG" 2>/dev/null | grep -oE 'PanGpHip .* (u?tun[0-9]+) *$' | tail -1 | awk '{print $NF}')
  # Collect every tun/utun interface with a point-to-point inet address
  # utun0 is skipped — reserved by docker-mac-net-connect
  all_info=$(ifconfig 2>/dev/null | awk '
    /^(tun[0-9]+|utun[1-9][0-9]*):/ { iface = substr($1, 1, length($1) - 1) }
    iface && /inet [1-9][0-9]*\.[0-9]/ && /-->/ { print iface " " $2 " " $4; iface = "" }
  ')
  ifaces=$(echo "$all_info" | awk 'NF{print $1 " " $2}' | while read -r n ip; do printf "%s%s:%s:%s" "$sep" "$n" "$ip" "$(app_for "$n")"; sep=","; done)

  # User-selected tunnel (set by clicking in the popup); otherwise prefer a
  # tunnel that actually has routes, falling back to the first one found.
  selected=$(cat "$SELECT_FILE" 2>/dev/null)
  iface_info=""
  [ -n "$selected" ] && iface_info=$(echo "$all_info" | awk -v s="$selected" '$1 == s { print; exit }')
  if [ -z "$iface_info" ]; then
    while read -r cand; do
      [ -z "$cand" ] && continue
      if netstat -rn -f inet 2>/dev/null | awk -v ifc="${cand%% *}" '$NF == ifc { f=1 } END { exit !f }'; then
        iface_info="$cand"; break
      fi
    done <<< "$all_info"
    [ -z "$iface_info" ] && iface_info=$(echo "$all_info" | head -1)
  fi

  if [ -z "$iface_info" ]; then
    sketchybar --trigger "$EVENT_NAME" state=disconnected ping="" gateway="" iface="" local_ip="" ifaces=""
  else
    read -r iface local_ip peer <<< "$iface_info"
    # Some VPN clients (e.g. Pritunl/GlobalProtect on utunN) report the peer
    # as their own local address, which isn't reachable in any meaningful
    # sense — pinging it just measures the loopback, not the tunnel. Instead,
    # pull the real next-hop gateway for this interface from the routing
    # table (netstat -rn is macOS's `ip route`), skipping host (UH) routes
    # and any "gateway" that's just the interface's own address.
    gateway=$(netstat -rn -f inet 2>/dev/null | awk -v ifc="$iface" -v self="$local_ip" \
      '$NF == ifc && $3 ~ /G/ && $2 != self { print $2; exit }')
    if [ -z "$gateway" ]; then
      # No real next hop (e.g. GlobalProtect: routes point at our own
      # address). Probe a DNS server the system uses whose route goes
      # through this tunnel instead.
      gateway=$(scutil --dns 2>/dev/null | awk '/nameserver\[[0-9]+\]/ && $3 ~ /^[0-9.]+$/ && !seen[$3]++ { print $3 }' | while read -r ns; do
        [ "$(route -n get "$ns" 2>/dev/null | awk '/interface:/{print $2}')" = "$iface" ] || continue
        ping -c 1 -W 1000 "$ns" >/dev/null 2>&1 && { echo "$ns"; break; }
      done)
      [ -z "$gateway" ] && gateway="$peer"
    fi
    ping_ms=$(ping -c 1 -W 1000 "$gateway" 2>/dev/null | awk -F'/' '/round-trip/{printf "%d", $5}')
    if [ -n "$ping_ms" ]; then
      sketchybar --trigger "$EVENT_NAME" state=connected ping="${ping_ms}ms" gateway="$gateway" iface="$iface" local_ip="$local_ip" ifaces="$ifaces" selected="$iface"
    else
      sketchybar --trigger "$EVENT_NAME" state=timeout ping="!" gateway="$gateway" iface="$iface" local_ip="$local_ip" ifaces="$ifaces" selected="$iface"
    fi
  fi

  sleep "$INTERVAL"
done

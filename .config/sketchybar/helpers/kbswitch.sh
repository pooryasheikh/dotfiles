#!/bin/bash
# Switch Magic Keyboard + Trackpad between Macs.
#   kbswitch.sh status   -> prints "1" if keyboard is connected to THIS Mac, else "0"
#   kbswitch.sh pull     -> (optionally) tell peers to let go, then connect here
#   kbswitch.sh release  -> disconnect here so another Mac can grab it
BLUEUTIL=/opt/homebrew/bin/blueutil
KEYBOARD="08-65-18-bb-a8-92"
TRACKPAD="08-65-18-b7-98-d7"
DEVICES=("$KEYBOARD" "$TRACKPAD")

# Optional: ssh hosts of the OTHER Macs (needs Remote Login + key auth).
# When set, "pull" asks them to disconnect first, which makes the handover reliable.
PEERS=()
[ -f "$(dirname "$0")/../kbswitch.conf" ] && . "$(dirname "$0")/../kbswitch.conf"

case "$1" in
  status)
    "$BLUEUTIL" --is-connected "$KEYBOARD"
    ;;
  pull)
    for p in "${PEERS[@]}"; do
      for d in "${DEVICES[@]}"; do
        ssh -o BatchMode=yes -o ConnectTimeout=3 "$p" "$BLUEUTIL --disconnect $d" >/dev/null 2>&1 &
      done
    done
    wait
    for d in "${DEVICES[@]}"; do
      for _ in 1 2 3 4 5; do
        "$BLUEUTIL" --connect "$d" >/dev/null 2>&1
        [ "$("$BLUEUTIL" --is-connected "$d")" = "1" ] && break
        sleep 1
      done
    done
    ;;
  release)
    for d in "${DEVICES[@]}"; do "$BLUEUTIL" --disconnect "$d"; done
    ;;
esac

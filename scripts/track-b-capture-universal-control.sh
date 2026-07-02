#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 ]]; then
  cat >&2 <<'USAGE'
Usage:
  scripts/track-b-capture-universal-control.sh <ipad-ip-or-host> [out-dir]

Example:
  scripts/track-b-capture-universal-control.sh 192.168.1.42

What to do while it runs:
  1. Start or reconnect a real Mac -> iPad Universal Control session.
  2. Move the Mac pointer onto the iPad.
  3. Type a few keys.
  4. Move the pointer back to the Mac.
  5. Press Ctrl-C in this terminal.
USAGE
  exit 2
fi

IPAD_HOST="$1"
OUT_DIR="${2:-$HOME/bt_research}"
STAMP="$(date +%Y%m%d-%H%M%S)"
BASE="$OUT_DIR/uc-session-$STAMP"

mkdir -p "$OUT_DIR"

echo "Writing captures under: $BASE.*.pcap"
echo "Target iPad host/IP: $IPAD_HOST"
echo
echo "Capturing three likely paths:"
echo "  en0   normal WiFi/LAN traffic filtered to host $IPAD_HOST"
echo "  awdl0 Apple Wireless Direct Link traffic used by Continuity/Rapport"
echo "  llw0  low-latency WiFi peer traffic if active on this Mac"
echo
echo "Press Ctrl-C after moving pointer/keyboard across the Universal Control boundary."

PIDS=()
CLEANED_UP=0
cleanup() {
  if [[ "$CLEANED_UP" == "1" ]]; then
    return
  fi
  CLEANED_UP=1
  echo
  echo "Stopping captures..."
  for pid in "${PIDS[@]}"; do
    if kill -0 "$pid" 2>/dev/null; then
      sudo kill -INT "$pid" 2>/dev/null || true
    fi
  done
  wait || true
  echo "Done. Files:"
  ls -lh "$BASE".*.pcap 2>/dev/null || true
}
trap cleanup INT TERM EXIT

sudo tcpdump -i en0 -s 0 -w "$BASE.en0.pcap" "host $IPAD_HOST or port 5353 or port 3722" &
PIDS+=("$!")

sudo tcpdump -i awdl0 -s 0 -w "$BASE.awdl0.pcap" &
PIDS+=("$!")

if ifconfig llw0 2>/dev/null | grep -q "status: active"; then
  sudo tcpdump -i llw0 -s 0 -w "$BASE.llw0.pcap" &
  PIDS+=("$!")
else
  echo "llw0 is inactive; skipping llw0 capture."
fi

wait

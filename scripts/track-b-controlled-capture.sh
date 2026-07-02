#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 ]]; then
  cat >&2 <<'USAGE'
Usage:
  scripts/track-b-controlled-capture.sh <ipad-ip-or-host> [label] [out-dir]

Example:
  scripts/track-b-controlled-capture.sh 192.168.1.227 iphone-mouse
  scripts/track-b-controlled-capture.sh 192.168.1.227 mac-trackpad

This captures Universal Control traffic while also writing phase timestamps.
Run once using the Mac's built-in trackpad, then again using the iPhone mouse
as the Mac input source.
USAGE
  exit 2
fi

IPAD_HOST="$1"
LABEL="${2:-controlled}"
OUT_DIR="${3:-$HOME/bt_research}"
STAMP="$(date +%Y%m%d-%H%M%S)"
BASE="$OUT_DIR/uc-$LABEL-$STAMP"
PHASE_LOG="$BASE.phases.tsv"

mkdir -p "$OUT_DIR"

PIDS=()
CLEANED_UP=0
phase() {
  local name="$1"
  local note="${2:-}"
  printf "%s\t%s\t%s\n" "$(date +%s.%N)" "$name" "$note" | tee -a "$PHASE_LOG"
}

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
  phase "capture_end" "$LABEL"
  echo "Done. Files:"
  ls -lh "$BASE".* 2>/dev/null || true
}
trap cleanup INT TERM EXIT

cat > "$PHASE_LOG" <<EOF
timestamp	phase	note
EOF

echo "Writing captures under: $BASE.*"
echo "Target iPad host/IP: $IPAD_HOST"
echo "Label: $LABEL"
echo
echo "Make sure Universal Control is connected before continuing."
read -r -p "Press Return to start tcpdump captures..."

phase "capture_start" "$LABEL"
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

sleep 1

echo
echo "Phase plan:"
echo "  idle_1:       hands off pointer/keyboard"
echo "  pointer_move: move pointer on iPad using this input source"
echo "  idle_2:       hands off"
echo "  key_aaa:      type aaa into iPad target"
echo "  idle_3:       hands off"
echo "  click_once:   click once on iPad"
echo "  idle_4:       hands off"
echo

read -r -p "Press Return, then do NOTHING for 5 seconds..."
phase "idle_1_start" "$LABEL"
sleep 5
phase "idle_1_end" "$LABEL"

read -r -p "Press Return, then move pointer on the iPad for 5 seconds..."
phase "pointer_move_start" "$LABEL"
sleep 5
phase "pointer_move_end" "$LABEL"

read -r -p "Press Return, then do NOTHING for 5 seconds..."
phase "idle_2_start" "$LABEL"
sleep 5
phase "idle_2_end" "$LABEL"

read -r -p "Press Return, then type exactly aaa..."
phase "key_aaa_start" "$LABEL"
sleep 3
phase "key_aaa_end" "$LABEL"

read -r -p "Press Return, then do NOTHING for 5 seconds..."
phase "idle_3_start" "$LABEL"
sleep 5
phase "idle_3_end" "$LABEL"

read -r -p "Press Return, then click once on the iPad..."
phase "click_once_start" "$LABEL"
sleep 3
phase "click_once_end" "$LABEL"

read -r -p "Press Return, then do NOTHING for 5 seconds..."
phase "idle_4_start" "$LABEL"
sleep 5
phase "idle_4_end" "$LABEL"

cleanup

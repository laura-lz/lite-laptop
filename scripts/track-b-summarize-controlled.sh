#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 ]]; then
  cat >&2 <<'USAGE'
Usage:
  scripts/track-b-summarize-controlled.sh <capture-base>

Example:
  scripts/track-b-summarize-controlled.sh ~/bt_research/uc-iphone-mouse-20260701-170000

Requires:
  <capture-base>.awdl0.pcap
  <capture-base>.phases.tsv
USAGE
  exit 2
fi

BASE="${1%.*}"
PCAP="$BASE.awdl0.pcap"
PHASES="$BASE.phases.tsv"

if [[ ! -f "$PCAP" ]]; then
  echo "Missing $PCAP" >&2
  exit 1
fi
if [[ ! -f "$PHASES" ]]; then
  echo "Missing $PHASES" >&2
  exit 1
fi

TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

tcpdump -nn -tt -q -r "$PCAP" 'tcp and greater 0' 2>/dev/null |
  awk '/tcp/ { print $1 "\t" $7 }' > "$TMP"

awk -F'\t' '
  NR == FNR {
    if (NR == 1) next
    t[$2] = $1
    next
  }
  function add_window(name, start_name, end_name) {
    if ((start_name in t) && (end_name in t)) {
      w_count++
      wname[w_count] = name
      ws[w_count] = t[start_name]
      we[w_count] = t[end_name]
    }
  }
  FNR == 1 {
    add_window("idle_1", "idle_1_start", "idle_1_end")
    add_window("pointer_move", "pointer_move_start", "pointer_move_end")
    add_window("idle_2", "idle_2_start", "idle_2_end")
    add_window("key_aaa", "key_aaa_start", "key_aaa_end")
    add_window("idle_3", "idle_3_start", "idle_3_end")
    add_window("click_once", "click_once_start", "click_once_end")
    add_window("idle_4", "idle_4_start", "idle_4_end")
  }
  {
    ts = $1 + 0
    len = $2 + 0
    for (i = 1; i <= w_count; i++) {
      if (ts >= ws[i] && ts <= we[i]) {
        packets[wname[i]]++
        bytes[wname[i]] += len
        size_counts[wname[i], len]++
      }
    }
  }
  END {
    printf "%-14s %8s %10s %s\n", "phase", "packets", "bytes", "top_payload_sizes"
    for (i = 1; i <= w_count; i++) {
      name = wname[i]
      top = ""
      for (k in size_counts) {
        split(k, parts, SUBSEP)
        if (parts[1] == name) {
          top = top sprintf("%s:%s ", parts[2], size_counts[k])
        }
      }
      printf "%-14s %8d %10d %s\n", name, packets[name], bytes[name], top
    }
  }
' "$PHASES" "$TMP"

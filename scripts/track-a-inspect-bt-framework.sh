#!/usr/bin/env bash
set -euo pipefail

framework_dir="${1:-research/track-a/BluetoothManager.framework}"
binary="$framework_dir/BluetoothManager"
out_dir="${BT_RESEARCH_DIR:-$PWD/research/track-a}"
headers="$out_dir/BluetoothManager_headers.h"
strings_out="$out_dir/BluetoothManager_hid_strings.txt"
objc_out="$out_dir/BluetoothManager_objc_otool.txt"
objc_hits="$out_dir/BluetoothManager_objc_hits.txt"

if [[ ! -e "$binary" ]]; then
  echo "BluetoothManager binary not found: $binary" >&2
  if [[ -L "$binary" ]]; then
    echo "The path is a broken symlink, which can happen on macOS dyld-cache stubs." >&2
  fi
  echo "Use an extracted iOS BluetoothManager.framework from the matching iPhone IPSW." >&2
  exit 1
fi

mkdir -p "$out_dir"

if command -v class-dump >/dev/null 2>&1; then
  echo "Running class-dump"
  class-dump "$binary" > "$headers" 2>&1 || true
  grep -iE 'hid|peripheral|report|descriptor|advertis|BTLocalDevice|BTPairing|BTDevice' "$headers" \
    > "$out_dir/BluetoothManager_header_hits.txt" || true
else
  echo "class-dump not found; skipping header generation." >&2
  echo "Homebrew may not provide class-dump on current macOS; using otool fallback." >&2
fi

if command -v otool >/dev/null 2>&1; then
  echo "Running otool Objective-C metadata scan"
  otool -ov "$binary" > "$objc_out" 2>&1 || true
  grep -iE 'hid|peripheral|report|descriptor|advertis|BTLocalDevice|BTPairing|BTDevice' "$objc_out" \
    > "$objc_hits" || true
fi

echo "Extracting candidate strings"
strings -a "$binary" |
  grep -iE 'hid|peripheral|report|descriptor|advertis|BTLocalDevice|BTPairing|BTDevice' |
  sort -u > "$strings_out" || true

echo "Wrote:"
echo "  $strings_out"
if [[ -f "$headers" ]]; then
  echo "  $headers"
  echo "  $out_dir/BluetoothManager_header_hits.txt"
fi
if [[ -f "$objc_out" ]]; then
  echo "  $objc_out"
  echo "  $objc_hits"
fi

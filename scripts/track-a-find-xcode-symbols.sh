#!/usr/bin/env bash
set -euo pipefail

product_type="${1:-iPhone16,1}"
framework="${2:-BluetoothManager.framework}"
device_support_dir="${XCODE_DEVICE_SUPPORT_DIR:-$HOME/Library/Developer/Xcode/iOS DeviceSupport}"

if [[ ! -d "$device_support_dir" ]]; then
  echo "No Xcode iOS DeviceSupport directory found at: $device_support_dir" >&2
  echo "Connect the iPhone to Xcode and wait for symbol preparation to finish." >&2
  exit 1
fi

echo "Searching Xcode DeviceSupport for $product_type $framework"
find "$device_support_dir" \
  -path "*$product_type*/Symbols/System/Library/PrivateFrameworks/$framework" \
  -maxdepth 8 \
  -print

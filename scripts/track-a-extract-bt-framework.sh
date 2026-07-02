#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat >&2 <<'EOF'
Usage:
  scripts/track-a-extract-bt-framework.sh /path/to/iPhone.ipsw

This script is intentionally metadata-first. Modern IPSWs often store the root
filesystem as encrypted .dmg.aea files, so blindly extracting/mounting the
largest .dmg is slow and usually wrong.

Preferred path:
  1. Connect the iPhone to Xcode so it creates iOS DeviceSupport symbols.
  2. Run scripts/track-a-find-xcode-symbols.sh.
  3. Inspect that framework with scripts/track-a-inspect-bt-framework.sh.

Only use IPSW extraction if you have a known way to decrypt/mount the .dmg.aea
for this OS build.
EOF
  exit 2
}

if [[ $# -ne 1 ]]; then
  usage
fi

ipsw_path="$1"
work_dir="${BT_RESEARCH_DIR:-$PWD/research/track-a}"
metadata_dir="$work_dir/ipsw_metadata"

if [[ ! -f "$ipsw_path" ]]; then
  echo "IPSW not found: $ipsw_path" >&2
  exit 1
fi

mkdir -p "$metadata_dir"

echo "Extracting small IPSW metadata files only"
unzip -o "$ipsw_path" BuildManifest.plist Restore.plist SystemVersion.plist -d "$metadata_dir"

echo
echo "IPSW identity:"
plutil -p "$metadata_dir/SystemVersion.plist"

echo
echo "OS image from BuildManifest:"
/usr/libexec/PlistBuddy -c 'Print :BuildIdentities:0:Manifest:OS:Info:Path' \
  "$metadata_dir/BuildManifest.plist" || true

echo
echo "Restore APFS images:"
/usr/libexec/PlistBuddy -c 'Print :SystemRestoreImageFileSystems' \
  "$metadata_dir/Restore.plist" || true

echo
echo "Stopping before large extraction."
echo "This IPSW uses .dmg.aea restore images; plain hdiutil cannot mount them directly."
echo "Use Xcode DeviceSupport symbols first:"
echo "  scripts/track-a-find-xcode-symbols.sh"

# Local Setup

Follow these steps before running the Track A experiment.

## 1. Confirm Device Versions

On the iPhone:

1. Open Settings.
2. Go to General > About.
3. Note the model name and iOS version.

On the iPad:

1. Open Settings.
2. Go to General > About.
3. Note the model name and iPadOS version.

Add those values to `FINDINGS.md`.

## 2. Prefer Xcode DeviceSupport Symbols

For modern IPSWs, the root filesystem may be packaged as encrypted `.dmg.aea`
files. Those are large and not mountable with plain `hdiutil`.

Before using the IPSW path, try the faster Xcode symbol-cache route:

1. Connect the iPhone to the Mac.
2. Open Xcode > Window > Devices and Simulators.
3. Select the iPhone and wait for symbol preparation to finish.
4. From the repo root, run:

```sh
scripts/track-a-find-xcode-symbols.sh iPhone16,1
```

Then inspect the printed `BluetoothManager.framework` path:

```sh
scripts/track-a-inspect-bt-framework.sh "<printed framework path>"
```

## 3. IPSW Metadata Fallback

Download the IPSW for the exact iPhone model and iOS version from:

```text
https://ipsw.me
```

Put it somewhere local, for example:

```text
~/Downloads/<iphone-model-and-version>.ipsw
```

Do not commit the IPSW. The repo ignores `*.ipsw`.

## 4. Read IPSW Metadata

From the repo root:

```sh
scripts/track-a-extract-bt-framework.sh ~/Downloads/<iphone-model-and-version>.ipsw
```

This extracts only small metadata files and prints the APFS image names. It does
not attempt the multi-GB `.dmg.aea` decode.

## 5. Inspect the Framework

From the repo root:

```sh
scripts/track-a-inspect-bt-framework.sh
```

The inspector tries `class-dump` if available and falls back to Xcode's `otool`
metadata plus string scanning.

Review:

```text
research/track-a/BluetoothManager_hid_strings.txt
research/track-a/BluetoothManager_objc_hits.txt
```

Summarize the relevant method names and blockers in `FINDINGS.md`.

## 6. Prepare Xcode Signing

Before building the iPhone test app:

1. Open Xcode.
2. Sign in with your Apple ID.
3. Make sure the iPhone is connected or visible for wireless debugging.
4. Trust the Mac on the iPhone if prompted.
5. Confirm a blank iOS app can be built and run on the iPhone.

## 7. Prepare iPad Bluetooth Test

On the iPad:

1. Keep it nearby and on the same Apple ID.
2. Open Settings > Bluetooth.
3. Be ready to look for a newly advertised pointing device after the iPhone
   test app calls the candidate BluetoothManager APIs.

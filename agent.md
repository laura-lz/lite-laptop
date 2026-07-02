# AGENT.md — iPhone-as-iPad-Mouse

## What you're building

A system that lets an iPhone act as a system-wide pointer and keyboard for an
iPad, without any third-party hardware. The iPhone captures motion or touch
input and the iPad receives it as real pointer events.

## Device setup

- **Mac** (macOS 15, M-series, SIP off) — framework inspection, packet capture
- **iPhone 15 Pro, iOS 26.5** — input source; sideload test apps via Xcode
- **iPad Air M3, iPadOS 26.5** — pointer target; same WiFi + same iCloud account

All three on the same local network and Apple ID.

---

## What has already been tried and why it failed

### Track A — BluetoothManager HID (CLOSED)

Goal: call `MobileBluetooth.framework` C APIs to make iPhone advertise as a
Bluetooth Classic HID mouse.

What happened: `BTSessionAttachWithQueue` returned immediately with an invalid
XPC connection. `BTServer` (the daemon that owns the Bluetooth radio) only
accepts connections from Apple-signed callers with private entitlements that
a dev-provisioned profile cannot claim. Every subsequent MobileBluetooth call
is a no-op without a live session.

**Do not revisit Track A.** The BLE GATT path (below) supersedes it entirely —
same goal, public APIs, no XPC wall.

### Track B — RemoteHID / Universal Control (PARTIALLY ATTEMPTED, NOT DEAD)

Goal: speak Apple's Universal Control wire protocol so iPad accepts iPhone as
a UC peer and forwards pointer/keyboard events system-wide.

What happened: the agent inspected `RemoteHID.framework`, which turned out to
be the wrong framework — it's a Bluetooth AACP transport for accessories like
Apple Pencil Pro, not the Continuity peer protocol UC uses. `HIDRemoteDeviceAACPServer`
loaded and initialized but sat inert waiting for an AACP peer handshake.

**Track B has not actually been attempted correctly.** The right next steps are:
1. Find the actual UC stack on the Mac side (it's the sender in a normal UC
   session — exactly the role iPhone needs to play)
2. Capture a real UC session on the wire (Mac → iPad) to get ground truth on
   packet format
3. Then inspect frameworks with knowledge of what you're looking for

The Mac-side frameworks to look for (unencrypted, on your filesystem):
```bash
find /System/Library/PrivateFrameworks -name "*UniversalControl*"
find /System/Library/PrivateFrameworks -name "*CDPMon*"
ls /System/Library/PrivateFrameworks/BezelServices.framework
```

The iPhone-side symbols to check:
```bash
find ~/Library/Developer/Xcode/iOS\ DeviceSupport -name "*Continuity*"
find ~/Library/Developer/Xcode/iOS\ DeviceSupport -name "*CDPMon*"
find ~/Library/Developer/Xcode/iOS\ DeviceSupport -name "*UniversalControl*"
```

The packet capture (not yet done — do this):
```bash
# During a real Mac→iPad Universal Control session
sudo tcpdump -i en0 host <ipad-ip> -w ~/bt_research/uc_session.pcap
# Move mouse across the boundary, type a few keys, move back
# Open in Wireshark — filter for traffic between Mac IP and iPad IP
# Document: ports used, TLS or plaintext, packet size for a mouse-move event
```

Capturing the wire format is a genuine research contribution even if
impersonation ultimately fails. Do this before concluding Track B is dead.

---

## Current priority order

1. **BLE GATT experiment** — new, highest priority, not yet attempted
2. **Track B packet capture** — bounded experiment, meaningful regardless of outcome
3. **Track D build** — guaranteed to work, build in parallel, demo target
4. **Track A** — closed, do not revisit

---

## Track BLE — BLE GATT HID peripheral (NEW, START HERE)

**Why this is different from Track A:**
Track A tried to call private C APIs that message `BTServer` over XPC — a
wall you can't get past without jailbreak. This approach uses `CBPeripheralManager`,
a fully public CoreBluetooth API used by AirDrop, Find My accessories, and
thousands of App Store apps. It goes through a different, public XPC service
(`bluetoothd` peripheral role). No private APIs, no entitlements needed.

**Hypothesis:** iPadOS's Bluetooth stack will accept a BLE HID peripheral
advertised by an iPhone the same way it accepts one from any third-party
hardware, since the protocol is identical and `CBPeripheralManager` is a
legitimate public peripheral role.

**Unknown:** Apple may check the GAP appearance value, device name, or
manufacturer-specific data on the iPad side and reject iPhones specifically.
If this happens, the rejection reason is itself a useful finding — document it.

### Step 1 — Build the BLE HID peripheral app

Create a new Xcode iOS App. No special entitlements needed beyond
`NSBluetoothAlwaysUsageDescription` in Info.plist.

```swift
import UIKit
import CoreBluetooth

// HID Service and Characteristic UUIDs (Bluetooth SIG assigned)
let HID_SERVICE                = CBUUID(string: "1812")
let HID_REPORT                 = CBUUID(string: "2A4D")
let HID_REPORT_MAP             = CBUUID(string: "2A4B")
let HID_INFORMATION            = CBUUID(string: "2A4A")
let HID_CONTROL_POINT          = CBUUID(string: "2A4C")
let BATTERY_SERVICE            = CBUUID(string: "180F")
let BATTERY_LEVEL              = CBUUID(string: "2A19")
let DEVICE_INFO_SERVICE        = CBUUID(string: "180A")

// Minimal relative mouse HID report descriptor
let mouseReportDescriptor: [UInt8] = [
    0x05, 0x01,  // Usage Page (Generic Desktop)
    0x09, 0x02,  // Usage (Mouse)
    0xA1, 0x01,  // Collection (Application)
    0x09, 0x01,  //   Usage (Pointer)
    0xA1, 0x00,  //   Collection (Physical)
    0x05, 0x09,  //     Usage Page (Buttons)
    0x19, 0x01,  //     Usage Minimum (1)
    0x29, 0x03,  //     Usage Maximum (3)
    0x15, 0x00,  //     Logical Minimum (0)
    0x25, 0x01,  //     Logical Maximum (1)
    0x95, 0x03,  //     Report Count (3)
    0x75, 0x01,  //     Report Size (1)
    0x81, 0x02,  //     Input (Data, Variable, Absolute)
    0x95, 0x01,  //     Report Count (1)
    0x75, 0x05,  //     Report Size (5) — padding
    0x81, 0x03,  //     Input (Constant)
    0x05, 0x01,  //     Usage Page (Generic Desktop)
    0x09, 0x30,  //     Usage (X)
    0x09, 0x31,  //     Usage (Y)
    0x15, 0x81,  //     Logical Minimum (-127)
    0x25, 0x7F,  //     Logical Maximum (127)
    0x75, 0x08,  //     Report Size (8)
    0x95, 0x02,  //     Report Count (2)
    0x81, 0x06,  //     Input (Data, Variable, Relative)
    0xC0,        //   End Collection
    0xC0         // End Collection
]

class BLEMousePeripheral: NSObject, CBPeripheralManagerDelegate {

    var peripheralManager: CBPeripheralManager!
    var reportCharacteristic: CBMutableCharacteristic?

    override init() {
        super.init()
        peripheralManager = CBPeripheralManager(delegate: self, queue: nil)
    }

    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        guard peripheral.state == .poweredOn else {
            print("BT state: \(peripheral.state.rawValue)")
            return
        }
        print("BT powered on — setting up HID service")
        setupHIDService()
    }

    func setupHIDService() {
        // HID Information: version 1.1, country 0, flags 0x02 (normally connectable)
        let hidInfo = CBMutableCharacteristic(
            type: HID_INFORMATION,
            properties: .read,
            value: Data([0x01, 0x01, 0x00, 0x02]),
            permissions: .readable
        )

        // Report Map (the descriptor bytes above)
        let reportMap = CBMutableCharacteristic(
            type: HID_REPORT_MAP,
            properties: .read,
            value: Data(mouseReportDescriptor),
            permissions: .readable
        )

        // Control Point (write only, required by spec)
        let controlPoint = CBMutableCharacteristic(
            type: HID_CONTROL_POINT,
            properties: .writeWithoutResponse,
            value: nil,
            permissions: .writeable
        )

        // Input Report — this is what we'll send mouse events on
        // Notify + read, no static value (we'll send notifications)
        let inputReport = CBMutableCharacteristic(
            type: HID_REPORT,
            properties: [.notify, .read],
            value: nil,
            permissions: .readable
        )
        self.reportCharacteristic = inputReport

        // Battery service (some hosts require this before accepting HID)
        let batteryLevel = CBMutableCharacteristic(
            type: BATTERY_LEVEL,
            properties: .read,
            value: Data([100]),  // report 100%
            permissions: .readable
        )
        let batteryService = CBMutableService(type: BATTERY_SERVICE, primary: true)
        batteryService.characteristics = [batteryLevel]

        // HID service
        let hidService = CBMutableService(type: HID_SERVICE, primary: true)
        hidService.characteristics = [hidInfo, reportMap, controlPoint, inputReport]

        peripheralManager.add(batteryService)
        peripheralManager.add(hidService)
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        if let error { print("Add service error: \(error)"); return }
        print("Service added: \(service.uuid)")

        // Start advertising once both services are added
        if peripheralManager.isAdvertising { return }
        peripheralManager.startAdvertising([
            CBAdvertisementDataServiceUUIDsKey: [HID_SERVICE, BATTERY_SERVICE],
            CBAdvertisementDataLocalNameKey: "iPhone Mouse"
        ])
        print("Advertising as BLE HID mouse")
    }

    func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: Error?) {
        if let error { print("Advertising error: \(error)"); return }
        print("Advertising started — pair from iPad Bluetooth settings")
    }

    // Call this to send a mouse movement
    func sendMouseMove(dx: Int8, dy: Int8, buttons: UInt8 = 0) {
        guard let characteristic = reportCharacteristic else { return }
        let report = Data([buttons, UInt8(bitPattern: dx), UInt8(bitPattern: dy)])
        let success = peripheralManager.updateValue(
            report,
            for: characteristic,
            onSubscribedCentrals: nil
        )
        if !success { print("Send failed — central not subscribed yet") }
    }
}
```

Add a simple UI: a draggable pad that calls `sendMouseMove` with touch deltas,
plus a gyro toggle that uses CoreMotion (same as Track C Mode 1).

### Step 2 — Pair from iPad

On iPhone: run the app, confirm "Advertising started" in console.

On iPad: Settings → Bluetooth → look for "iPhone Mouse" in the device list.

**Key outcomes to document:**
- Device appears in iPad Bluetooth list → good, advertising works
- Device pairs successfully → very good, GATT connection accepted
- Cursor appears on iPad when you move the iPhone → success, Track BLE works
- Device appears but pairing fails with an error → document the exact error code
- Device never appears in iPad list → advertising is being filtered; try changing
  the GAP appearance value (add `CBAdvertisementDataAppearanceKey: 0x03C2` for
  mouse appearance)

### Step 3 — Add keyboard descriptor (same app)

If mouse pairing works, add a keyboard HID service in the same app. Keyboard
is a simpler HID device type and more likely to be accepted. Two services,
one peripheral, one pairing — iPhone becomes both mouse and keyboard for iPad.

```swift
// Minimal keyboard HID report descriptor
let keyboardReportDescriptor: [UInt8] = [
    0x05, 0x01,  // Usage Page (Generic Desktop)
    0x09, 0x06,  // Usage (Keyboard)
    0xA1, 0x01,  // Collection (Application)
    0x05, 0x07,  //   Usage Page (Key Codes)
    0x19, 0xE0,  //   Usage Minimum (224) — modifier keys
    0x29, 0xE7,  //   Usage Maximum (231)
    0x15, 0x00,  //   Logical Minimum (0)
    0x25, 0x01,  //   Logical Maximum (1)
    0x75, 0x01,  //   Report Size (1)
    0x95, 0x08,  //   Report Count (8)
    0x81, 0x02,  //   Input (Data, Variable, Absolute) — modifier byte
    0x95, 0x01,  //   Report Count (1)
    0x75, 0x08,  //   Report Size (8)
    0x81, 0x01,  //   Input (Constant) — reserved byte
    0x95, 0x05,  //   Report Count (5)
    0x75, 0x01,  //   Report Size (1)
    0x05, 0x08,  //   Usage Page (LEDs)
    0x19, 0x01,  //   Usage Minimum (1)
    0x29, 0x05,  //   Usage Maximum (5)
    0x91, 0x02,  //   Output (Data, Variable, Absolute) — LED output
    0x95, 0x01,  //   Report Count (1)
    0x75, 0x03,  //   Report Size (3)
    0x91, 0x01,  //   Output (Constant) — LED padding
    0x95, 0x06,  //   Report Count (6)
    0x75, 0x08,  //   Report Size (8)
    0x15, 0x00,  //   Logical Minimum (0)
    0x25, 0x65,  //   Logical Maximum (101)
    0x05, 0x07,  //   Usage Page (Key Codes)
    0x19, 0x00,  //   Usage Minimum (0)
    0x29, 0x65,  //   Usage Maximum (101)
    0x81, 0x00,  //   Input (Data, Array) — 6 key slots
    0xC0         // End Collection
]
```

---

## Track B — Packet capture (do after BLE experiment)

See the packet capture instructions in the "What has already been tried" section
above. The goal is ground truth on the Universal Control wire format. This is
bounded, meaningful research regardless of whether impersonation works.

After capture, look at the Mac-side UC framework:
```bash
find /System/Library/PrivateFrameworks -name "*UniversalControl*" -o -name "*CDPMon*"
class-dump /System/Library/PrivateFrameworks/<UC framework> > ~/bt_research/UC_headers.h
grep -i "mouse\|pointer\|event\|forward\|send\|auth\|session\|handshake" ~/bt_research/UC_headers.h
```

---

## Track D — In-app fallback (build in parallel, demo target)

The web prototype in `prototypes/track-d-web` already works. This is the
guaranteed-shippable demo. Build it to completion in parallel with BLE/B
research so there is always a working demo regardless of research outcomes.

### The full demo vision (what makes Track D compelling)

The claim is not "iPhone controls a web app." The claim is:

> A complete development workflow — write code, run it, see output — using
> an iPad as the only display and an iPhone as the only input device.
> No laptop, no keyboard, no mouse, no accessories.

Demo script:
1. iPhone and iPad on desk, nothing else
2. Stage Manager on iPad: floating Monaco window + floating terminal SSH'd
   into a UTM Ubuntu VM
3. iPhone gyro mode: tilt to move cursor across Stage Manager windows
4. iPhone trackpad mode: drag to move cursor, tap to click, focus Monaco
5. iPhone software keyboard: type a script in Monaco
6. Focus terminal window: run the script in the Linux VM
7. Output appears

Each component is real: Monaco is a real editor, UTM runs real Ubuntu ARM64,
Stage Manager is real iPadOS multitasking. The novel piece is the input layer.

### Why a Linux VM is available on iPad

UTM uses `com.apple.security.hypervisor` (granted to third-party devs since
iPadOS 17) + QEMU compiled for iOS. iPad M-series chips have ARM virtualization
extensions — same hardware as MacBook Air. ARM-on-ARM at near-native speed.
Get UTM via AltStore (not App Store). Run Ubuntu ARM64 headless, SSH into it
from a-Shell or Blink as a Stage Manager window.

### Track D implementation

See the full iPhone input app and iPad WKWebView receiver code in the previous
AGENT.md version. Key points:

- iPhone: CoreMotion gyro + UITouch relative trackpad → UDP packets (4 bytes:
  type, dx, dy, buttons) → iPad IP:9000
- iPad: UDP listener → `WKWebView.evaluateJavaScript` → synthetic
  `mousemove`/`click`/`wheel` DOM events → Monaco responds natively
- Add Bonjour/mDNS discovery to replace hardcoded IP
- iPhone software keyboard tab: sends `KeyboardEvent` injections into Monaco

### Keyboard shortcuts on iPad — what works and what doesn't

With a keyboard (real BT or iPhone-as-keyboard via BLE or Track D):
- Arrow keys, Tab focus traversal, ⌘Tab app switch work system-wide
- Monaco shortcuts work fully (command palette, go to line, symbol nav, all
  VS Code shortcuts) since Monaco is a web app
- Stage Manager window cycling: ⌘~

What doesn't work: Mouse Keys equivalent (moving system pointer via keyboard).
iPad has no Mouse Keys feature. Keyboard alone can't click arbitrary screen
coordinates — you still need a pointer source for window management and
non-focusable elements. This is why the BLE GATT mouse experiment matters:
keyboard alone is 70% of the laptop feel, pointer completes it.

---

## Findings log

Update `FINDINGS.md` after every experiment. Negative results are as valuable
as positive ones — document what was blocked and the exact error, not just
what worked.

## Do not attempt

- OS virtualization of macOS on iPad (separate hard project, out of scope)
- Further `BTSessionAttachWithQueue` / MobileBluetooth XPC probing (Track A
  is closed — BLE GATT supersedes it)
- Treating Track D as a consolation prize — it is the demo target
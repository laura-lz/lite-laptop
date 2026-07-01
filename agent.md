# AGENT.md — iPhone-as-iPad-Mouse

## What you're building

A system that lets an iPhone act as a system-wide pointer (mouse/trackpad) for an iPad, without any third-party hardware. The iPhone captures motion or touch input and the iPad receives it as real pointer events.

There are two research tracks to attempt in order. If both fail, fall back to Track D which is guaranteed to work but is scoped to one app.

---

## Device setup

- **Mac** (macOS 15, M-series) — for binary extraction, class-dumping, entitlement inspection, and packet capture
- **iPhone** — input source; you'll sideload test apps via Xcode
- **iPad** — pointer target; should be on the same WiFi as the iPhone, and on the same iCloud account

All three devices should be on the same local network and signed into the same Apple ID.

---

## Track A — BluetoothManager HID peripheral

**Goal:** make the iPhone advertise itself as a Bluetooth HID mouse so the iPad pairs with it like any third-party mouse — zero iPad-side code needed.

**Hypothesis:** `BluetoothManager.framework` contains `BTLocalDevice` with a `-setHIDEnabled:` method or equivalent. The underlying BT chip supports HID peripheral mode (Apple uses it internally for Magic Keyboard covers and Apple Pencil Pro). The question is whether a dev-signed sideloaded app can unlock it.

### Step 1 — Extract the framework binary

```bash
# Option A: extract from IPSW (no jailbreak needed)
# Download the IPSW for the iPhone's current iOS version from https://ipsw.me
# It's a zip file
mkdir -p ~/bt_research && cd ~/bt_research
unzip -o ~/Downloads/iPhone*.ipsw '*.dmg' -d ipsw_contents/

# The largest .dmg is the root filesystem
# Mount it (may need to mount nested DMGs — follow the chain)
hdiutil attach ipsw_contents/<largest>.dmg -mountpoint /Volumes/iOS_root -nobrowse

# Copy the framework
cp -r /Volumes/iOS_root/System/Library/PrivateFrameworks/BluetoothManager.framework .
hdiutil detach /Volumes/iOS_root
```

### Step 2 — Class-dump

```bash
brew install class-dump  # if not present

class-dump ~/bt_research/BluetoothManager.framework/BluetoothManager \
  > ~/bt_research/BluetoothManager_headers.h 2>&1

# Key things to look for
grep -i "hid\|peripheral\|report\|descriptor\|advertis" ~/bt_research/BluetoothManager_headers.h
grep -i "BTLocalDevice\|BTPairing\|BTDevice" ~/bt_research/BluetoothManager_headers.h
```

Document every method name containing HID, peripheral, report, or descriptor. These are your API targets.

### Step 3 — Find the required entitlements

```bash
# Mount the IPSW root again if unmounted, then check system daemons
codesign -d --entitlements :- /Volumes/iOS_root/usr/libexec/BTServer 2>/dev/null
codesign -d --entitlements :- /Volumes/iOS_root/usr/libexec/assistivetouchd 2>/dev/null
codesign -d --entitlements :- /Volumes/iOS_root/System/Library/CoreServices/SpringBoard.app/SpringBoard 2>/dev/null
```

Look for any entitlement key containing `bluetooth`, `hid`, or `peripheral`. These are the exact strings you'll put in the test app's `.entitlements` file.

### Step 4 — Build the test app

Create a new Xcode iOS App project. Minimum deployment target: iOS 16.

Add an `.entitlements` file to the target with every candidate entitlement from Step 3 set to `<true/>`. Sign with your personal dev team (free tier is fine for on-device testing).

In `ViewController.swift` or a bridging ObjC file:

```objc
// BTLocalDevice_Private.h — add to project as a bridging header
@interface BTLocalDevice : NSObject
+ (instancetype)sharedInstance;
- (void)setHIDEnabled:(BOOL)enabled;
- (BOOL)isHIDEnabled;
// Add any other relevant methods found in the class-dump
@end
```

```swift
// ViewController.swift
import UIKit

class ViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()

        guard let cls = NSClassFromString("BTLocalDevice"),
              let shared = cls.perform(NSSelectorFromString("sharedInstance"))?.takeUnretainedValue() else {
            print("BTLocalDevice not found")
            return
        }

        print("BTLocalDevice instance: \(shared)")

        // Try to read current HID state
        let isEnabled = shared.perform(NSSelectorFromString("isHIDEnabled"))
        print("HID currently enabled: \(String(describing: isEnabled))")

        // Try to enable
        shared.perform(NSSelectorFromString("setHIDEnabled:"), with: true)
        print("Called setHIDEnabled:YES")
    }
}
```

Sideload to the iPhone via Xcode. Watch the console in Xcode for log output and crash reports. The key outcomes:

- **Crash / sandbox violation in console** → entitlement mismatch; try other entitlement names
- **"BTLocalDevice not found"** → the class name is different; try `strings` on the binary to find it
- **Logs "Called setHIDEnabled:YES" without crashing** → promising; proceed to Step 5

### Step 5 — Advertise the HID descriptor

If Step 4 doesn't crash, the next goal is to make the iPhone actually advertise as a mouse. From the class-dump, find the method that accepts a report descriptor and call it with the bytes below.

```c
// Minimal relative mouse HID descriptor — 34 bytes
static const uint8_t kMouseDescriptor[] = {
    0x05, 0x01,  0x09, 0x02,  0xA1, 0x01,  0x09, 0x01,
    0xA1, 0x00,  0x05, 0x09,  0x19, 0x01,  0x29, 0x03,
    0x15, 0x00,  0x25, 0x01,  0x95, 0x03,  0x75, 0x01,
    0x81, 0x02,  0x95, 0x01,  0x75, 0x05,  0x81, 0x03,
    0x05, 0x01,  0x09, 0x30,  0x09, 0x31,  0x15, 0x81,
    0x25, 0x7F,  0x75, 0x08,  0x95, 0x02,  0x81, 0x06,
    0xC0, 0xC0
};
```

On the iPad: go to Settings → Bluetooth and look for a new device. If it appears, pair it. If the iPad's cursor appears when you move the iPhone, Track A is working.

### Track A kill condition

Stop pursuing Track A if:
- `setHIDEnabled:` (or equivalent) consistently crashes with a sandbox violation regardless of entitlements
- The class-dump shows no HID-related methods at all (meaning the HID peripheral stack is entirely below the ObjC layer and unreachable without a kext)

Move to Track B.

---

## Track B — RemoteHID / Universal Control impersonation

**Goal:** make the iPhone speak Apple's Universal Control wire protocol so the iPad believes it's in a UC session with a Mac, and accepts forwarded pointer/keyboard events system-wide.

**Hypothesis:** Universal Control authenticates peers by Apple ID account membership + device certificate, not by hardware class. An iPhone on the same iCloud account may be a valid peer.

### Step 1 — Class-dump the relevant frameworks

From the macOS IPSW or your Mac's local frameworks (macOS side is easier to inspect since SIP is already off on your dev machine):

```bash
# On Mac (SIP off assumed)
FWDIR="/System/Library/PrivateFrameworks"

class-dump $FWDIR/RemoteHID.framework/Versions/A/RemoteHID \
  > ~/bt_research/RemoteHID_headers.h 2>&1

class-dump $FWDIR/BezelServices.framework/Versions/A/BezelServices \
  > ~/bt_research/BezelServices_headers.h 2>&1

# Also look for CDPMon (Continuity Device Proximity Monitor)
find /System/Library -name "*CDPMon*" -o -name "*UCDP*" 2>/dev/null
class-dump <found path> > ~/bt_research/CDPMon_headers.h 2>&1

grep -i "mouse\|pointer\|cursor\|event\|hid\|forward\|send\|handshake\|auth\|session" \
  ~/bt_research/RemoteHID_headers.h | head -80
```

### Step 2 — Capture a real Universal Control session on the wire

Set up a real Universal Control session (Mac → iPad). Then capture the traffic.

```bash
# On Mac: create a virtual network interface mirroring the iPhone/iPad link
# rvictl works for USB-connected devices; for WiFi UC sessions, capture on the Mac's WiFi interface

# Find the right interface (the one connected to your local network)
ifconfig | grep -E "^en[0-9]"

# Capture all traffic between Mac and iPad during a UC session
# Replace en0 with your actual interface, and <ipad-ip> with your iPad's IP
sudo tcpdump -i en0 host <ipad-ip> -w ~/bt_research/uc_session.pcap

# Now: on the Mac, move your mouse onto the iPad via Universal Control
# Type a few keys
# Move mouse back to Mac
# Ctrl-C the tcpdump

# Open the capture
open ~/bt_research/uc_session.pcap  # opens in Wireshark if installed
# brew install --cask wireshark  if needed
```

In Wireshark, filter for traffic between the Mac IP and iPad IP. Look for:
- The initial discovery/announcement (likely multicast or Bonjour)
- The TCP handshake and any TLS/auth exchange
- The recurring small packets that appear when you move the mouse — those are the event packets

Document: port numbers used, whether traffic is TLS-encrypted, approximate packet size for a mouse-move event.

### Step 3 — Identify the auth mechanism

```bash
# Check what Continuity-related entitlements the UC daemon uses
ps aux | grep -i "universalcontrol\|remoteHID\|cdpmon"
# Get the PID and find the binary
ls -la /proc/<pid>/exe  # or use lsof

codesign -d --entitlements :- /path/to/universalcontrold 2>/dev/null

# Also look at what certificates are involved in the TLS handshake
# In Wireshark: filter for "tls.handshake.certificate" and inspect the cert chain
```

### Step 4 — Determine whether device class is checked

This is the critical question. In the class-dump output from Step 1, search for:

```bash
grep -i "model\|class\|mac\|iphone\|ipad\|device.type\|product" ~/bt_research/RemoteHID_headers.h
grep -i "model\|class\|mac\|iphone\|ipad\|device.type\|product" ~/bt_research/BezelServices_headers.h
```

If you find a device-type field in the handshake structs, check whether it's inside the signed/authenticated portion of the exchange (can't be forged) or in a plaintext/unsigned header (can be spoofed).

### Step 5 — Minimal iPhone implementation

If the auth mechanism looks feasible, build a minimal Swift app on iPhone that:
1. Announces itself on the local network using the same Bonjour service type as a Mac (from the packet capture)
2. Performs the handshake using the device's existing Continuity credentials (available via private Continuity APIs on the same iCloud account)
3. Sends a minimal mouse-move event packet when a slider in the UI is dragged

Start with a hardcoded delta (e.g. 10px right) just to confirm the iPad receives it and moves its cursor.

### Track B kill condition

Stop pursuing Track B if:
- The TLS handshake uses a certificate field that hard-encodes device class (e.g. "Mac" in a signed field) and that field is validated server-side on the iPad
- The auth requires a Mac-specific keychain credential that isn't present on iOS

Move to Track D.

---

## Track D — Code app mouse mod (fallback, guaranteed to work)

**Goal:** Monaco editor running in a WKWebView on iPad, controlled by iPhone touch/gyro input over local network. Scoped to that one app — no system-wide injection needed.

### Architecture

```
iPhone app
  └── CoreMotion / UITouch → delta events
      └── UDP socket → iPad IP:9000

iPad app
  └── UDP listener
      └── cursor position state
          └── WKWebView.evaluateJavaScript → synthetic mousemove/click/wheel
              └── Monaco editor responds natively
```

### iPhone app (input capture)

Create a new Xcode iOS App. Add `Network.framework`.

```swift
import UIKit
import Network
import CoreMotion

class InputViewController: UIViewController {

    var connection: NWConnection?
    let motionManager = CMMotionManager()
    var iPadHost = "192.168.1.X"  // replace with iPad's IP; add a settings UI later
    let port: UInt16 = 9000

    // Packet types
    enum PacketType: UInt8 { case move = 1, click = 2, scroll = 3 }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupConnection()
        setupGyroMode()
        setupTouchTrackpad()
    }

    func setupConnection() {
        let endpoint = NWEndpoint.hostPort(
            host: NWEndpoint.Host(iPadHost),
            port: NWEndpoint.Port(rawValue: port)!
        )
        connection = NWConnection(to: endpoint, using: .udp)
        connection?.start(queue: .global())
    }

    func send(type: PacketType, dx: Int8, dy: Int8, buttons: UInt8 = 0) {
        let data = Data([type.rawValue, UInt8(bitPattern: dx), UInt8(bitPattern: dy), buttons])
        connection?.send(content: data, completion: .idempotent)
    }

    // Mode 1: Gyroscope
    func setupGyroMode() {
        guard motionManager.isGyroAvailable else { return }
        motionManager.gyroUpdateInterval = 1.0 / 60.0
        motionManager.startGyroUpdates(to: .main) { [weak self] data, _ in
            guard let data else { return }
            let sensitivity: Double = 300
            let dx = Int8(clamping: Int(data.rotationRate.y * sensitivity))
            let dy = Int8(clamping: Int(data.rotationRate.x * sensitivity))
            if dx != 0 || dy != 0 {
                self?.send(type: .move, dx: dx, dy: dy)
            }
        }
    }

    // Mode 2: Touch trackpad (relative)
    var lastTouch: CGPoint?

    func setupTouchTrackpad() {
        // Handled via touchesMoved below — no extra setup needed
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let view = touch.view else { return }
        let current = touch.location(in: view)
        if let last = lastTouch {
            let sensitivity: CGFloat = 1.5
            let dx = Int8(clamping: Int((current.x - last.x) * sensitivity))
            let dy = Int8(clamping: Int((current.y - last.y) * sensitivity))
            send(type: .move, dx: dx, dy: dy)
        }
        lastTouch = current
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        lastTouch = nil
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        lastTouch = touches.first?.location(in: view)
    }
}

extension Int8 {
    init(clamping value: Int) {
        self = value > 127 ? 127 : value < -128 ? -128 : Int8(value)
    }
}
```

### iPad app (receiver + Monaco host)

Create a second Xcode iOS App target (or a separate project). Add `Network.framework` and `WebKit.framework`.

```swift
import UIKit
import WebKit
import Network

class EditorViewController: UIViewController {

    var webView: WKWebView!
    var listener: NWListener?
    var cursorX: Double = 400
    var cursorY: Double = 300

    override func viewDidLoad() {
        super.viewDidLoad()
        setupWebView()
        setupMonaco()
        startListening()
    }

    func setupWebView() {
        webView = WKWebView(frame: view.bounds)
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(webView)
    }

    func setupMonaco() {
        // Monaco via CDN — requires network; swap for local bundle for offline use
        let html = """
        <!DOCTYPE html>
        <html style="margin:0;padding:0;height:100%;">
        <head>
          <meta name="viewport" content="width=device-width, initial-scale=1">
          <style>
            body { margin: 0; }
            #container { width: 100vw; height: 100vh; }
            #cursor {
              position: fixed; width: 12px; height: 12px;
              background: rgba(0,120,255,0.7); border-radius: 50%;
              pointer-events: none; z-index: 9999;
              transform: translate(-50%, -50%);
              transition: left 0.016s linear, top 0.016s linear;
            }
          </style>
        </head>
        <body>
          <div id="cursor"></div>
          <div id="container"></div>
          <script src="https://cdnjs.cloudflare.com/ajax/libs/monaco-editor/0.45.0/min/vs/loader.min.js"></script>
          <script>
            require.config({ paths: { vs: 'https://cdnjs.cloudflare.com/ajax/libs/monaco-editor/0.45.0/min/vs' } });
            require(['vs/editor/editor.main'], function() {
              window.editor = monaco.editor.create(document.getElementById('container'), {
                value: '// Start coding\\n',
                language: 'javascript',
                theme: 'vs-dark',
                fontSize: 14,
                automaticLayout: true,
              });
            });

            // Cursor overlay
            const cursor = document.getElementById('cursor');
            let cx = 400, cy = 300;

            window.moveCursor = function(dx, dy) {
              cx = Math.max(0, Math.min(window.innerWidth, cx + dx));
              cy = Math.max(0, Math.min(window.innerHeight, cy + dy));
              cursor.style.left = cx + 'px';
              cursor.style.top = cy + 'px';

              // Dispatch synthetic mousemove to Monaco's container
              const el = document.getElementById('container');
              el.dispatchEvent(new MouseEvent('mousemove', {
                bubbles: true, cancelable: true,
                clientX: cx, clientY: cy
              }));
            };

            window.sendClick = function() {
              const el = document.elementFromPoint(cx, cy);
              if (el) {
                el.dispatchEvent(new MouseEvent('mousedown', { bubbles: true, clientX: cx, clientY: cy }));
                el.dispatchEvent(new MouseEvent('mouseup',   { bubbles: true, clientX: cx, clientY: cy }));
                el.dispatchEvent(new MouseEvent('click',     { bubbles: true, clientX: cx, clientY: cy }));
              }
            };
          </script>
        </body>
        </html>
        """
        webView.loadHTMLString(html, baseURL: nil)
    }

    func startListening() {
        do {
            listener = try NWListener(using: .udp, on: 9000)
            listener?.newConnectionHandler = { [weak self] conn in
                conn.start(queue: .global())
                self?.receive(on: conn)
            }
            listener?.start(queue: .global())
        } catch {
            print("Listener failed: \(error)")
        }
    }

    func receive(on connection: NWConnection) {
        connection.receiveMessage { [weak self] data, _, _, _ in
            if let data, data.count >= 3 {
                let type = data[0]
                let dx = Int(Int8(bitPattern: data[1]))
                let dy = Int(Int8(bitPattern: data[2]))
                DispatchQueue.main.async {
                    switch type {
                    case 1: // move
                        self?.webView.evaluateJavaScript("window.moveCursor(\(dx), \(dy))", completionHandler: nil)
                    case 2: // click
                        self?.webView.evaluateJavaScript("window.sendClick()", completionHandler: nil)
                    default: break
                    }
                }
            }
            self?.receive(on: connection)
        }
    }
}
```

### Track D completion checklist

- [ ] iPhone app connects to iPad IP on launch, shows active connection indicator
- [ ] Touch trackpad mode moves cursor visibly in Monaco
- [ ] Tap-to-click positions Monaco's text cursor
- [ ] Gyro mode works as an alternative (toggle in settings UI)
- [ ] Monaco is usable for basic editing (typing via iPhone software keyboard, cursor via trackpad)
- [ ] Bonjour device discovery replaces hardcoded IP

---

## General notes for the agent

- **Start with Track A** — it's the cheapest to test (just class-dump + one sideloaded app) and has the highest payoff (zero iPad-side code needed).
- **Don't spend more than 2 sessions on any single entitlement wall** — if a sandbox violation persists across 3+ entitlement combinations, the method is inaccessible without jailbreak. Log the finding and move on.
- **Track B packet capture is the most valuable research artifact** even if impersonation fails — knowing the wire format is useful regardless, and should be documented.
- **Track D is not a consolation prize** — it's a shippable demo that validates the entire input pipeline and is worth building well. If A and B both fail, D is the deliverable.
- **Don't attempt OS virtualization** (running macOS on iPad) — that's a separate, much larger project with its own deep entitlement requirements. Out of scope here.
- Commit findings from each track to a `FINDINGS.md` as you go — the negative results (what's blocked and why) are as useful as the positive ones.
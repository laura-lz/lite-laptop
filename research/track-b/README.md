# Track B: Universal Control / Ensemble

Track B investigates whether iPhone can speak Apple's Universal Control path so
the iPad accepts it as a system-wide pointer source.

## Current Read

The original `RemoteHID.framework` AACP probe was the wrong branch of the tree:
it loads, but it appears to be a Bluetooth accessory transport and sits idle
without an AACP peer.

The actual Universal Control stack on macOS is `UniversalControl.app`, bundle
identifier `com.apple.universalcontrol`, launch label `com.apple.ensemble`.
The binary contains the interesting names:

- `CompanionLink`
- `RapportStreamServer`
- `RapportStreamSession`
- `P2PController`
- `P2PBrowser`
- `WiFiP2P`
- `EnsembleHID`
- `HIDVirtualService`
- `PointerReport`
- `KeyboardReport`
- `EventMessage`

The iPad DeviceSupport symbols also include
`UniversalControl.framework/UniversalControl`, with private entitlement strings:

- `com.apple.private.universalcontrol`
- `com.apple.private.ensemble`

The iPhone DeviceSupport symbols found so far do not include
`UniversalControl.framework`, which may matter if we later try to implement a
native iPhone-side UC peer.

## Inward iPadOS Inspection

The iPad DeviceSupport symbols do not show a standalone
`universalcontrold`/`CDPMon`-style receiver daemon in the usual daemon or
CoreServices paths. The receiving/injection side appears to be framework code
hosted by system processes.

Important iPad-side pieces:

- `UniversalControl.framework`
  - `UniversalControl.UniversalControlManager`
  - `AgentXPCProxy`
  - `AgentXPCListener`
  - `UniversalControlXPCBasicInterface`
  - `UniversalControlXPCAdminInterface`
  - `com.apple.universalcontrol`
  - `com.apple.ensemble`
  - `com.apple.private.universalcontrol`
  - `com.apple.private.ensemble`
  - `missing entitlement`
  - imports `xpc_copy_entitlement_for_token`, `NSXPCConnection`,
    `NSXPCListener`, private `HID.framework`, and `libswiftXPC`

- `UniversalHID.framework`
  - `UniversalControlVirtualService`
  - `HIDVirtualServicePool`
  - `HIDVirtualService`
  - `PointerReport`
  - `KeyboardReport`
  - `AbsolutePointerReport`
  - `dispatchPointerEvents`
  - service name `com.apple.universalcontrol.virtual-service`

- `BackBoardHIDEventFoundation.framework`
  - `SendHIDEvent`
  - `BKSendHIDEventToClientWithTaskPort`
  - `BKPointerAutomationEntitlement`
  - `BKPointerRepositioningEntitlement`
  - `com.apple.backboardd.pointerAutomation`
  - `com.apple.backboardd.pointerRepositioning`
  - `com.apple.backboardd.global-pointer-event-routing`
  - log string `cannot connect ... missing entitlement`

- `Rapport.framework`
  - `RPHIDSession`
  - `RPHIDTouchSession`
  - `RPHIDTouchEvent`
  - `RPHIDGCSession`
  - `sendTouchEvent:completion:`
  - `hidCommand:destinationID:completion:`
  - service tags `_hidC` and `_hidT`
  - log string `Process '%@' is not authorized to activate Rapport`

Interpretation:

- There is definitely production code for network-originated HID/pointer input
  on iPadOS.
- The clean chain appears to be:
  `Rapport/CompanionLink` -> `UniversalControl` -> `UniversalHID virtual service`
  -> `BackBoard HID/pointer routing`.
- A normal local app probably cannot short-circuit into this chain because both
  Universal Control and BackBoard expose explicit private entitlement checks.
- The most useful remaining local probe is not packet decoding; it is trying
  `RPHIDTouchSession` from the test app and logging whether it fails with a
  Rapport authorization error, a destination/session error, or something more
  promising.

## Live Mac Clues

`ps` shows:

- `/System/Library/CoreServices/UniversalControl.app/Contents/MacOS/UniversalControl`
- `/usr/libexec/rapportd`
- `/usr/libexec/sharingd`

`lsof` against the live process set showed active Rapport sockets rather than
obvious UniversalControl-owned sockets:

- `rapportd` listening on TCP `65223`
- `rapportd` using UDP `3722`
- established IPv6 link-local connections scoped to Apple peer interfaces

This supports capturing both normal WiFi and Apple Wireless Direct Link.

## Packet Capture

Use the helper:

```bash
scripts/track-b-capture-universal-control.sh <ipad-ip>
```

While it runs:

1. Start or reconnect a real Mac -> iPad Universal Control session.
2. Move the Mac pointer onto the iPad.
3. Type a few keys.
4. Move the pointer back to the Mac.
5. Press `Ctrl-C`.

The script captures:

- `en0`: normal WiFi/LAN traffic filtered to the iPad host plus mDNS/Rapport.
- `awdl0`: Apple Wireless Direct Link traffic, likely important for Continuity.
- `llw0`: low-latency WiFi peer traffic, only if active.

Open the resulting pcaps in Wireshark and document:

- which interface contains the active UC session,
- remote IPs and ports,
- whether the stream is encrypted,
- packet sizes during mouse movement,
- packet sizes during keyboard input,
- whether reconnect/discovery traffic is mDNS, Rapport, or something else.

## Capture: 2026-07-01 16:32

Files:

- `/Users/laurazhang/bt_research/uc-session-20260701-163257.awdl0.pcap`
- `/Users/laurazhang/bt_research/uc-session-20260701-163257.en0.pcap`

Result:

- `awdl0`: 11,021 packets, 1.8 MB.
- `en0`: 70 packets, 9.7 KB.

Interpretation:

- Normal WiFi/LAN only carried discovery and small keepalive-ish traffic.
- Apple Wireless Direct Link carried the active Universal Control session.
- mDNS identified iPad as `192.168.1.227`, advertising
  `iPad._companion-link._tcp.local`.
- The Mac advertises `_companion-link._tcp.local` on port `65223`.

AWDL TCP streams:

- Control-ish stream:
  `fe80::a0ff:55ff:fe48:341d.49880 <-> fe80::2cc5:d2ff:fe04:2d9d.52269`
- Event-ish stream:
  `fe80::a0ff:55ff:fe48:341d.49881 <-> fe80::2cc5:d2ff:fe04:2d9d.52270`

The event-ish stream had about 10,966 packets and 780 KB payload. Dominant TCP
payload sizes:

- 122 bytes: 3,739 packets
- 93 bytes: 2,865 packets
- 89 bytes: 171 packets
- 59 bytes: 167 packets

Payload shape:

- The first bytes look like a frame prefix, for example `08 00 00 59` on a
  93-byte TCP payload, where `0x59` is the remaining 89 bytes.
- The body after the prefix appears high entropy, with no readable strings.

Working conclusion: Universal Control event traffic is an encrypted/framed
Rapport or CompanionLink stream over AWDL. Timing and packet sizes can identify
event classes, but raw injection likely requires participating in the paired,
Apple-authenticated Ensemble/Rapport session.

## Next Experiment: Input Source Comparison

The practical Mac-intermediary question is: if an iPhone controls the Mac
pointer, does Universal Control forward those events to iPad exactly like a
normal Mac trackpad or mouse?

Run two controlled captures:

```bash
scripts/track-b-controlled-capture.sh 192.168.1.227 mac-trackpad
scripts/track-b-controlled-capture.sh 192.168.1.227 iphone-mouse
```

For the first run, use the Mac's built-in trackpad or ordinary mouse during the
prompted phases. For the second run, use the iPhone-as-Mac-mouse input source
during the prompted phases.

After each run, summarize:

```bash
scripts/track-b-summarize-controlled.sh ~/bt_research/uc-mac-trackpad-<timestamp>
scripts/track-b-summarize-controlled.sh ~/bt_research/uc-iphone-mouse-<timestamp>
```

Compare:

- packet counts during `pointer_move`,
- dominant payload sizes during `pointer_move`,
- whether `key_aaa` and `click_once` produce distinguishable signatures,
- whether the iPhone input path is indistinguishable from a normal Mac pointer
  once Universal Control receives it.

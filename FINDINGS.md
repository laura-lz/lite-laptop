# Findings

Research log for the iPhone-as-iPad-pointer project.

Use this file to capture commands run, device and OS versions, relevant output,
screenshots or artifact paths, and the decision made after each experiment.

## Environment

- Date started: 2026-07-01
- Mac: Xcode selected at `/Applications/Xcode.app/Contents/Developer`
- iPhone: iPhone 15 Pro, iOS 26.5
- iPad: iPad Air 11-inch (M3), iPadOS 26.5
- Network:
- Apple ID / Continuity setup:
- Local tooling:
  - Homebrew is installed at `/opt/homebrew/bin/brew`.
  - `class-dump` is not installed.
  - `brew install class-dump` was attempted on 2026-07-01, but Homebrew reported no available formula named `class-dump`.
  - Xcode's `otool` and `/usr/bin/strings` are available for fallback binary inspection.

## Track A: MobileBluetooth / BluetoothManager HID Peripheral

### Status

Closed for stock sideloaded apps. Both the session attach path and the
sessionless local-device path fail at the MobileBluetooth XPC boundary.
Direct IPSW filesystem extraction was also not useful because the APFS images
in the available IPSW are encrypted `.dmg.aea` files.

### Experiments

| Date | Experiment | Result | Next Step |
| --- | --- | --- | --- |
| 2026-07-01 | Created research scaffold | Repo docs and ignores are in place | Extract and inspect BluetoothManager.framework |
| 2026-07-01 | Checked for local iPhone IPSW in `~/Downloads` | No IPSW found | User downloads exact iPhone IPSW from ipsw.me |
| 2026-07-01 | Checked local macOS `BluetoothManager.framework` | Framework binary is a broken symlink / dyld-cache stub, not useful for Track A inspection | Use extracted iOS framework from IPSW |
| 2026-07-01 | Added Track A helper scripts | `scripts/track-a-extract-bt-framework.sh` and `scripts/track-a-inspect-bt-framework.sh` pass shell syntax checks | Run extraction after IPSW is downloaded |
| 2026-07-01 | Added iOS test app skeleton | Prototype files live in `prototypes/track-a-ios-test/` | Create Xcode project after candidate selectors/entitlements are identified |
| 2026-07-01 | Tested IPSW `/Users/laurazhang/Downloads/iPhone16,1_26.5.2_23F84_Restore.ipsw` | IPSW is 10 GB and uses encrypted `.dmg.aea` APFS images; plain `hdiutil` cannot mount them directly | Use Xcode DeviceSupport symbols first |
| 2026-07-01 | Read IPSW metadata only | Product `iPhone16,1`, version `26.5.2`, build `23F84`; OS image is `094-54509-108.dmg.aea`; restore APFS images are `094-54509-108.dmg.aea` and `094-54554-112.dmg.aea` | Avoid large `.aea` extraction unless a working decrypt/mount method is identified |
| 2026-07-01 | Searched Xcode DeviceSupport | Found `BluetoothManager.framework` symbols for `iPhone16,1 26.5 (23F77)` and `iPhone16,1 26.2.1 (23C71)` | Connect iPhone on `26.5.2 (23F84)` to Xcode if exact build symbols are needed |
| 2026-07-01 | Inspected Xcode DeviceSupport `BluetoothManager.framework` for `iPhone16,1 26.5 (23F77)` | String scan found `getBehaviorForHIDDevice`, `isAnyoneAdvertising`, `BluetoothAdvertisingStateChangedNotification`, and BTLocalDevice/BTDevice C API references; no `setHIDEnabled:` or HID peripheral advertising selector found | Track A looks weaker from BluetoothManager symbols; next check daemon entitlements or move toward Track B/D |
| 2026-07-01 | Inspected `MobileBluetooth.framework` symbols | Found exported C APIs including `BTSessionAttachWithQueue`, `BTLocalDeviceGetDefault`, `BTLocalDeviceGetAdvertisingStatus`, `BTLocalDeviceAdvertiseData`, `BTLocalDeviceRemoveData`, `BTDeviceSetHIDProperties`, and `BTDeviceGetHIDDeviceBehavior` | Probe MobileBluetooth from an on-device iPhone app before abandoning Track A |
| 2026-07-01 | Inspected `RemoteHID.framework` strings | Found `HIDRemoteDeviceAACPServer`, `HIDRemoteDeviceServer`, `HIDRTBufferDeviceInputReport`, `HIDRTBufferDeviceConnect`, `BTAccessoryManagerSendCustomMessage`, `com.apple.RemoteHID`, and `com.apple.hid.RemoteHID` | Useful for Track B if MobileBluetooth probe is blocked |
| 2026-07-01 | Updated Track A iOS prototype | Prototype now uses MobileBluetooth C APIs for attach/default/advertising-status probing; inferred `BTLocalDeviceAdvertiseData` call is present but not called automatically | Build/run on iPhone and capture console result codes |
| 2026-07-01 | Ran MobileBluetooth attach probe on iPhone | `BTSessionAttachWithQueue` returned `0`, then MobileBluetooth logged `Failed to attach to the Bluetooth daemon as the XPC connection is invalid`; callback reported `event: 0`, `result: 1`, `session: nil` | Treat stock-app MobileBluetooth access as blocked by private daemon entitlement/XPC boundary; move to Track B or Track D |
| 2026-07-01 | Classified MobileBluetooth callback `result: 1` with `strings` on Xcode DeviceSupport `MobileBluetooth.framework` | `strings` did not expose a full `BTResult` enum table or names such as `NotPermitted`, `InvalidParameter`, or `NotReady`; the only relevant session strings found were `MBFXPC LOG Signalling BT_SESSION_ATTACHED SUCCESS` and `MBFXPC LOG Signalling BT_SESSION_ATTACHED BT_ERROR XPC:%p` | Record result `1` as generic MobileBluetooth `BT_ERROR` from available strings; do not claim a more specific enum without another symbol/header source |
| 2026-07-01 | Checked direct MobileBluetooth C API signatures before bypass probe | Disassembly shows `BTLocalDeviceGetDefault` takes `(session, outLocalDevice)`, not zero arguments; `BTLocalDeviceAdvertiseData` takes `(localDevice, key, keyLen, value, valueLen)`, not `(localDevice, CFDictionaryRef, void*)` | Avoid old/no-arg signatures because they can crash or probe the wrong thing |
| 2026-07-01 | Added direct C API bypass probe to sibling Xcode app | App now calls `BTLocalDeviceGetDefault(nil, &device)` immediately after loading MobileBluetooth and only calls the 5-argument `BTLocalDeviceAdvertiseData` if a non-null local-device handle is returned; `xcodebuild` succeeds | Run the app on iPhone and capture `Direct BTLocalDeviceGetDefault(nil) result: ...` plus any direct advertise result |
| 2026-07-01 | Checked Xcode DeviceSupport for `BTServer` entitlements | `find ~/Library/Developer/Xcode/iOS\ DeviceSupport -name BTServer` returned no `BTServer` binary, so `codesign -d --entitlements` cannot be run from this source | Entitlement keys remain unknown from DeviceSupport; a decrypted/restored filesystem image or another source containing `BTServer` would be needed |
| 2026-07-01 | Ran direct sessionless MobileBluetooth bypass probe on iPhone | `Direct BTLocalDeviceGetDefault(nil) result: 1, device: nil`; normal attach still returned `0` followed by callback `event: 0, result: 1, session: nil` | Close Track A for non-jailbroken/dev-signed app path; move to public BLE HID peripheral experiment |

## Track BLE: CoreBluetooth HID Peripheral

### Status

Closed for stock sideloaded apps. Public `CBPeripheralManager` is available,
but iOS rejects adopted SIG HID/Battery/Device Information services when a
third-party app tries to publish them.

### Experiments

| Date | Experiment | Result | Next Step |
| --- | --- | --- | --- |
| 2026-07-01 | Reviewed updated agent context | New priority order is BLE GATT HID first, then Universal Control packet capture, then Track D demo work in parallel | Build a BLE HID peripheral iPhone app with HID service `1812`, report map `2A4B`, input report `2A4D`, battery service `180F`, and pair from iPad Bluetooth settings |
| 2026-07-01 | Added BLE HID peripheral probe to existing sibling Xcode app | App now uses public `CBPeripheralManager` to publish HID service `1812`, report map `2A4B`, input report `2A4D`, boot mouse report `2A33`, battery service `180F`, device information service `180A`, and advertises as `iPhone Mouse`; added `NSBluetoothAlwaysUsageDescription`; `xcodebuild` succeeds | Run app on iPhone, accept Bluetooth permission if prompted, confirm `BLE advertising started`, then check iPad Settings > Bluetooth for `iPhone Mouse` |
| 2026-07-01 | Ran BLE HID peripheral probe on iPhone | CoreBluetooth reached `poweredOn`, but `CBPeripheralManager.add` rejected HID, Battery, and Device Information services with `The specified UUID is not allowed for this operation.` | Treat stock iOS BLE HID peripheral as blocked for adopted SIG HID services; a custom vendor GATT service can still test BLE plumbing, but iPad will not recognize it as a system mouse |

## Track B: RemoteHID / Universal Control

### Status

Closed for stock sideloaded apps. The real Universal Control path is an
Ensemble/Rapport/AWDL stack that feeds a private UniversalHID virtual service
into BackBoard's pointer/HID routing layer, but every local/direct entry point
found is gated by Apple-private session, XPC, or entitlement checks.

### Experiments

| Date | Experiment | Result | Next Step |
| --- | --- | --- | --- |
| 2026-07-01 | Inspected iPhone/iPad `RemoteHID.framework` strings and symbols | Found exported Objective-C classes `HIDRemoteDeviceAACPServer`, `HIDRemoteDeviceServer`, `HIDRemoteDevice`, and `HIDRemoteEndpoint`; transport strings include `BT-AACP`; the framework imports MobileBluetooth APIs including `BTSessionAttachWithQueue`, `BTAccessoryManagerGetDefault`, `BTAccessoryManagerRegisterCustomMessageClient`, and `BTAccessoryManagerSendCustomMessage` | Run on-device RemoteHID probe; expect AACP activation to hit the same MobileBluetooth entitlement/XPC boundary |
| 2026-07-01 | Added RemoteHID runtime probe to sibling Xcode app | App now `dlopen`s `RemoteHID.framework`, checks class availability, instantiates `HIDRemoteDeviceServer` and `HIDRemoteDeviceAACPServer` via `initWithQueue:`, and calls `activate` on AACP server; `xcodebuild` succeeds | Run on iPhone and capture on-screen logs |
| 2026-07-01 | Ran RemoteHID runtime probe on iPhone | `RemoteHID.framework` loaded; `HIDRemoteDeviceServer` and `HIDRemoteDeviceAACPServer` were found and initialized; AACP `activate()` returned without an immediate crash or MobileBluetooth XPC error; state was empty and `timeSyncID` was `0` at initial log | Added delayed 2s/8s state snapshots; rerun and check whether AACP state changes asynchronously |
| 2026-07-01 | Reran RemoteHID probe with delayed snapshots | `HIDRemoteDeviceAACPServer` still reported `timeSyncID:0` and empty state after 2s and 8s | Treat RemoteHID AACP as loadable but not useful without an existing/private Bluetooth accessory peer; move toward Track D unless investigating system entitlements/daemons |
| 2026-07-01 | Inspected local macOS Universal Control stack | Found `/System/Library/CoreServices/UniversalControl.app/Contents/MacOS/UniversalControl`, bundle `com.apple.universalcontrol`, launch label `com.apple.ensemble`; strings include `CompanionLink`, `RapportStreamServer`, `P2PController`, `P2PBrowser`, `WiFiP2P`, `EnsembleHID`, `HIDVirtualService`, `PointerReport`, `KeyboardReport`, and `EventMessage` | Treat Universal Control as an Ensemble/Rapport/WiFiP2P stack, not the earlier RemoteHID AACP stack |
| 2026-07-01 | Checked DeviceSupport for iOS/iPadOS Universal Control symbols | iPad DeviceSupport includes `UniversalControl.framework/UniversalControl` and strings `com.apple.private.universalcontrol` / `com.apple.private.ensemble`; iPhone DeviceSupport search did not find `UniversalControl.framework` | Note likely platform-role split: iPad has UC framework, iPhone symbols found so far do not |
| 2026-07-01 | Inspected live Mac sockets/processes | `UniversalControl.app`, `rapportd`, and `sharingd` are running; `rapportd` listens on TCP `65223`, uses UDP `3722`, and has established IPv6 link-local peer connections on Apple peer interfaces | Capture both normal WiFi and AWDL/peer interfaces during a real Mac -> iPad UC session |
| 2026-07-01 | Added Track B packet-capture helper | `scripts/track-b-capture-universal-control.sh` captures `en0`, `awdl0`, and active `llw0` traffic into timestamped pcaps under `~/bt_research` | Run while moving pointer and typing through an active Mac -> iPad Universal Control session |
| 2026-07-01 | Captured real Mac -> iPad Universal Control session | Capture files: `/Users/laurazhang/bt_research/uc-session-20260701-163257.awdl0.pcap` and `.en0.pcap`; `awdl0` carried 11,021 packets / 1.8 MB while `en0` carried only 70 packets / 9.7 KB | Analyze AWDL TCP streams as the likely UC event transport |
| 2026-07-01 | Analyzed Track B capture | `en0` was mostly mDNS/Rapport discovery; it identified the iPad as `192.168.1.227` advertising `iPad._companion-link._tcp.local`; Mac advertises `_companion-link._tcp` on port `65223`; `awdl0` carried two IPv6 TCP streams between `fe80::a0ff:55ff:fe48:341d` and `fe80::2cc5:d2ff:fe04:2d9d`: control-ish `49880 <-> 52269` and heavy event-ish `49881 <-> 52270` | Focus reverse engineering on Rapport/CompanionLink AWDL stream rather than LAN TCP |
| 2026-07-01 | Checked AWDL payload shape | Heavy stream had 10,966 TCP packets and about 780 KB payload; dominant payload sizes were 122 bytes (3,739 packets), 93 bytes (2,865), 89 bytes (171), and 59 bytes (167); payloads are framed with a visible 4-byte prefix such as `08 00 00 59`, followed by opaque high-entropy bytes | Likely encrypted Rapport/CompanionLink frame stream; packet timing and sizes can identify event classes, but raw event injection will require joining Apple-authenticated Rapport/Ensemble session |
| 2026-07-01 | Added controlled input-source comparison helpers | `scripts/track-b-controlled-capture.sh` records phase timestamps while capturing `en0`/`awdl0`; `scripts/track-b-summarize-controlled.sh` bins AWDL TCP payload sizes by phase | Run one capture with Mac trackpad/mouse and one with the iPhone-as-Mac-mouse input source, then compare signatures |
| 2026-07-01 | Searched iPadOS DeviceSupport for a Universal Control receiver daemon | No standalone `universalcontrold`, `CDPMon`, or obvious UC daemon was present in the usual DeviceSupport symbol paths; iPad symbols do include `UniversalControl.framework`, while iPhone symbols found so far do not | Treat iPad UC as framework code hosted by system processes rather than a discoverable standalone daemon from DeviceSupport |
| 2026-07-01 | Inspected iPad `UniversalControl.framework` | Found `UniversalControl.UniversalControlManager`, `AgentXPCProxy`, `AgentXPCListener`, `UniversalControlXPCBasicInterface`, `UniversalControlXPCAdminInterface`, `com.apple.universalcontrol`, `com.apple.ensemble`, `com.apple.private.universalcontrol`, `com.apple.private.ensemble`, `missing entitlement`, and import of `xpc_copy_entitlement_for_token`; links `Foundation`, `IOKit`, private `HID.framework`, and `libswiftXPC` | There is a local XPC/control surface, but it appears to check private entitlements before accepting clients |
| 2026-07-01 | Inspected iPad `UniversalHID.framework` | Found `UniversalControlVirtualService`, `HIDVirtualServicePool`, `HIDVirtualService`, `PointerReport`, `KeyboardReport`, `AbsolutePointerReport`, `dispatchPointerEvents`, and service name `com.apple.universalcontrol.virtual-service` | This looks like the layer that turns UC events into a virtual HID event source |
| 2026-07-01 | Inspected BackBoard HID/pointer frameworks | `BackBoardHIDEventFoundation` exposes `SendHIDEvent`, `BKSendHIDEventToClientWithTaskPort`, delivery manager/observer services, and entitlement constants/strings including `com.apple.backboardd.pointerAutomation`, `com.apple.backboardd.pointerRepositioning`, `com.apple.backboardd.global-pointer-event-routing`, plus `cannot connect ... missing entitlement` | BackBoard is the final injection/routing layer, but normal apps should not be able to connect to these services without private entitlements |
| 2026-07-01 | Inspected iPad `Rapport.framework` for HID transport | Found `RPHIDSession`, `RPHIDTouchSession`, `RPHIDTouchEvent`, `RPHIDGCSession`, `sendTouchEvent:completion:`, `hidCommand:destinationID:completion:`, service tags `_hidC` / `_hidT`, `CompanionLink`, and `Process '%@' is not authorized to activate Rapport` | Best remaining on-device probe is whether `RPHIDTouchSession` activation from the test app returns a specific authorization error; expectation is denial by Rapport/private entitlement/auth policy |
| 2026-07-01 | Added Mac-intermediary Track B prototype | `prototypes/track-b-mac-relay` serves an iPhone Safari touchpad and uses a Swift helper to post public macOS `CGEvent` mouse/scroll/click events; compile-check passed with Swift module cache under `/tmp` | Run relay on Mac, grant Accessibility permission if prompted, move the Mac pointer onto iPad via Universal Control, then test whether iPhone-originated Mac events move the iPad pointer |
| 2026-07-01 | Added final Rapport HID touch probe to sibling Xcode app | App now `dlopen`s `Rapport.framework`, looks for `RPHIDTouchSession` and `RPHIDTouchEvent`, calls `activateWithCompletion:`, and logs the completion error/success; `xcodebuild` succeeds | Run app on iPhone and capture the `dlopen Rapport...`, class, `activateWithCompletion`, and completion log lines |
| 2026-07-01 | Ran final Rapport HID touch probe on iPhone | `RPHIDTouchSession` creation reached the activation call, but Rapport logged `Failed to get a valid XPC connection for session 0 sessionHandle:0`, then the private `activateWithCompletion:` call crashed with `EXC_BAD_ACCESS` before a completion callback | Close Track B for stock/dev-signed direct system-pointer injection; remaining viable path is Track D/app-scoped fallback or a Mac-side helper |

## Track AX: Accessibility / AssistiveTouch / Switch Control

### Status

Closed as a third-party system-pointer injection path. The Accessibility stack
does contain system-wide action, event, pointer, AssistiveTouch, and Switch
Control machinery, but the actionable surfaces are private server/client
protocols with explicit entitlement validation. The public UIKit
`UIAccessibility` surface remains app/accessibility-metadata scoped and does
not expose arbitrary system pointer movement or click injection.

### Experiments

| Date | Experiment | Result | Next Step |
| --- | --- | --- | --- |
| 2026-07-02 | Inventoried Accessibility frameworks in iPhone/iPad Xcode DeviceSupport | Found public `Accessibility.framework` plus private `AccessibilityUtilities`, `AccessibilityUIService`, `AccessibilityPhysicalInteraction`, `AccessibilityFocusEngine`, `AssistiveTouchUI`, `AccessoryAssistiveTouch`, `AXSpringBoardServerInstance`, and related frameworks | String/symbol scan for action-posting, AssistiveTouch, Switch Control, pointer, and entitlement surfaces |
| 2026-07-02 | Scanned `AccessibilityUtilities.framework` | Found `AXEventTapManager`, `sendHIDSystemEvent:repostCreatorHIDEvent:senderID:`, `AXAssistiveTouchServer`, `AXSwitchControlServer`, `AXBackBoardServer`, `AXSpringBoardServer`, `AXAssistiveTouchIconTypeDwellClick`, `AXAssistiveTouchIconTypeMousePrimaryClick`, drag XPC services such as `com.apple.assistivetouchd.drag.xpc`, and entitlement machinery including `_clientHasEntitlementWithPort:auditToken:message:completion:` and `Client ... does not have required entitlement for message` | Confirms the desired functionality exists, but behind AX server IPC entitlement gates rather than public app APIs |
| 2026-07-02 | Scanned `AccessibilityUIService.framework` | Found `AXUIServiceManager`, `AXUIServiceEntitlementChecker`, `com.apple.accessibility.AccessibilityUIServer`, and failure strings: `One of the following entitlements is required`, `The service must require entitlements`, and `Entitlements may be missing ... required: %@` | AX UI services are explicitly designed around service-specific entitlement checks; no generic third-party action injection path found |
| 2026-07-02 | Scanned `AXSpringBoardServerInstance.framework` | Found SpringBoard-side accessibility server identifiers and entitlement names including `com.apple.accessibility.AXSpringBoardServerAccess`, `com.apple.accessibility.BackBoard`, `com.apple.accessibility.physicalinteraction.client`, `com.apple.accessibility.automation.client`, `com.apple.assistivetouch.daemon`, and `com.apple.accessibility.api`; also found AssistiveTouch/Switch Control handling strings | System-level actions route through SpringBoard/BackBoard AX servers requiring Apple-private accessibility entitlements |
| 2026-07-02 | Scanned `AccessibilityPhysicalInteraction.framework` | Found `HIDVirtualEventService`, `IOHIDEventSystemClientDispatchEvent`, `performActionForSystemAction:`, `postEvent:systemEvent:`, pointer/cursor state, and `AXPISystemActionHelper`; it links private `HID.framework`, `BackBoardServices`, `PointerUIServices`, `SpringBoardServices`, and `AccessibilityUtilities` | This is the closest AX-side injection layer, but it is private framework code composed with BackBoard/HID services and not a public sideloadable-app surface |
| 2026-07-02 | Scanned `AssistiveTouchUI`, `AccessoryAssistiveTouch`, and `AssistiveTouch-iOS.feature` | Found AssistiveTouch UI/calibration/settings, accessory XPC provider `ACCAssistiveTouchProvider`, and CoreAccessories feature plugin calls such as `_AXSAssistiveTouchSetHardwareEnabled`; no coordinate-level third-party move/click API surfaced | Accessory AssistiveTouch is an Apple/CoreAccessories provider path, not an iPhone app presenting arbitrary pointer events |

## Track GC: GameController / AssistiveTouch Pointer

### Status

Closed as an iPhone-to-iPad presenting path. GameController is public and can
receive external controllers/mice on iPad; `GCVirtualController` can synthesize
controller input inside the current iPhone app. The public SDK does not expose
a peripheral/advertising role that makes the iPhone appear as a controller to
the iPad.

### Experiments

| Date | Experiment | Result | Next Step |
| --- | --- | --- | --- |
| 2026-07-02 | Inspected `GameController.framework` symbols on iPhone/iPad DeviceSupport | Found `GCVirtualController`, `GCSyntheticDeviceManager`, `IOHIDUserDevice`, `IOServicePublish`, `GCMouse`, `GameControllerPointer`, `com.apple.GameController.gamecontrollerd`, and private `GameControllerIO.framework` with `createVirtualHIDDeviceForBattery` / `isVirtualDevice` | Check public SDK headers to distinguish app-local virtual controller from device-presenting controller |
| 2026-07-02 | Read public `GCVirtualController.h` from the iPhoneOS SDK | Header defines app-local virtual controller creation, `connectWithReplyHandler:`, `controller`, `setValue:forButtonElement:`, and `setPosition:forDirectionPadElement:`; comments say hidden mode means the app draws its own UI and calls those setters to translate touch events into `GCController` events | `GCVirtualController` is useful for a game/app's own input, not for advertising the iPhone as an external controller to another iPad |
| 2026-07-02 | Searched public GameController headers for peripheral/advertising role | No public `advertise`, `peripheral`, or Bluetooth presenting API found; `GCSyntheticDeviceKeys.h` documents synthetic HID devices created by GameController for local discovery/filtering via `GCSyntheticDevice`, not remote presentation | Close GameController presenting path; it cannot bridge into AssistiveTouch on another iPad without a private/physical controller transport |

## Track VM: UTM / USB HID Gadget

### Status

Closed as not viable in the current architecture. No UTM/Linux guest exists in
this repo to test `configfs`, and the proposed path would require the iPad to
act as a USB device/gadget toward itself or another host. UTM virtualizes a
guest on the iPad and can pass host devices into the guest; it does not turn
the iPad into a USB HID gadget for iPadOS to consume as an external mouse.

### Experiments

| Date | Experiment | Result | Next Step |
| --- | --- | --- | --- |
| 2026-07-02 | Checked repo for UTM/Linux VM artifacts | No UTM, Linux, or VM files/scripts exist under the repo; Track D notes mention UTM as a later demo target only | Defer UTM setup to Track D; no current guest in which to run `modprobe libcomposite` or inspect `/sys/kernel/config/usb_gadget` |
| 2026-07-02 | Evaluated USB gadget hypothesis against setup | A Linux USB gadget presents a USB device to a separate USB host. A UTM guest on iPad would be behind iPadOS virtualization, not a physical USB device controller visible to iPadOS as an external HID mouse | Close as incompatible with UTM/iPad host-guest direction for sanctioned/no-jailbreak system pointer injection |

## Track D: In-App Fallback

### Status

Only remaining practical route. A no-dependency web prototype is available at
`prototypes/track-d-web`; it uses a Mac-hosted Node relay so iPhone Safari can
send trackpad packets to an iPad Safari receiver page.

### Experiments

| Date | Experiment | Result | Next Step |
| --- | --- | --- | --- |
| 2026-07-01 | Created Track D web prototype | Added Node HTTP/SSE relay plus iPad receiver and iPhone touchpad pages in `prototypes/track-d-web`; no npm dependencies required | Start server and open printed `/ipad` and `/iphone` URLs on the devices |

## Open Questions

- Should Track D be built as one Xcode workspace with two targets or as two
  separate projects?

## Closing Conclusion

As of 2026-07-02, no sanctioned/no-jailbreak path found allows a third-party
iPhone app to inject a system-wide pointer into stock iPadOS. The explored map
covers Bluetooth HID, CoreBluetooth BLE HID, RemoteHID/AACP, Universal Control
/ Rapport, Accessibility / AssistiveTouch / Switch Control, GameController,
and UTM-style VM HID gadget ideas. The common closure reason is consistent:
Apple's own processes have the required HID, AX, Rapport, BackBoard, and
Bluetooth capabilities, but third-party apps are excluded by private
entitlements, signing identity checks, daemon XPC/session gates, or absent
public presenting APIs. Track D's app-scoped/WebView-scoped design is therefore
the justified build direction.

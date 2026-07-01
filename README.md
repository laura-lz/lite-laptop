# lite-laptop

Research and prototype workspace for using an iPhone as a pointer input device
for an iPad.

The project follows the investigation plan in `agent.md`: first try system-wide
pointer delivery through Bluetooth HID peripheral behavior, then Universal
Control / RemoteHID impersonation, and fall back to an in-app iPad editor demo
when system-wide approaches are blocked.

## Goals

- Let an iPhone capture touch or motion input.
- Deliver that input to an iPad as pointer movement.
- Prefer system-wide iPad pointer events when possible.
- Ship a working one-app demo if system-wide injection is not feasible.

## Tracks

### Track A: BluetoothManager HID Peripheral

Investigate whether a sideloaded iPhone app can enable Bluetooth HID peripheral
behavior through private BluetoothManager APIs. This is the highest-payoff path
because the iPad would pair with the iPhone like a normal mouse.

### Track B: RemoteHID / Universal Control

Capture and inspect Universal Control traffic, then determine whether an iPhone
can announce, authenticate, and send pointer events as a valid peer.

### Track D: In-App Fallback

Build an iPhone input app and an iPad Monaco editor host. The iPhone sends
relative pointer packets over the local network, and the iPad app injects
synthetic events into its own WKWebView.

## Device Setup

- Mac running macOS 15 on Apple silicon
- iPhone for input capture and sideloaded test apps
- iPad for pointer target behavior
- All devices on the same local network and signed into the same Apple ID

## Project Structure

```text
.
├── agent.md
├── FINDINGS.md
├── README.md
├── .editorconfig
├── .gitattributes
└── .gitignore
```

## Workflow

1. Read `agent.md` before starting a track.
2. Record each experiment, command, result, and blocker in `FINDINGS.md`.
3. Stop a track when its kill condition is reached.
4. Keep prototype source in clearly named directories once implementation
   begins, for example `iphone-input/`, `ipad-receiver/`, or `research/`.

## Common Commands

The repo does not have a build system yet. Add exact commands here as soon as
the first Xcode project or research scripts land.

```sh
# Example future commands
xcodebuild -list
xcodebuild test -scheme <SchemeName> -destination 'platform=iOS Simulator,name=iPhone 16'
```

## Research Notes

- Do not commit IPSWs, mounted filesystem contents, packet captures, signing
  credentials, or private keys.
- Keep negative findings. Entitlement failures and unreachable APIs are useful
  project knowledge.
- Prefer small, reproducible experiments over broad rewrites.

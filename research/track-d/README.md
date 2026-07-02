# Track D: In-App Fallback

Track D is the reliable path: the iPhone controls an iPad app surface that we
own, instead of trying to inject system-wide iPad pointer events.

## Prototype

The first prototype is browser-based and has no npm dependencies:

- iPad opens `/ipad`, a local editor-like receiver page.
- iPhone opens `/iphone`, a touchpad sender page.
- The Mac runs a tiny Node server on the local network.
- The iPhone sends pointer packets to the server with `POST /event`.
- The iPad receives packets with server-sent events from `/events`.

This is not the final native iOS architecture, but it proves the input pipeline
quickly and works with Safari on both devices.

## Run

From the repo root:

```sh
npm --prefix prototypes/track-d-web start
```

The server prints LAN URLs. Open the `/ipad` URL on the iPad and the `/iphone`
URL on the iPhone.

## Current Packet Types

```json
{ "type": "move", "dx": 12, "dy": -4 }
{ "type": "click" }
{ "type": "scroll", "dx": 0, "dy": 10 }
```

## Next Native Step

Once the browser prototype feels good, port the same packet model into native
iOS targets:

- iPhone app: SwiftUI or UIKit trackpad surface using `Network.framework`.
- iPad app: WKWebView editor shell using `Network.framework`.
- Replace the Mac relay with direct peer discovery and local network transport.

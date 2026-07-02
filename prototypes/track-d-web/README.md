# Track D Web Prototype

No-dependency browser prototype for the fallback iPhone-to-iPad app path.

## Start

```sh
npm start
```

Then open:

- iPad: `http://<mac-lan-ip>:9000/ipad`
- iPhone: `http://<mac-lan-ip>:9000/iphone`

Both devices must be on the same Wi-Fi network as the Mac. iOS may ask for local
network access; allow it.

## Controls

- Drag on the iPhone page to move the receiver cursor.
- Tap `Click` to click at the receiver cursor.
- Use `Scroll Up` / `Scroll Down` to scroll the editor.
- Double-tap the touchpad area to click.

## Notes

This prototype intentionally avoids CDN Monaco and npm dependencies so it can
run immediately. The receiver uses a plain textarea plus synthetic mouse events.
The packet model is the part to preserve when moving to native iOS apps.

# Track B Mac Relay

This is a tiny local substitute for an iPhone-as-Mac-mouse app.

Architecture:

- iPhone Safari captures touch input.
- The Mac receives touch deltas over local HTTP.
- A small Swift helper posts public macOS `CGEvent` mouse events.
- If Universal Control is active, this tests whether macOS forwards those
  injected events to the iPad just like a physical Mac trackpad or mouse.

## Run

```bash
prototypes/track-b-mac-relay/run.sh
```

Open the printed URL on the iPhone.

macOS may require Accessibility permission for the terminal app running the
helper. If pointer movement does nothing, open:

System Settings -> Privacy & Security -> Accessibility

Then enable the terminal app you used to launch the relay and rerun the script.

## Quick Checks

From the Mac, open:

```text
http://localhost:8787/health
```

It should show `{"ok":true,...}`.

When you drag on the iPhone page, the Mac terminal should print occasional
`event ...` lines. If those lines appear but the pointer does not move, macOS is
almost certainly blocking event injection until Accessibility permission is
granted to the terminal app.

## Test

1. Start Universal Control between the Mac and iPad.
2. Move the Mac pointer across onto the iPad.
3. Use the iPhone page as the trackpad.
4. If the iPad pointer moves, Mac-mediated input works.

This does not solve direct iPhone -> iPad input. It only validates the
Mac-as-injector fallback path.

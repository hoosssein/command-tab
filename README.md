# Command Tab

A window switcher for macOS, like Alt-Tab on Windows.

- **⌘⇥**: go through all open windows, most recently used first. Release ⌘ to switch.
- **⌘\`**: go through the windows of the current app (or of the last app that has a window).
- While ⌘ is held: **Shift** goes back, **arrow keys** move, **W** closes the selected window, **Q** quits its app,
  **Esc** cancels.
- Two looks: a **list**, or **large tiles side by side** like the macOS app switcher.
- Each window can show its **app icon** or a **screenshot of the window** (needs the Screen Recording permission).
- Long window titles of the same app are shortened smartly: the shared start is hidden, so you see what differs.
- Shortcuts are configurable in Settings: change the keys, add new ones, pick "all windows" or "current app",
  and keep **Only open windows** on to skip apps that have no window.
- Liquid Glass on macOS 26. Follows light and dark mode and the accent color.

Spec and design: [`docs/kb/`](docs/kb/README.md). Requires macOS 14 or later. Universal (Apple silicon and Intel).

## Install

Download `CommandTab-<version>.zip` from the Releases page (or a CI run's artifacts) and move `Command Tab.app`
to Applications. Builds are not notarized yet, so macOS blocks the first launch. Run this once:

```bash
xattr -dr com.apple.quarantine "/Applications/Command Tab.app"
```

Or try to open the app once, then choose **Open Anyway** in System Settings → Privacy & Security.
(On macOS 15 and later, right-click → Open no longer skips this check.)

Then grant the Accessibility permission when asked (System Settings → Privacy & Security → Accessibility).
Window screenshots also need the Screen Recording permission (same place, **Screen & System Audio Recording**).

## Build

```bash
swift build
swift test
scripts/bundle.sh 0.1.1
```

See [`CLAUDE.md`](CLAUDE.md) for the project layout and conventions.

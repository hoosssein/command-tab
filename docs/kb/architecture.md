# Architecture

```
CGEvent tap ──► KeyMapping ──► KeyRouter (pure) ──► SwitcherController ──► SwitcherModel ──► SwitcherView (panel)
 (data)          (data)        (model)               (controller, UI)        (UI state)
                                                         │      ▲
                                    focus / close / quit │      │ windows + MRU order
                                                         ▼      │
                                                    WindowTracker ◄── NSWorkspace + AXObserver notifications
                                                     (data)      ──► WindowEnumerator (AX, background queue)
```

## Modules (SwiftPM targets)

| Target | Layer | Contents | Platform |
| --- | --- | --- | --- |
| `SwitcherCore` | model / domain | `SwitcherItem`, `MRUList`, `ListBuilder` (order, filters, first selection), `KeyRouter` (key state machine), `Selection`, `TitleShortener`, `AppConfig`, `ConfigStore`. Foundation only. | macOS and Linux |
| `SwitcherKit` | data | `EventTap`, `KeyMapping`, `NativeHotkeys`, `AccessibilityPermission`, AX helpers, `WindowEnumerator`, `WindowTracker` (MRU tracking, focus, close, quit), `PrivateAPI`. | macOS |
| `CommandTab` | UI (executable) | App entry, `SwitcherController`, `SwitcherModel`, `SwitcherPanel`, `SwitcherView`, status item, permission and settings windows, self-test. | macOS |
| `SwitcherCoreTests` | tests | Unit tests for `SwitcherCore`. | macOS and Linux |

## Key handling

1. The event tap (main run loop) gets every key down, key up and modifier change.
2. `KeyMapping` turns the `CGEvent` into a `KeyEvent` (key code, `Key`, modifiers, repeat). W and Q are read
   from the typed character, so they follow the keyboard layout.
3. `KeyRouter.handle` returns a `KeyDecision`: swallow or pass, plus commands (`open`, `move`, `confirm`, `cancel`,
   `closeWindow`, `quitApp`). It remembers which key downs it swallowed, so it also swallows their key ups.
   Modifier changes are never swallowed, so apps always see ⌘ and Shift go up.
4. The tap returns at once. The controller runs the commands on the next main-queue turn, so the tap never blocks
   (macOS turns off a slow tap; the tap turns itself back on when that happens).

## Window tracking

- `WindowTracker` keeps the last window snapshot, the window MRU list and the app MRU list (main actor).
- Snapshots are built by `WindowEnumerator` on a serial background queue (AX calls are IPC and can block).
  The AX messaging timeout is 0.25 s, so a hung app cannot stall the list.
- A refresh runs at start, 0.3 s after any focus, launch, quit, hide or window notification, and when the switcher
  opens. The switcher opens at once from the last snapshot; when the new snapshot lands, the rows update and the
  selection stays on the same window.
- MRU updates: app activation (then its focused window), AX focused/main window changed in the frontmost app,
  and every focus done by Command Tab.
- Windows closed or apps quit from the switcher leave the rows at once and stay out until the session ends.

## Window screenshots

- Only when **Picture** is **Window screenshot** (`AppConfig.preview`).
- `WindowCapture` (`Sources/SwitcherKit/WindowCapture.swift`, data layer) lists shareable windows once per
  capture with ScreenCaptureKit, then takes one screenshot per window with a single-window filter, front windows
  first, at most the picture size × the screen scale. It keeps the last image per window number.
- `SwitcherController` (`Sources/CommandTab/Switcher/SwitcherController.swift`, controller) shows the kept images
  when a session opens, starts a capture when the panel becomes visible (not on a quick ⌘⇥ that never shows it),
  captures new windows after a refresh, and cancels the capture when the session ends.
- Only real window ids are captured: not minimized windows, not windows of hidden apps, not the hash fallback ids.
- Images of windows that are gone are dropped when a session opens.

## Threads

- Main thread: event tap, AX observer callbacks, notifications, all UI and state. No AX calls that wait for
  another app: the event tap runs here, so a busy main thread delays every key press on the Mac.
- `app.commandtab.ax` serial queue: window enumeration, AX observer setup, focus, close.
- Swift concurrency (off the main actor): ScreenCaptureKit calls. Each image is handed to the main actor.

## Health check (every second)

- Permission lost → stop the tap, turn the native switcher back on, show the permission window.
- Permission granted and tap not running → start.
- Secure input on → native switcher on. Secure input off → native switcher off again.

## Logging

- Apple unified logging, subsystem `app.commandtab.CommandTab`, categories `app`, `keys`, `switcher`, `windows`
  (`Sources/CommandTab/Support/Log.swift`, `Sources/SwitcherKit/KitLog.swift`).
- Logged: launch, permission state, tap start and stop, native switcher on and off, session open (mode, row count),
  refresh counts and time. Never window titles or app names.
- Collect: `log show --last 30m --info --predicate 'subsystem == "app.commandtab.CommandTab"'`.

## UI smoke test

- `COMMANDTAB_SELFTEST=<report file>` runs `Sources/CommandTab/SelfTest.swift` with sample rows (real app icons,
  fake windows). It checks: the permission window when the permission is missing, the panel is visible, on screen
  and at least 300 × 100 pt, row count, a smart title starts with `…`, moves through the real `KeyRouter`
  (Tab, Shift, arrows), W removes a row, dark mode, Esc closes the panel, and Settings opens. Exit code 0 = pass.
- It then switches to the tiles layout with drawn sample screenshots (without saving the settings file) and checks:
  the panel is wider than tall and matches the computed size, the grid shape, the screenshot count, and that ↑ and ↓
  move one row of tiles.
- Steps run strictly in order: a late step waits for the one before it. Checks after a key run one main-queue
  turn later, after the key's commands.
- CI runs it after bundling, takes screenshots (light list, dark list, tiles), and uploads the report and screenshots.
  If the app crashes, CI prints the crashed thread from the crash report (`scripts/crash-summary.py`).
  The report lines are printed as they happen, so a crash still shows the last passed step.
- CI also starts a second copy and fails if it does not quit by itself.

# Command Tab

A window switcher for macOS, like Alt-Tab on Windows. ⌘⇥ goes through all windows in most-recently-used order;
⌘\` goes through the windows of one app. Swift, AppKit + SwiftUI, Liquid Glass on macOS 26.

## Source of truth

`docs/kb/` is the knowledge base. Read `docs/kb/README.md` first.
Code must match `docs/kb/product-spec.md` and `docs/kb/configuration.md`.
When you change behavior or a default, update the KB page in the same change.

## Layout

| Path | Layer | Notes |
| --- | --- | --- |
| `Sources/SwitcherCore/` | model / domain | Foundation only. Must build and test on Linux too. No AppKit, AX, Core Graphics or Darwin-only calls. |
| `Sources/SwitcherKit/` | data | Event tap, native hotkeys, AX window list, MRU tracking, focus/close/quit, private APIs. macOS only (`#if os(macOS)`). |
| `Sources/CommandTab/` | UI + controller | App entry, `SwitcherController`, panel, SwiftUI views, status item, permission and settings windows, self-test. |
| `Tests/SwitcherCoreTests/` | tests | XCTest. |
| `scripts/bundle.sh` | build | Wraps the release binary into `Command Tab.app` and zips it. |
| `scripts/crash-summary.py` | CI | Prints the crashed thread of a crash report when the UI smoke test crashes. |
| `.github/workflows/` | CI | `ci.yml` (every push), `release.yml` (tags `v*`). |

## Commands

```bash
swift build                      # debug build (macOS: all targets; Linux: SwitcherCore + tests only)
swift test                       # runs SwitcherCoreTests
scripts/bundle.sh 0.1.1          # creates build/Command Tab.app and build/CommandTab-0.1.1.zip (macOS only)
COMMANDTAB_SELFTEST=/tmp/selftest.txt "build/Command Tab.app/Contents/MacOS/CommandTab"   # UI smoke test (macOS)
log show --last 30m --info --predicate 'subsystem == "app.commandtab.CommandTab"'        # app logs
```

## Conventions

- Keep `SwitcherCore` pure and deterministic. Put every rule you can test there (key handling, order, selection,
  titles), and keep `SwitcherKit` and the UI thin.
- The event tap callback must return fast. Never do AX calls or UI work inside it; queue the commands.
- AX calls are IPC and can block: run them on the `app.commandtab.ax` queue, never in the tap callback.
- Private APIs go only in `Sources/SwitcherKit/PrivateAPI.swift`, looked up with `dlsym`, and every caller has a fallback.
- Apps with no open window are never listed.
- Never log window titles, app names or other personal data. Mark values `privacy: .public` only when they hold none.
- Write user-facing text in short, plain sentences.

## Pitfalls

- The native ⌘⇥ is turned off while the app runs. Every exit path must turn it back on (`NativeHotkeys.restore()`):
  normal quit, signals, lost permission. Do not add an exit path that skips it.
- Modifier changes (`flagsChanged`) must never be swallowed, or apps think ⌘ is still held.
- Swallow the key up of every key down you swallowed, and nothing else.
- macOS turns off an event tap that is too slow (`tapDisabledByTimeout`); the tap must turn itself back on.
- Under secure input the tap sees no keys; the native switcher is turned back on until it ends.
- AX `kAXWindowsAttribute` lists only windows on the current Space (plus minimized ones).
- Ad-hoc signing changes the code hash on every build, so macOS may drop the Accessibility permission after an update.
- There is no Xcode project. Do not add one; use SwiftPM.
- A panel that is 0 × 0 looks like "nothing happens". The switcher panel size is computed from the row count, not
  from SwiftUI's fitting size. CI's UI smoke test checks the size.
- CI is the only macOS compiler for cloud sessions: push and read the `macos` job log for build errors.
- In SwiftUI `ForEach` content, never index into a model array or build a range from its old count: SwiftUI can run
  the content of a removed item after the array shrank, which traps. Build value items first (see `TileLine`).

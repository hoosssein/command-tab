# Stack

| Layer | Choice | Why |
| --- | --- | --- |
| Language | Swift 6 toolchain | Needs direct calls to Accessibility (AX), Core Graphics events and the window server. |
| Concurrency | `SwitcherCore` in Swift 6 language mode (strict). `SwitcherKit` and `CommandTab` in Swift 5 mode with complete concurrency checking as warnings. | Same as mac-stats: AppKit and C callbacks are easier to check on a Mac first. |
| Global keys | `CGEvent` tap at session level (`.cgSessionEventTap`, `.headInsertEventTap`, `.defaultTap`) | The only way to see ⌘ release, Shift and arrows while ⌘ is held, and to swallow keys. |
| Native ⌘⇥ and ⌘\` | Turned off with `CGSSetSymbolicHotKeyEnabled` (private, ids 1, 2, 6) | Otherwise macOS shows its own app switcher. Turned back on at quit, on signals, on lost permission and during secure input. |
| Window list | Accessibility API (`AXUIElement`, `kAXWindowsAttribute`) | Gives titles, minimized state, close button. Needs only the Accessibility permission (no Screen Recording). |
| Window ids | `_AXUIElementGetWindow` (private) | Maps an AX window to its `CGWindowID`, so MRU order and the on-screen stack can be matched. |
| Start order | `CGWindowListCopyWindowInfo` (on screen, front to back) | Seeds the MRU order at launch. Window numbers and owners need no Screen Recording. |
| MRU tracking | `NSWorkspace` activation notifications + `AXObserver` (focused window changed, main window changed, window created, minimized) | Updates the order the moment focus changes. |
| Focusing a window | `_SLPSSetFrontProcessWithOptions` + key-window event records (private, SkyLight), then `kAXRaiseAction` | Brings exactly that window to front, also from a background app under macOS 14 cooperative activation. Falls back to `NSRunningApplication.activate`. |
| Close / quit | `kAXCloseButtonAttribute` + `kAXPressAction`; `NSRunningApplication.terminate()` | Same as clicking the red button or choosing Quit, so apps can ask to save. |
| Switcher UI | Borderless non-activating `NSPanel` + SwiftUI (`NSHostingView`) | The panel never takes focus from the current app. |
| Liquid Glass | SwiftUI `glassEffect` on macOS 26, inside `#if compiler(>=6.2)` and `if #available(macOS 26, *)`. Fallback: `NSVisualEffectView`. | One binary runs on macOS 14 to 26. Building with Xcode 26 also gives the system controls the new look. |
| Theme | System appearance and accent color, no custom colors | Follows light and dark mode automatically. |
| UI state | Observation (`@Observable`) on the main actor | Views redraw only when what they read changes. |
| Settings | SwiftUI in an `NSWindow` + one `Codable` config (`AppConfig`) | One JSON file. |
| Open at login | `SMAppService.mainApp` | Built in since macOS 13. |
| Minimum macOS | 14 Sonoma | Observation; same baseline as mac-stats. |
| Build | Swift Package Manager; `scripts/bundle.sh` wraps the binary into `Command Tab.app` (universal) | No Xcode project; same build on CI and locally. |
| Tests | XCTest for `SwitcherCore` (macOS and Linux) | Key handling, ordering, selection, smart titles, config. |
| UI smoke test | `COMMANDTAB_SELFTEST=<file>` mode in the app | Opens the real panel with sample rows on CI and checks it is visible. |
| CI | GitHub Actions: `ubuntu-latest` (core tests) and `macos-26` with Xcode 26 (build, test, bundle, smoke test) | Same as mac-stats, on the runner that has the macOS 26 SDK for Liquid Glass. |

## Private APIs

All are looked up at run time with `dlsym` (`Sources/SwitcherKit/PrivateAPI.swift`, data layer).
If one is missing on a future macOS, only its feature stops:

| Function | If missing |
| --- | --- |
| `CGSSetSymbolicHotKeyEnabled` | The native switcher stays on and opens together with Command Tab. |
| `_AXUIElementGetWindow` | Window ids fall back to a hash; MRU still works, the start order is less exact. |
| `GetProcessForPID`, `_SLPSSetFrontProcessWithOptions`, `SLPSPostEventRecordTo` | Focus falls back to `activate` + raise; another window of the same app may get focus. |
| `IsSecureEventInputEnabled` | The secure input check is skipped. |

Private APIs rule out the Mac App Store. The app is not sandboxed.

## Known limits of 0.1.0

- **Spaces**: only windows on the current Space and minimized windows are listed. Full-screen windows on other
  Spaces are not. (Needs more private window server calls; planned.)
- **Signing**: ad-hoc signed, not notarized. First launch: right-click → Open, or
  `xattr -dr com.apple.quarantine "/Applications/Command Tab.app"`. macOS may ask for the Accessibility permission
  again after each update.
- **No thumbnails**: rows show icon and title only, so no Screen Recording permission is needed.
- **No app icon** for the bundle yet (generic icon).

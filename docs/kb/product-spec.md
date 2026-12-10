# Product spec (0.1.1)

Command Tab is a window switcher for macOS, like Alt-Tab on Windows.
It lists **windows**, not apps. An app with no open window is never in the list.

## 1. Shortcuts

There are two shortcuts by default. Both can be changed, turned off or removed, and new ones can be added
in Settings (see [configuration.md](configuration.md), "Shortcuts"). Each shortcut has:
the keys to hold (any mix of ⌃ ⌥ ⌘), the key to press, what it shows (all windows, or the windows of the current
app), and its filters. **Only open windows** is on by default, so apps with no open window are not in the loop.

| Default shortcut | Shows |
| --- | --- |
| ⌘⇥ "All windows" | All open windows, most recently used first. |
| ⌘\` "Windows of the current app" | The open windows of the current app. |

The table below uses the defaults. For another shortcut, read "⌘" as its held keys and "⇥" as its key.
The switcher stays open while the held keys stay down. Releasing one of them ends the session.

| Keys | When the switcher is closed | When the switcher is open |
| --- | --- | --- |
| ⌘⇥ | Opens the **window list**. Selects the next window (see section 3). | Moves to the next window. |
| ⌘\` (key above Tab) | Opens the **app list**. Selects the next window of the app. | Moves to the next window. |
| The shortcut's own key | Opens its list. | Moves to the next window. Tab and \` also move. |
| ⌘⇧ (press Shift) | Nothing. The key goes to the app as usual. | Moves one step back. |
| ⌘⇧⇥ or ⌘⇧\` | Nothing. | Moves one step back (Shift reverses the direction). |
| ⌘ + ← | Nothing (passes to the app). | Moves one step back. |
| ⌘ + → | Nothing (passes to the app). | Moves one step forward. |
| ⌘ + ↑ or ↓ | Nothing (passes to the app). | List: one step back or forward. Tiles: one row of tiles up or down (see section 4). |
| ⌘W | Normal ⌘W in the app. | Closes the selected window. The list stays open. |
| ⌘Q | Normal ⌘Q in the app. | Quits the app of the selected window. Its windows leave the list. The list stays open. |
| Esc (⌘ still held) | Nothing. | Closes the switcher. Focus does not change. |
| Return (⌘ still held) | Nothing. | Focuses the selected window and closes the switcher. |
| Release ⌘ | Nothing. | Focuses the selected window and closes the switcher. |
| Click a row | – | Focuses that window and closes the switcher. |

- Moving wraps around: next after the last row is the first row, and back from the first row is the last row.
- Click a tile works like clicking a row.
- Holding Tab repeats the move. Holding W or Q does not repeat the close or the quit.
- Any other key pressed while the switcher is open does nothing. It does not reach the app.
- While Command Tab runs, the native shortcuts that use the same keys as an active shortcut are turned off:
  the native switcher (⌘⇥, ⌘⇧⇥) when a shortcut uses ⌘⇥, and native ⌘\` when a shortcut uses ⌘\`.
  They are turned back on when Command Tab quits, when the shortcut changes, and when the Accessibility
  permission is missing.
- A shortcut cannot hold Shift (Shift moves back), and cannot use Esc, Return, the arrow keys, W or Q
  (they act inside the switcher). Settings shows a warning, and the shortcut does nothing.
- When two enabled shortcuts use the same keys, the first one in the list wins. Settings shows a warning on the other.
- On keyboards with an ISO layout, the key above Tab can report a different key code. Both key codes count as "the key
  above Tab".

## 2. Which windows are listed

The filters are set per shortcut.

- Normal windows (standard windows and dialogs) of normal apps (apps with a Dock icon).
- Minimized windows (**Include minimized windows**, default on). They are listed after the other windows
  that were never focused.
- Windows of hidden apps (**Include hidden apps**, default on).
- Apps with no open window: **not listed** while **Only open windows** is on (the default). When a shortcut that
  shows all windows turns it off, these apps are listed after all windows, with "No open windows" on the second
  line. ⌘W does nothing on them; ⌘Q quits them. Shortcuts that show the current app's windows never list them.
- Never listed: panels, palettes, tooltips, windows smaller than 40 × 40 points, and Command Tab itself.
- Only windows on the current Space are listed (plus minimized ones). See [stack.md](stack.md), "Known limits".

## 3. Order and the first selection

**Window list (⌘⇥)**
- Windows are in MRU order: the window that had focus most recently is first.
- Windows that never had focus since Command Tab started come after the others. Among them: visible windows in
  their on-screen stacking order (front first), then by the app's last use, then minimized windows.
- At launch, the MRU order starts from the current on-screen stacking order.
- The first selection is the **second** row when the first row is the focused window of the frontmost app.
  Otherwise (for example, the frontmost app has no window) it is the first row.
  So a quick ⌘⇥ goes back to the previous window, like Alt-Tab.

**App list (⌘\`)**
- The app is the frontmost app, if it has at least one listed window.
- If the frontmost app has no listed window, the app is the most recently used app that has one.
- If no app has a window, nothing opens.
- The windows are in MRU order. The first selection follows the same rule as the window list.

## 4. The switcher panel

- Appears in the middle of the screen that has the mouse pointer.
- Appears after a short delay (setting **Show the list after**, default 100 ms). If ⌘ is released before that,
  the switch happens without showing the panel. This avoids a flash on a quick ⌘⇥.
- Two settings change its look (see [configuration.md](configuration.md), "General"): **Layout** and **Picture**.
- A window with an empty title shows the app name as its title.
- The selected item has the system accent color as its background and white text.
- The panel does not take focus from the current app.
- When items are removed (⌘W, ⌘Q), the selection stays at the same position, so the next window is selected.

**Layout: List** (default)
- One row per window, top to bottom, 620 pt wide:
  - the picture (app icon 32 pt, or a 72 × 45 pt screenshot),
  - the window title on the first line (smart title, section 5),
  - the app name on the second line, plus "Minimized" or "Hidden" when that applies.
- At most 10 rows are visible (setting **Rows visible**). The list scrolls to keep the selected row visible.

**Layout: Large tiles, side by side**
- Like the macOS app switcher: one tile per window, side by side, in the order of the list.
- A tile has a large picture (app icon 96 pt, or a 208 × 130 pt screenshot) and the smart title under it.
- Minimized windows and windows of hidden apps have a fainter picture.
- When the tiles do not fit in 90% of the screen width, they wrap into more rows. Rows are balanced: 9 tiles
  with room for 8 give 5 + 4. The tiles fill the rows from the top left.
- When the rows do not fit in 90% of the screen height, the tiles scroll to keep the selected one visible.
- ↑ and ↓ move one row up or down and keep the column. They wrap from the last row to the first row.
  If the row below is shorter, they go to its last tile. With only one row, they move one tile, like ← and →.

**Picture: App icon** (default)
- The app's icon.

**Picture: Window screenshot**
- A screenshot of the window, with the app icon on its corner. It needs the Screen Recording permission
  (section 11).
- The app icon is shown in the same space when there is no screenshot: no permission, a minimized window,
  a window of a hidden app, or a screenshot that is not ready yet.
- Screenshots are taken only while the panel is visible, front windows first. Each one appears when it is
  ready. The last screenshot of each window is kept in memory, so the next session shows it at once and then
  replaces it with a new one.

## 5. Smart titles

Windows of the same app often share the start of their title, for example:
`GitHub – hoosssein/command-tab – Pull request 12` and `GitHub – hoosssein/command-tab – Issues`.

- If the full title fits in the row, it is shown as is.
- If it does not fit, the part it shares with the most similar title **of the same app** is cut from the start, and
  `…` is shown in its place: `…Pull request 12` and `…Issues`.
- The cut is made only at a word boundary (a space or punctuation such as `-`, `–`, `—`, `|`, `:`, `/`, `·`, `.`).
  A shared start shorter than 4 characters is not cut.
- If the rest still does not fit, a shared end is also cut (for example ` — Google Chrome`) and `…` is shown at
  the end. A shared end is cut only at a space, so a file extension such as `.swift` stays with its name.
- Titles of different apps are never compared. Two identical titles are shown as they are.
- What is left is cut at the end with `…` if it is still too long.

## 6. Look and theme

- macOS 26 and later: the panel uses Liquid Glass (`glassEffect`).
- macOS 14 and 15: the panel uses the system blur material.
- Light and dark mode follow the system automatically. The selection follows the system accent color.

## 7. Menu bar icon

- An icon in the menu bar (setting **Show icon in menu bar**, default on) with a menu:
  **Settings…**, **Grant Accessibility permission…** (only when it is missing), **Quit Command Tab**.
- When the icon is hidden, open the app again (Finder, Spotlight or Launchpad) to show Settings.

## 8. Accessibility permission

- Command Tab needs the Accessibility permission to read keys and windows.
- At launch without it, a window explains why and has two buttons: **Open System Settings** and **Quit**.
  The app checks every second. When the permission is granted, the window closes and the switcher starts.
- If the permission is removed while the app runs, the switcher stops and the native switcher is turned back on.
- Builds are ad-hoc signed, so macOS may forget the permission after an update. Then remove Command Tab from
  the Accessibility list and add it again.

## 9. Secure input

When an app turns on secure input (for example a password field), macOS does not give keys to other apps.
Command Tab cannot see ⌘⇥ then, so it turns the native switcher back on until secure input ends.

## 10. Single instance

Only one Command Tab runs at a time. A second launch asks the running one to show Settings and quits.

## 11. Screen Recording permission

- Needed only when **Picture** is **Window screenshot**. Nothing else uses it.
- When that setting is chosen and the permission is missing, macOS asks for it (the first time only).
  Settings shows the state and an **Open System Settings** button.
- Without it, the switcher works as usual and shows app icons.
- macOS may ask from time to time whether Command Tab can still record the screen. macOS may also ask you to
  quit and reopen Command Tab after you turn it on.
- Builds are ad-hoc signed, so macOS may forget this permission after an update, like the Accessibility one.

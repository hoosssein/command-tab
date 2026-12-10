# Configuration

All settings are in one JSON file: `~/Library/Application Support/Command Tab/config.json`.
The Settings window writes it on every change. A missing key uses its default, so old files keep working.
The model is `AppConfig` and `ShortcutConfig` in `Sources/SwitcherCore/Config/AppConfig.swift` (model layer).

## General

| Key | Settings label | Allowed values | Default |
| --- | --- | --- | --- |
| `showDelayMs` | Show the list after | 0 to 1000 (ms). The UI offers Immediately, 0.1, 0.2, 0.3 and 0.5 s. | `100` |
| `maxVisibleRows` | Rows visible (shown for the List layout) | 4 to 20 | `10` |
| `showMenuBarIcon` | Show icon in menu bar | `true`, `false` | `true` |
| `layout` | Layout | `"list"` (List), `"horizontal"` (Large tiles, side by side) | `"list"` |
| `preview` | Picture | `"appIcon"` (App icon), `"screenshot"` (Window screenshot; needs Screen Recording) | `"appIcon"` |
| `shortcuts` | Shortcuts | A list, see below. At least one in the UI. | ⌘⇥ and ⌘\` (below) |

Not in the file: **Open at login** uses `SMAppService.mainApp`; macOS stores it.

Settings groups **Layout**, **Picture** and **Rows visible** under **Look**. An unknown `layout` or `preview` value
(for example from a newer version) uses the default. See [product-spec.md](product-spec.md) section 4.

## Shortcuts

Each entry of `shortcuts`:

| Key | Settings label | Allowed values | Default |
| --- | --- | --- | --- |
| `id` | – | Any unique text | A new UUID |
| `name` | (name field) | Text | "New shortcut" |
| `enabled` | (switch) | `true`, `false` | `true` |
| `modifiers` | Hold | Any of `"control"`, `"option"`, `"command"` (at least one). `"shift"` is not allowed. | `["option"]` for a new one |
| `keyCode` | and press | A macOS virtual key code (`kVK_*`). Not Esc, Return, Enter, arrows, W or Q. | `48` (Tab) |
| `keyLabel` | (key button) | How the key is shown, set by the recorder | `"Tab"` |
| `mode` | Shows | `"allWindows"` (All windows), `"appWindows"` (Windows of the current app) | `"allWindows"` |
| `onlyOpenWindows` | Only open windows (skip apps that have no window) | `true`, `false`. Only used by `allWindows`. | `true` |
| `includeMinimized` | Include minimized windows | `true`, `false` | `true` |
| `includeHiddenApps` | Include hidden apps | `true`, `false` | `true` |

The key recorder: click the key button and press a key. Hold ⌃, ⌥ or ⌘ while pressing to set **Hold** too.
Esc cancels. While recording, the switcher ignores all keys.

## Default file

```json
{
  "layout" : "list",
  "maxVisibleRows" : 10,
  "preview" : "appIcon",
  "shortcuts" : [
    {
      "enabled" : true,
      "id" : "all-windows",
      "includeHiddenApps" : true,
      "includeMinimized" : true,
      "keyCode" : 48,
      "keyLabel" : "Tab",
      "mode" : "allWindows",
      "modifiers" : [ "command" ],
      "name" : "All windows",
      "onlyOpenWindows" : true
    },
    {
      "enabled" : true,
      "id" : "app-windows",
      "includeHiddenApps" : true,
      "includeMinimized" : true,
      "keyCode" : 50,
      "keyLabel" : "`",
      "mode" : "appWindows",
      "modifiers" : [ "command" ],
      "name" : "Windows of the current app",
      "onlyOpenWindows" : true
    }
  ],
  "showDelayMs" : 100,
  "showMenuBarIcon" : true
}
```

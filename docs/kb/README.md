# Command Tab knowledge base

This folder is the source of truth for what Command Tab does and how it is built.
Code must match it. When behavior changes, update the matching page in the same change.

| Page | What it holds |
| --- | --- |
| [product-spec.md](product-spec.md) | Features and exact behavior: shortcuts, the list, ordering, smart titles, close and quit, look, menu bar, permission. |
| [configuration.md](configuration.md) | Every setting, its allowed values and its default. |
| [architecture.md](architecture.md) | Modules, data flow, key handling, window tracking, threads, logging, UI smoke test. |
| [stack.md](stack.md) | Technology choices and why. Private APIs used. Known limits of 0.1.0. |

## Glossary

- **Switcher**: the panel in the middle of the screen that lists windows while ⌘ is held.
- **Session**: from the ⌘⇥ (or ⌘\`) press that opens the switcher until ⌘ is released, Esc is pressed or a row is clicked.
- **Window list** (⌘⇥): all open windows of all apps, most recently used first.
- **App list** (⌘\`): the open windows of one app, most recently used first.
- **MRU**: most recently used. A window moves to the front of the MRU order when it gets focus.
- **Native switcher**: the macOS app switcher (⌘⇥) and "Move focus to next window" (⌘\`). Command Tab turns them off while it runs.

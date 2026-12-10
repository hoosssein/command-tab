#if os(macOS)
import os

/// Data layer: logging for SwitcherKit. Same subsystem as the app (docs/kb/architecture.md, "Logging").
/// Never log window titles or app names.
enum KitLog {
    static let subsystem = "app.commandtab.CommandTab"
    static let keys = Logger(subsystem: subsystem, category: "keys")
    static let windows = Logger(subsystem: subsystem, category: "windows")
}
#endif

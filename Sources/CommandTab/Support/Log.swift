import Foundation
import os

/// UI layer: app logging through Apple's unified logging system.
/// Collect the last 30 minutes with:
///   log show --last 30m --info --predicate 'subsystem == "app.commandtab.CommandTab"'
/// Log lines contain only app internals (counts, modes, sizes), never window titles or app names.
enum Log {
    static let subsystem = "app.commandtab.CommandTab"
    static let app = Logger(subsystem: subsystem, category: "app")
    static let switcher = Logger(subsystem: subsystem, category: "switcher")
}

extension CGRect {
    /// Short text for logs: "x,y wxh".
    var logText: String { "\(Int(minX)),\(Int(minY)) \(Int(width))x\(Int(height))" }
}

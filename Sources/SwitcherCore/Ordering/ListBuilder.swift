import Foundation

/// Model layer: which list a shortcut shows.
public enum SwitcherMode: String, Codable, Sendable, Equatable, CaseIterable {
    /// All windows of all apps (default ⌘⇥).
    case allWindows
    /// The windows of one app (default ⌘`).
    case appWindows
}

/// Model layer: filters of one shortcut (docs/kb/configuration.md).
public struct ListOptions: Sendable, Equatable {
    /// True: apps with no open window are never listed. False: they are listed after all windows.
    public var onlyOpenWindows: Bool
    public var includeMinimized: Bool
    public var includeHiddenApps: Bool

    public init(onlyOpenWindows: Bool = true, includeMinimized: Bool = true, includeHiddenApps: Bool = true) {
        self.onlyOpenWindows = onlyOpenWindows
        self.includeMinimized = includeMinimized
        self.includeHiddenApps = includeHiddenApps
    }
}

/// Model layer: builds the switcher rows from the window snapshot and the MRU lists
/// (docs/kb/product-spec.md sections 2 and 3).
public enum ListBuilder {
    /// All listed windows, most recently used first. When `onlyOpenWindows` is off, `apps` (one entry per
    /// running app, see `SwitcherItem.appEntry`) adds the apps that have no listed window, after the windows.
    public static func allWindows(windows: [SwitcherItem], apps: [SwitcherItem] = [], windowMRU: MRUList<ItemID>,
                                  appMRU: MRUList<Int32>, options: ListOptions) -> [SwitcherItem] {
        var result = sorted(filtered(windows.filter(\.hasWindow), options), windowMRU: windowMRU, appMRU: appMRU)
        if !options.onlyOpenWindows {
            let withWindows = Set(result.map(\.pid))
            var seen = Set<Int32>()
            let windowless = filtered(apps.filter { !$0.hasWindow }, options)
                .filter { !withWindows.contains($0.pid) && seen.insert($0.pid).inserted }
            result += sorted(windowless, windowMRU: windowMRU, appMRU: appMRU)
        }
        return result
    }

    /// The app whose windows an app-scoped shortcut lists: the frontmost app if it has a listed window,
    /// otherwise the most recently used app that has one. Nil when no app has a window.
    public static func targetApp(windows: [SwitcherItem], frontmostPID: Int32?, windowMRU: MRUList<ItemID>,
                                 appMRU: MRUList<Int32>, options: ListOptions) -> Int32? {
        let listed = filtered(windows.filter(\.hasWindow), options)
        let pids = Set(listed.map(\.pid))
        if let frontmostPID, pids.contains(frontmostPID) { return frontmostPID }
        if let pid = appMRU.keys.first(where: { pids.contains($0) }) { return pid }
        return sorted(listed, windowMRU: windowMRU, appMRU: appMRU).first?.pid
    }

    /// The windows of `targetApp`, most recently used first. Apps with no window are never listed here.
    public static func appWindows(windows: [SwitcherItem], frontmostPID: Int32?, windowMRU: MRUList<ItemID>,
                                  appMRU: MRUList<Int32>, options: ListOptions) -> [SwitcherItem] {
        guard let pid = targetApp(windows: windows, frontmostPID: frontmostPID, windowMRU: windowMRU,
                                  appMRU: appMRU, options: options) else { return [] }
        let own = filtered(windows.filter(\.hasWindow), options).filter { $0.pid == pid }
        return sorted(own, windowMRU: windowMRU, appMRU: appMRU)
    }

    /// The row selected when the switcher opens: the second row when the first row is the current window
    /// of the frontmost app (so a quick ⌘⇥ goes back to the previous window), else the first row.
    public static func initialSelection(items: [SwitcherItem], frontmostPID: Int32?) -> Int {
        guard items.count > 1, let first = items.first, let frontmostPID else { return 0 }
        let firstIsCurrent = first.hasWindow && first.pid == frontmostPID && !first.isMinimized && !first.isAppHidden
        return firstIsCurrent ? 1 : 0
    }

    static func filtered(_ items: [SwitcherItem], _ options: ListOptions) -> [SwitcherItem] {
        items.filter { item in
            (options.includeMinimized || !item.isMinimized) && (options.includeHiddenApps || !item.isAppHidden)
        }
    }

    /// Known windows by MRU rank. Unknown windows after them: not minimized first, then on-screen stack order,
    /// then the app's MRU rank, then the input order.
    static func sorted(_ items: [SwitcherItem], windowMRU: MRUList<ItemID>, appMRU: MRUList<Int32>) -> [SwitcherItem] {
        let windowRanks = windowMRU.ranks
        let appRanks = appMRU.ranks
        return items.enumerated().map { index, item in
            (key: (item.hasWindow ? windowRanks[item.id] ?? Int.max : Int.max,
                   item.isMinimized ? 1 : 0,
                   item.stackOrder ?? Int.max,
                   appRanks[item.pid] ?? Int.max,
                   index),
             item: item)
        }
        .sorted { $0.key < $1.key }
        .map(\.item)
    }
}

import Foundation

/// Model layer: identifies one row: the owning process and its window number (a `CGWindowID` on macOS).
/// Window number 0 means the row is an app with no open window (only listed when a shortcut turns
/// "Only open windows" off).
public struct ItemID: Hashable, Sendable, CustomStringConvertible {
    public let pid: Int32
    public let window: UInt32

    public init(pid: Int32, window: UInt32) {
        self.pid = pid
        self.window = window
    }

    /// The row for an app that has no open window.
    public static func app(_ pid: Int32) -> ItemID { ItemID(pid: pid, window: 0) }

    public var isAppEntry: Bool { window == 0 }

    public var description: String { "\(pid)/\(window)" }
}

/// Model layer: one row the switcher can list: a window, or an app with no open window.
public struct SwitcherItem: Hashable, Sendable, Identifiable {
    public let id: ItemID
    public var appName: String
    public var bundleID: String?
    /// The window title. Can be empty.
    public var title: String
    public var isMinimized: Bool
    public var isAppHidden: Bool
    /// Position in the on-screen stack, front to back (0 = front). Nil when the window is not on screen.
    public var stackOrder: Int?

    public init(id: ItemID, appName: String, bundleID: String? = nil, title: String,
                isMinimized: Bool = false, isAppHidden: Bool = false, stackOrder: Int? = nil) {
        self.id = id
        self.appName = appName
        self.bundleID = bundleID
        self.title = title
        self.isMinimized = isMinimized
        self.isAppHidden = isAppHidden
        self.stackOrder = stackOrder
    }

    public var pid: Int32 { id.pid }
    public var hasWindow: Bool { !id.isAppEntry }

    /// The row for an app that has no open window.
    public static func appEntry(pid: Int32, appName: String, bundleID: String?, isHidden: Bool) -> SwitcherItem {
        SwitcherItem(id: .app(pid), appName: appName, bundleID: bundleID, title: "", isAppHidden: isHidden)
    }
}

#if os(macOS)
import AppKit
import ApplicationServices
import SwitcherCore

/// Data layer: one running app with a Dock icon, read on the main thread.
public struct AppRef: Sendable, Equatable {
    public var pid: Int32
    public var name: String
    public var bundleID: String?
    public var isHidden: Bool

    public init(pid: Int32, name: String, bundleID: String?, isHidden: Bool) {
        self.pid = pid
        self.name = name
        self.bundleID = bundleID
        self.isHidden = isHidden
    }
}

/// Data layer: the result of one window scan.
struct WindowSnapshot: @unchecked Sendable {
    var windows: [SwitcherItem] = []
    var elements: [ItemID: AXUIElement] = [:]
    var duration: TimeInterval = 0
}

/// Data layer: lists the windows of all apps through the Accessibility API (docs/kb/product-spec.md section 2).
/// Runs on the AX queue: every call here is IPC to another app.
enum WindowEnumerator {
    static func snapshot(apps: [AppRef]) -> WindowSnapshot {
        let start = Date()
        let stack = Dictionary(onScreenOrder().enumerated().map { ($0.element.window, $0.offset) },
                               uniquingKeysWith: { first, _ in first })
        var snapshot = WindowSnapshot()
        for app in apps {
            let appElement = AXUIElementCreateApplication(app.pid)
            for window in appElement.elements(kAXWindowsAttribute) where isSwitchable(window) {
                let number = windowNumber(of: window)
                let id = ItemID(pid: app.pid, window: number)
                guard snapshot.elements[id] == nil else { continue }
                snapshot.windows.append(SwitcherItem(
                    id: id,
                    appName: app.name,
                    bundleID: app.bundleID,
                    title: window.string(kAXTitleAttribute) ?? "",
                    isMinimized: window.bool(kAXMinimizedAttribute) ?? false,
                    isAppHidden: app.isHidden,
                    stackOrder: stack[number]))
                snapshot.elements[id] = window
            }
        }
        snapshot.duration = Date().timeIntervalSince(start)
        return snapshot
    }

    /// Standard windows and dialogs, at least 40 × 40 points. Not panels, palettes or popovers.
    static func isSwitchable(_ window: AXUIElement) -> Bool {
        guard window.string(kAXRoleAttribute) == kAXWindowRole else { return false }
        let subrole = window.string(kAXSubroleAttribute)
        guard subrole == kAXStandardWindowSubrole || subrole == kAXDialogSubrole else { return false }
        if let size = window.size(), size.width < 40 || size.height < 40 { return false }
        return true
    }

    /// The window's `CGWindowID`. If the private lookup is missing, a stable hash with the top bit set
    /// (real window ids never use it).
    static func windowNumber(of window: AXUIElement) -> UInt32 {
        if let number = PrivateAPI.windowNumber(of: window) { return number }
        return UInt32(truncatingIfNeeded: CFHash(window)) | 0x8000_0000
    }

    static func isRealWindowNumber(_ number: UInt32) -> Bool {
        number != 0 && number & 0x8000_0000 == 0
    }

    /// Normal on-screen windows (layer 0), front to back. Window numbers and owners need no Screen Recording.
    static func onScreenOrder() -> [(window: UInt32, pid: Int32)] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return [] }
        return list.compactMap { info in
            guard (info[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let number = (info[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                  let pid = (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value else { return nil }
            return (number, pid)
        }
    }
}
#endif

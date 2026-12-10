import Foundation

/// Model layer: one switcher shortcut (docs/kb/configuration.md, "Shortcuts").
public struct ShortcutConfig: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    /// Shown in Settings only.
    public var name: String
    public var enabled: Bool
    /// The keys to hold. While they stay down, the switcher stays open.
    public var modifiers: Modifiers
    /// The key to press (a macOS virtual key code).
    public var keyCode: UInt16
    /// How the key is shown in Settings, for example "Tab", "`" or "A".
    public var keyLabel: String
    /// All windows, or the windows of the current app.
    public var mode: SwitcherMode
    /// True: apps with no open window are never listed. Only used by `allWindows`.
    public var onlyOpenWindows: Bool
    public var includeMinimized: Bool
    public var includeHiddenApps: Bool

    public init(id: String = UUID().uuidString, name: String, enabled: Bool = true,
                modifiers: Modifiers, keyCode: UInt16, keyLabel: String, mode: SwitcherMode,
                onlyOpenWindows: Bool = true, includeMinimized: Bool = true, includeHiddenApps: Bool = true) {
        self.id = id
        self.name = name
        self.enabled = enabled
        self.modifiers = modifiers
        self.keyCode = keyCode
        self.keyLabel = keyLabel
        self.mode = mode
        self.onlyOpenWindows = onlyOpenWindows
        self.includeMinimized = includeMinimized
        self.includeHiddenApps = includeHiddenApps
    }

    /// ⌘⇥: all open windows.
    public static let allWindows = ShortcutConfig(id: "all-windows", name: "All windows", modifiers: .command,
                                                  keyCode: KeyCodes.tab, keyLabel: "Tab", mode: .allWindows)
    /// ⌘`: the windows of the current app.
    public static let appWindows = ShortcutConfig(id: "app-windows", name: "Windows of the current app",
                                                  modifiers: .command, keyCode: KeyCodes.grave, keyLabel: "`",
                                                  mode: .appWindows)

    /// A new shortcut for the Add button: ⌥⇥, all open windows.
    public static func newShortcut() -> ShortcutConfig {
        ShortcutConfig(name: "New shortcut", modifiers: .option, keyCode: KeyCodes.tab, keyLabel: "Tab",
                       mode: .allWindows)
    }

    /// The keys as text, for example "⌘ Tab".
    public var keysText: String { modifiers.symbols + " " + keyLabel }

    public var listOptions: ListOptions {
        ListOptions(onlyOpenWindows: mode == .appWindows || onlyOpenWindows,
                    includeMinimized: includeMinimized, includeHiddenApps: includeHiddenApps)
    }

    public var trigger: ShortcutTrigger {
        ShortcutTrigger(id: id, modifiers: modifiers, keyCode: KeyCodes.normalized(keyCode))
    }

    /// Why this shortcut cannot work on its own, or nil when it is fine.
    public var problem: String? {
        if modifiers.subtracting(.shift).isEmpty { return "Hold at least one of ⌘, ⌥ or ⌃." }
        if modifiers.contains(.shift) { return "Shift moves back in the list, so it cannot be held." }
        if KeyCodes.isReservedForSwitcher(code: keyCode, label: keyLabel) {
            return "\(keyLabel) is used inside the switcher. Pick another key."
        }
        return nil
    }

    // Missing keys use their defaults, so older files keep working.
    private enum CodingKeys: String, CodingKey {
        case id, name, enabled, modifiers, keyCode, keyLabel, mode, onlyOpenWindows, includeMinimized, includeHiddenApps
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Shortcut"
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        modifiers = try c.decodeIfPresent(Modifiers.self, forKey: .modifiers) ?? .command
        keyCode = try c.decodeIfPresent(UInt16.self, forKey: .keyCode) ?? KeyCodes.tab
        keyLabel = try c.decodeIfPresent(String.self, forKey: .keyLabel) ?? KeyCodes.name(for: keyCode) ?? "?"
        mode = try c.decodeIfPresent(SwitcherMode.self, forKey: .mode) ?? .allWindows
        onlyOpenWindows = try c.decodeIfPresent(Bool.self, forKey: .onlyOpenWindows) ?? true
        includeMinimized = try c.decodeIfPresent(Bool.self, forKey: .includeMinimized) ?? true
        includeHiddenApps = try c.decodeIfPresent(Bool.self, forKey: .includeHiddenApps) ?? true
    }
}

/// Model layer: modifiers are stored as names, for example ["command"], so the file is easy to read.
extension Modifiers: Codable {
    private static let names: [(String, Modifiers)] = [
        ("control", .control), ("option", .option), ("shift", .shift), ("command", .command),
    ]

    public init(from decoder: Decoder) throws {
        let list = try decoder.singleValueContainer().decode([String].self)
        var value = Modifiers()
        for name in list {
            if let match = Modifiers.names.first(where: { $0.0 == name }) { value.insert(match.1) }
        }
        self = value
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(Modifiers.names.filter { contains($0.1) }.map(\.0))
    }
}

/// Model layer: how the switcher panel places its items (docs/kb/product-spec.md section 4).
public enum PanelLayout: String, Codable, Sendable, CaseIterable {
    /// One row per window, top to bottom.
    case list
    /// Large tiles side by side, like the macOS app switcher. More rows when they do not fit the screen.
    case horizontal
}

/// Model layer: the picture of each item.
public enum PreviewStyle: String, Codable, Sendable, CaseIterable {
    case appIcon
    /// A screenshot of the window, with the app icon on its corner. Needs the Screen Recording permission;
    /// without it (and for minimized windows) the app icon is shown.
    case screenshot
}

/// Model layer: the whole configuration (docs/kb/configuration.md). One JSON document.
public struct AppConfig: Codable, Equatable, Sendable {
    public var shortcuts: [ShortcutConfig]
    /// Milliseconds between opening a session and showing the panel. 0 = at once.
    public var showDelayMs: Int
    /// Rows visible in the list layout. The tiles layout fits the screen instead.
    public var maxVisibleRows: Int
    public var showMenuBarIcon: Bool
    public var layout: PanelLayout
    public var preview: PreviewStyle

    public static let showDelayRange = 0...1000
    public static let visibleRowsRange = 4...20

    public init(shortcuts: [ShortcutConfig] = [.allWindows, .appWindows], showDelayMs: Int = 100,
                maxVisibleRows: Int = 10, showMenuBarIcon: Bool = true, layout: PanelLayout = .list,
                preview: PreviewStyle = .appIcon) {
        self.shortcuts = shortcuts
        self.showDelayMs = showDelayMs
        self.maxVisibleRows = maxVisibleRows
        self.showMenuBarIcon = showMenuBarIcon
        self.layout = layout
        self.preview = preview
        clamp()
    }

    public static let `default` = AppConfig()

    public func shortcut(id: String) -> ShortcutConfig? { shortcuts.first { $0.id == id } }

    /// The shortcuts the key router uses: enabled, without a problem, and not a duplicate of an earlier one.
    public var activeTriggers: [ShortcutTrigger] {
        var seen = Set<String>()
        return shortcuts.compactMap { shortcut in
            guard shortcut.enabled, shortcut.problem == nil else { return nil }
            let trigger = shortcut.trigger
            guard seen.insert("\(trigger.modifiers.rawValue)-\(trigger.keyCode)").inserted else { return nil }
            return trigger
        }
    }

    /// The name of an earlier enabled shortcut that has the same keys, or nil.
    public func duplicate(of id: String) -> String? {
        guard let index = shortcuts.firstIndex(where: { $0.id == id }) else { return nil }
        let trigger = shortcuts[index].trigger
        return shortcuts[..<index].first { $0.enabled && $0.trigger.modifiers == trigger.modifiers
            && $0.trigger.keyCode == trigger.keyCode }?.name
    }

    private mutating func clamp() {
        showDelayMs = min(max(showDelayMs, AppConfig.showDelayRange.lowerBound), AppConfig.showDelayRange.upperBound)
        maxVisibleRows = min(max(maxVisibleRows, AppConfig.visibleRowsRange.lowerBound), AppConfig.visibleRowsRange.upperBound)
    }

    private enum CodingKeys: String, CodingKey {
        case shortcuts, showDelayMs, maxVisibleRows, showMenuBarIcon, layout, preview
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppConfig.default
        shortcuts = try c.decodeIfPresent([ShortcutConfig].self, forKey: .shortcuts) ?? d.shortcuts
        showDelayMs = try c.decodeIfPresent(Int.self, forKey: .showDelayMs) ?? d.showDelayMs
        maxVisibleRows = try c.decodeIfPresent(Int.self, forKey: .maxVisibleRows) ?? d.maxVisibleRows
        showMenuBarIcon = try c.decodeIfPresent(Bool.self, forKey: .showMenuBarIcon) ?? d.showMenuBarIcon
        // An unknown value (for example from a newer version) uses the default.
        layout = (try? c.decodeIfPresent(PanelLayout.self, forKey: .layout)) ?? d.layout
        preview = (try? c.decodeIfPresent(PreviewStyle.self, forKey: .preview)) ?? d.preview
        clamp()
    }
}

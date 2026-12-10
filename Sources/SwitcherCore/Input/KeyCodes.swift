import Foundation

/// Model layer: macOS virtual key codes (`kVK_*` in Carbon's Events.h) that the switcher knows by name.
public enum KeyCodes {
    public static let tab: UInt16 = 48
    /// The key above Tab (` on US keyboards, kVK_ANSI_Grave).
    public static let grave: UInt16 = 50
    /// kVK_ISO_Section. Some ISO keyboards report it for the key above Tab; it is treated as `grave`.
    public static let isoSection: UInt16 = 10
    public static let space: UInt16 = 49
    public static let returnKey: UInt16 = 36
    public static let keypadEnter: UInt16 = 76
    public static let escape: UInt16 = 53
    public static let left: UInt16 = 123
    public static let right: UInt16 = 124
    public static let down: UInt16 = 125
    public static let up: UInt16 = 126
    public static let ansiW: UInt16 = 13
    public static let ansiQ: UInt16 = 12

    /// Both codes the key above Tab can report become `grave`, so shortcuts match on every keyboard.
    public static func normalized(_ code: UInt16) -> UInt16 {
        code == isoSection ? grave : code
    }

    /// The `Key` for codes with a fixed meaning; letters (W, Q) are found from the typed character instead.
    public static func key(for code: UInt16) -> Key? {
        switch normalized(code) {
        case tab: return .tab
        case grave: return .aboveTab
        case escape: return .escape
        case returnKey, keypadEnter: return .enter
        case left: return .left
        case right: return .right
        case down: return .down
        case up: return .up
        default: return nil
        }
    }

    /// A short name for keys that do not type a character.
    public static func name(for code: UInt16) -> String? {
        switch normalized(code) {
        case tab: return "Tab"
        case grave: return "`"
        case space: return "Space"
        case returnKey: return "Return"
        case keypadEnter: return "Enter"
        case escape: return "Esc"
        case left: return "←"
        case right: return "→"
        case down: return "↓"
        case up: return "↑"
        default: return nil
        }
    }

    /// Keys a shortcut cannot use, because they act inside the switcher.
    public static func isReservedForSwitcher(code: UInt16, label: String) -> Bool {
        let fixed: Set<UInt16> = [escape, returnKey, keypadEnter, left, right, down, up]
        if fixed.contains(normalized(code)) { return true }
        let lower = label.lowercased()
        return lower == "w" || lower == "q"
    }

    /// The macOS symbolic hot keys that use the same keys as a shortcut, and so must be turned off while
    /// Command Tab runs: 1 = ⌘⇥ and 2 = ⌘⇧⇥ (app switcher), 6 = ⌘` (move focus to next window).
    public static func nativeHotKeyIDs(for triggers: [ShortcutTrigger]) -> Set<UInt32> {
        var ids = Set<UInt32>()
        for trigger in triggers where trigger.modifiers == .command {
            switch normalized(trigger.keyCode) {
            case tab: ids.formUnion([1, 2])
            case grave: ids.insert(6)
            default: break
            }
        }
        return ids
    }
}

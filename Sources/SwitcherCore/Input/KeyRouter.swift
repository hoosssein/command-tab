import Foundation

/// Model layer: keys that have a meaning while the switcher is open. Everything else is `.other`.
public enum Key: Sendable, Equatable {
    case tab
    /// The key above Tab (` on US keyboards).
    case aboveTab
    case escape
    case enter
    case left, right, up, down
    /// Closes the selected window. Read from the typed character, so it follows the keyboard layout.
    case w
    /// Quits the selected app. Read from the typed character.
    case q
    case other
}

/// Model layer: modifier keys. Caps Lock and Fn are ignored.
public struct Modifiers: OptionSet, Sendable, Hashable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let command = Modifiers(rawValue: 1 << 0)
    public static let shift = Modifiers(rawValue: 1 << 1)
    public static let option = Modifiers(rawValue: 1 << 2)
    public static let control = Modifiers(rawValue: 1 << 3)

    /// Symbols in the macOS order: ⌃⌥⇧⌘.
    public var symbols: String {
        var s = ""
        if contains(.control) { s += "⌃" }
        if contains(.option) { s += "⌥" }
        if contains(.shift) { s += "⇧" }
        if contains(.command) { s += "⌘" }
        return s
    }
}

/// Model layer: one key event from the event tap.
public enum KeyEvent: Sendable, Equatable {
    case keyDown(code: UInt16, key: Key, modifiers: Modifiers, isRepeat: Bool)
    case keyUp(code: UInt16, modifiers: Modifiers)
    case modifiersChanged(Modifiers)
}

/// Model layer: what a shortcut needs for key handling: hold `modifiers` and press `keyCode`.
public struct ShortcutTrigger: Sendable, Equatable {
    public var id: String
    public var modifiers: Modifiers
    public var keyCode: UInt16

    public init(id: String, modifiers: Modifiers, keyCode: UInt16) {
        self.id = id
        self.modifiers = modifiers
        self.keyCode = keyCode
    }
}

/// Model layer: what the switcher must do.
public enum SwitcherCommand: Sendable, Equatable {
    /// Open the switcher for the shortcut with this id.
    case open(shortcutID: String)
    /// Move the selection by this many items (+1 next, -1 back).
    case move(Int)
    /// Move up (-1) or down (+1): one item in the list layout, one grid row in the tiles layout.
    case moveRow(Int)
    /// Focus the selected row and close.
    case confirm
    /// Close without changing focus.
    case cancel
    case closeWindow
    case quitApp
}

/// Model layer: the answer to one key event.
public struct KeyDecision: Sendable, Equatable {
    /// True: the event is removed, so no app sees it.
    public var swallow: Bool
    public var commands: [SwitcherCommand]

    public init(swallow: Bool, commands: [SwitcherCommand] = []) {
        self.swallow = swallow
        self.commands = commands
    }

    public static let pass = KeyDecision(swallow: false)
}

/// Model layer: the switcher's key state machine (docs/kb/product-spec.md section 1).
/// Pure and synchronous: the event tap asks it about every key event and gets an answer at once.
public struct KeyRouter: Sendable {
    /// Enabled shortcuts. When two have the same keys, the first one wins.
    public var triggers: [ShortcutTrigger]
    /// The shortcut of the open session, nil when the switcher is closed.
    public private(set) var session: ShortcutTrigger?
    private var shiftDown = false
    private var swallowedKeyCodes: Set<UInt16> = []

    public init(triggers: [ShortcutTrigger] = []) {
        self.triggers = triggers
    }

    public var isActive: Bool { session != nil }

    public mutating func handle(_ event: KeyEvent) -> KeyDecision {
        switch event {
        case .modifiersChanged(let modifiers):
            return modifiersChanged(modifiers)
        case let .keyDown(code, key, modifiers, isRepeat):
            return keyDown(code: code, key: key, modifiers: modifiers, isRepeat: isRepeat)
        case .keyUp(let code, _):
            // Swallow exactly the key ups of the key downs that were swallowed.
            if swallowedKeyCodes.remove(code) != nil { return KeyDecision(swallow: true) }
            return .pass
        }
    }

    /// Ends the session without a command, for example after a row was clicked.
    public mutating func end() {
        session = nil
    }

    /// Modifier changes are never swallowed, so apps always see the keys go up.
    private mutating func modifiersChanged(_ modifiers: Modifiers) -> KeyDecision {
        let shiftWasDown = shiftDown
        shiftDown = modifiers.contains(.shift)
        guard let session else { return .pass }
        if !modifiers.isSuperset(of: session.modifiers) {
            // A held key was released: switch to the selected window.
            self.session = nil
            return KeyDecision(swallow: false, commands: [.confirm])
        }
        if shiftDown && !shiftWasDown {
            // Shift alone, while the switcher is open, moves one step back.
            return KeyDecision(swallow: false, commands: [.move(-1)])
        }
        return .pass
    }

    private mutating func keyDown(code: UInt16, key: Key, modifiers: Modifiers, isRepeat: Bool) -> KeyDecision {
        guard let session else {
            // Closed: open only on an exact match. Shift (or any extra modifier) means "not ours", so
            // ⌘⇧⇥ does nothing when the switcher is closed.
            guard let trigger = triggers.first(where: { $0.keyCode == code && $0.modifiers == modifiers }) else {
                return .pass
            }
            self.session = trigger
            shiftDown = false
            swallowedKeyCodes.insert(code)
            return KeyDecision(swallow: true, commands: [.open(shortcutID: trigger.id)])
        }
        guard modifiers.isSuperset(of: session.modifiers) else {
            // The release of a held key was missed. Switch now and let this key through.
            self.session = nil
            return KeyDecision(swallow: false, commands: [.confirm])
        }
        swallowedKeyCodes.insert(code)
        let back = modifiers.contains(.shift)
        if code == session.keyCode || key == .tab || key == .aboveTab {
            return KeyDecision(swallow: true, commands: [.move(back ? -1 : 1)])
        }
        switch key {
        case .left:
            return KeyDecision(swallow: true, commands: [.move(-1)])
        case .right:
            return KeyDecision(swallow: true, commands: [.move(1)])
        case .up:
            return KeyDecision(swallow: true, commands: [.moveRow(-1)])
        case .down:
            return KeyDecision(swallow: true, commands: [.moveRow(1)])
        case .escape:
            self.session = nil
            return KeyDecision(swallow: true, commands: [.cancel])
        case .enter:
            self.session = nil
            return KeyDecision(swallow: true, commands: [.confirm])
        case .w:
            return KeyDecision(swallow: true, commands: isRepeat ? [] : [.closeWindow])
        case .q:
            return KeyDecision(swallow: true, commands: isRepeat ? [] : [.quitApp])
        case .tab, .aboveTab, .other:
            // Other keys do nothing while the switcher is open, and do not reach the app.
            return KeyDecision(swallow: true)
        }
    }
}

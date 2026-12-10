#if os(macOS)
import AppKit
import CoreGraphics
import SwitcherCore

/// Data layer: a session-level keyboard event tap on the main run loop (docs/kb/architecture.md, "Key handling").
/// The handler returns true to swallow the event. It must return fast: macOS turns off a slow tap.
public final class EventTap {
    public typealias Handler = @MainActor (CGEventType, CGEvent) -> Bool

    fileprivate let handler: Handler
    private var port: CFMachPort?
    private var source: CFRunLoopSource?

    public init(handler: @escaping Handler) {
        self.handler = handler
    }

    public var isRunning: Bool {
        guard let port else { return false }
        return CGEvent.tapIsEnabled(tap: port)
    }

    /// Creates and starts the tap. False when macOS refuses it (no Accessibility permission).
    @discardableResult
    public func start() -> Bool {
        if port != nil { return true }
        let mask = (CGEventMask(1) << CGEventMask(CGEventType.keyDown.rawValue))
            | (CGEventMask(1) << CGEventMask(CGEventType.keyUp.rawValue))
            | (CGEventMask(1) << CGEventMask(CGEventType.flagsChanged.rawValue))
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                           eventsOfInterest: mask, callback: eventTapCallback,
                                           userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
            KitLog.keys.error("event tap was refused")
            return false
        }
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        self.port = port
        self.source = source
        KitLog.keys.notice("event tap started")
        return true
    }

    public func stop() {
        guard let port else { return }
        CGEvent.tapEnable(tap: port, enable: false)
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        CFMachPortInvalidate(port)
        self.port = nil
        self.source = nil
        KitLog.keys.notice("event tap stopped")
    }

    /// macOS turns the tap off when it is too slow or when secure input starts; turn it back on.
    fileprivate func reenable(after type: CGEventType) {
        guard let port else { return }
        KitLog.keys.notice("event tap was turned off by macOS (\(type == .tapDisabledByTimeout ? "timeout" : "user input", privacy: .public)); turning it back on")
        CGEvent.tapEnable(tap: port, enable: true)
    }
}

private func eventTapCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent,
                              refcon: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    let tap = Unmanaged<EventTap>.fromOpaque(refcon).takeUnretainedValue()
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        tap.reenable(after: type)
        return Unmanaged.passUnretained(event)
    }
    // The tap's run loop source is on the main run loop, so this runs on the main thread.
    let swallow = MainActor.assumeIsolated { tap.handler(type, event) }
    return swallow ? nil : Unmanaged.passUnretained(event)
}

/// Data layer: turns a `CGEvent` into the core `KeyEvent`.
public enum KeyMapping {
    public static func keyEvent(type: CGEventType, event: CGEvent) -> KeyEvent? {
        let mods = modifiers(event.flags)
        switch type {
        case .flagsChanged:
            return .modifiersChanged(mods)
        case .keyDown, .keyUp:
            let raw = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
            let code = KeyCodes.normalized(raw)
            if type == .keyUp { return .keyUp(code: code, modifiers: mods) }
            let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            return .keyDown(code: code, key: key(code: code, event: event), modifiers: mods, isRepeat: isRepeat)
        default:
            return nil
        }
    }

    public static func modifiers(_ flags: CGEventFlags) -> Modifiers {
        var m = Modifiers()
        if flags.contains(.maskCommand) { m.insert(.command) }
        if flags.contains(.maskShift) { m.insert(.shift) }
        if flags.contains(.maskAlternate) { m.insert(.option) }
        if flags.contains(.maskControl) { m.insert(.control) }
        return m
    }

    public static func modifiers(_ flags: NSEvent.ModifierFlags) -> Modifiers {
        var m = Modifiers()
        if flags.contains(.command) { m.insert(.command) }
        if flags.contains(.shift) { m.insert(.shift) }
        if flags.contains(.option) { m.insert(.option) }
        if flags.contains(.control) { m.insert(.control) }
        return m
    }

    /// W and Q follow the keyboard layout (for example AZERTY), so they are read from the typed character.
    static func key(code: UInt16, event: CGEvent) -> Key {
        if let key = KeyCodes.key(for: code) { return key }
        switch NSEvent(cgEvent: event)?.charactersIgnoringModifiers?.lowercased() {
        case "w": return .w
        case "q": return .q
        default: return .other
        }
    }

    /// The label for a recorded shortcut key: a fixed name (Tab, Space, ...) or the typed character.
    public static func label(code: UInt16, characters: String?) -> String {
        if let name = KeyCodes.name(for: code) { return name }
        if let characters, let first = characters.first, !first.isWhitespace, first.unicodeScalars.allSatisfy({ $0.value >= 0x20 }) {
            return String(first).uppercased()
        }
        return "Key \(code)"
    }
}
#endif

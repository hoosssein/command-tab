#if os(macOS)
import AppKit
import ApplicationServices
import Darwin

/// Data layer: private macOS functions (docs/kb/stack.md, "Private APIs").
/// Each one is looked up at run time, so a missing one only turns off its feature; every caller has a fallback.
enum PrivateAPI {
    private typealias SymbolicHotKeyFn = @convention(c) (UInt32, Bool) -> Int32
    private typealias AXGetWindowFn = @convention(c) (AXUIElement, UnsafeMutablePointer<UInt32>) -> AXError
    private typealias GetProcessForPIDFn = @convention(c) (pid_t, UnsafeMutablePointer<ProcessSerialNumber>) -> OSStatus
    private typealias SetFrontProcessFn = @convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, UInt32, UInt32) -> Int32
    private typealias PostEventRecordFn = @convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, UnsafeMutablePointer<UInt8>) -> Int32
    private typealias SecureInputFn = @convention(c) () -> UInt8

    /// `RTLD_DEFAULT`: search every loaded image. (The C macro is not imported into Swift.)
    nonisolated(unsafe) private static let defaultHandle = UnsafeMutableRawPointer(bitPattern: -2)
    nonisolated(unsafe) private static let skyLight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)

    private static func lookup(_ name: String) -> UnsafeMutableRawPointer? {
        if let symbol = dlsym(defaultHandle, name) { return symbol }
        if let skyLight, let symbol = dlsym(skyLight, name) { return symbol }
        return nil
    }

    nonisolated(unsafe) private static let setSymbolicHotKeyEnabled: SymbolicHotKeyFn? =
        lookup("CGSSetSymbolicHotKeyEnabled").map { unsafeBitCast($0, to: SymbolicHotKeyFn.self) }
    nonisolated(unsafe) private static let axGetWindow: AXGetWindowFn? =
        lookup("_AXUIElementGetWindow").map { unsafeBitCast($0, to: AXGetWindowFn.self) }
    nonisolated(unsafe) private static let getProcessForPID: GetProcessForPIDFn? =
        lookup("GetProcessForPID").map { unsafeBitCast($0, to: GetProcessForPIDFn.self) }
    nonisolated(unsafe) private static let setFrontProcess: SetFrontProcessFn? =
        lookup("_SLPSSetFrontProcessWithOptions").map { unsafeBitCast($0, to: SetFrontProcessFn.self) }
    nonisolated(unsafe) private static let postEventRecord: PostEventRecordFn? =
        lookup("SLPSPostEventRecordTo").map { unsafeBitCast($0, to: PostEventRecordFn.self) }
    nonisolated(unsafe) private static let isSecureInputEnabled: SecureInputFn? =
        lookup("IsSecureEventInputEnabled").map { unsafeBitCast($0, to: SecureInputFn.self) }

    /// Loads every function once, early, so a signal handler never runs a first-time initializer.
    static func warmUp() {
        _ = setSymbolicHotKeyEnabled
        _ = axGetWindow
        _ = getProcessForPID
        _ = setFrontProcess
        _ = postEventRecord
        _ = isSecureInputEnabled
    }

    // MARK: Native shortcuts

    static var canControlSymbolicHotKeys: Bool { setSymbolicHotKeyEnabled != nil }

    /// Turns a macOS symbolic hot key (1 = ⌘⇥, 2 = ⌘⇧⇥, 6 = ⌘`) on or off. True on success.
    @discardableResult
    static func setSymbolicHotKey(_ id: UInt32, enabled: Bool) -> Bool {
        guard let fn = setSymbolicHotKeyEnabled else { return false }
        return fn(id, enabled) == 0
    }

    // MARK: Accessibility

    /// The `CGWindowID` of an accessibility window, or nil.
    static func windowNumber(of element: AXUIElement) -> UInt32? {
        guard let fn = axGetWindow else { return nil }
        var number: UInt32 = 0
        guard fn(element, &number) == .success, number != 0 else { return nil }
        return number
    }

    /// True while an app has turned on secure keyboard input (for example a password field).
    static var secureInputIsOn: Bool {
        guard let fn = isSecureInputEnabled else { return false }
        return fn() != 0
    }

    // MARK: Focus

    /// Makes the app frontmost with exactly this window as its key window. `windowNumber` 0 brings all
    /// of the app's windows. False when the private functions are missing or fail; then use `activate`.
    static func bringToFront(pid: pid_t, windowNumber: UInt32) -> Bool {
        guard let getProcessForPID, let setFrontProcess else { return false }
        var psn = ProcessSerialNumber()
        guard getProcessForPID(pid, &psn) == 0 else { return false }
        // 0x200 = user generated (one window); 0x100 = all windows.
        let mode: UInt32 = windowNumber == 0 ? 0x100 : 0x200
        guard setFrontProcess(&psn, windowNumber, mode) == 0 else { return false }
        if windowNumber != 0, let postEventRecord {
            makeKeyWindow(&psn, windowNumber: windowNumber, post: postEventRecord)
        }
        return true
    }

    /// Sends the two window server event records that make a window key (the same records the system
    /// sends on a click into the window).
    private static func makeKeyWindow(_ psn: inout ProcessSerialNumber, windowNumber: UInt32, post: PostEventRecordFn) {
        var bytes = [UInt8](repeating: 0, count: 0xf8)
        bytes[0x04] = 0xf8
        bytes[0x3a] = 0x10
        bytes[0x3c] = UInt8(truncatingIfNeeded: windowNumber)
        bytes[0x3d] = UInt8(truncatingIfNeeded: windowNumber >> 8)
        bytes[0x3e] = UInt8(truncatingIfNeeded: windowNumber >> 16)
        bytes[0x3f] = UInt8(truncatingIfNeeded: windowNumber >> 24)
        for i in 0x20..<0x30 { bytes[i] = 0xff }
        bytes[0x08] = 0x01
        _ = post(&psn, &bytes)
        bytes[0x08] = 0x02
        _ = post(&psn, &bytes)
    }
}
#endif

#if os(macOS)
import Darwin
import Foundation

/// Data layer: turns the macOS app switcher (⌘⇥, ⌘⇧⇥) and ⌘` off while Command Tab handles those keys,
/// and back on at every exit (docs/kb/product-spec.md section 1).
public enum NativeHotkeys {
    /// The symbolic hot keys that are off right now.
    nonisolated(unsafe) private static var disabledIDs: [UInt32] = []
    nonisolated(unsafe) private static var signalSources: [DispatchSourceSignal] = []

    /// Turns off exactly `ids` (see `KeyCodes.nativeHotKeyIDs`), and turns back on the ones no longer in it.
    /// False when the private function is missing.
    @discardableResult
    public static func disable(_ ids: Set<UInt32>) -> Bool {
        guard PrivateAPI.canControlSymbolicHotKeys else { return false }
        for id in disabledIDs where !ids.contains(id) {
            PrivateAPI.setSymbolicHotKey(id, enabled: true)
        }
        var ok = true
        for id in ids.sorted() {
            ok = PrivateAPI.setSymbolicHotKey(id, enabled: false) && ok
        }
        disabledIDs = ids.sorted()
        KitLog.keys.notice("native shortcuts off: \(disabledIDs.map { String($0) }.joined(separator: ","), privacy: .public)")
        return ok
    }

    /// Turns every hot key this app turned off back on. Safe to call many times.
    public static func restore() {
        guard !disabledIDs.isEmpty else { return }
        for id in disabledIDs { PrivateAPI.setSymbolicHotKey(id, enabled: true) }
        disabledIDs = []
    }

    public static var isDisabled: Bool { !disabledIDs.isEmpty }

    /// Makes sure the native shortcuts come back when the process ends: normal exit, SIGTERM, SIGINT, SIGHUP,
    /// and crashes (SIGABRT, SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGFPE).
    public static func installExitHandlers() {
        PrivateAPI.warmUp()
        atexit { NativeHotkeys.restore() }
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler {
                NativeHotkeys.restore()
                exit(0)
            }
            source.resume()
            signalSources.append(source)
        }
        for sig in [SIGABRT, SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGFPE] {
            signal(sig) { received in
                NativeHotkeys.restore()
                signal(received, SIG_DFL)
                raise(received)
            }
        }
    }
}
#endif

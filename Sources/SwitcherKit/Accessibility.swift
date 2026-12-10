#if os(macOS)
import AppKit
import ApplicationServices

/// Data layer: the Accessibility permission (docs/kb/product-spec.md section 8).
public enum AccessibilityPermission {
    public static var isGranted: Bool { AXIsProcessTrusted() }

    /// Shows the system prompt that adds Command Tab to the Accessibility list.
    public static func request() {
        // The key's value is the string "AXTrustedCheckOptionPrompt" (kAXTrustedCheckOptionPrompt).
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    public static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!

    /// AX calls wait at most this long for an app (the default is 6 s). Applies to every element.
    public static func setGlobalTimeout(_ seconds: Float) {
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), seconds)
    }
}

/// Data layer: small typed readers for accessibility attributes.
extension AXUIElement {
    func value(_ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, attribute as CFString, &value) == .success else { return nil }
        return value
    }

    func string(_ attribute: String) -> String? {
        value(attribute) as? String
    }

    func bool(_ attribute: String) -> Bool? {
        (value(attribute) as? NSNumber)?.boolValue
    }

    func element(_ attribute: String) -> AXUIElement? {
        guard let value = value(attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    func elements(_ attribute: String) -> [AXUIElement] {
        guard let value = value(attribute), CFGetTypeID(value) == CFArrayGetTypeID() else { return [] }
        return (value as? [AXUIElement]) ?? []
    }

    func size() -> CGSize? {
        guard let value = value(kAXSizeAttribute), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        guard AXValueGetValue(value as! AXValue, .cgSize, &size) else { return nil }
        return size
    }

    var pid: pid_t? {
        var pid: pid_t = 0
        guard AXUIElementGetPid(self, &pid) == .success else { return nil }
        return pid
    }
}

/// Lets an accessibility element cross to the AX queue. AX elements are immutable references and the AX
/// API may be called from any thread.
struct AXRef: @unchecked Sendable {
    let element: AXUIElement
}
#endif

#if os(macOS)
/// Data layer: secure keyboard input (docs/kb/product-spec.md section 9).
public enum SecureInput {
    /// True while an app (for example a password field) hides keys from other apps.
    public static var isOn: Bool { PrivateAPI.secureInputIsOn }
}
#endif

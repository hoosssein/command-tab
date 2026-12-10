import AppKit
import SwiftUI
import SwitcherKit

/// UI layer: explains the Accessibility permission (docs/kb/product-spec.md section 8).
@MainActor
final class PermissionWindowController {
    private var window: NSWindow?

    var isVisible: Bool { window?.isVisible == true }
    var frame: NSRect { window?.frame ?? .zero }

    func show() {
        if window == nil {
            let view = PermissionView(
                openSettings: {
                    AccessibilityPermission.request()
                    NSWorkspace.shared.open(AccessibilityPermission.settingsURL)
                },
                quit: { NSApp.terminate(nil) })
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 300),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.title = "Command Tab"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: view)
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.orderOut(nil)
    }
}

struct PermissionView: View {
    let openSettings: () -> Void
    let quit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "rectangle.stack")
                    .font(.system(size: 30))
                    .foregroundStyle(Color.accentColor)
                Text("Command Tab needs the Accessibility permission")
                    .font(.headline)
            }
            Text("It reads ⌘⇥ and the other switcher keys, lists your windows, and brings the window you pick to the front.")
            Text("Open System Settings, then turn on Command Tab under Privacy & Security → Accessibility. This window closes by itself when the permission is on.")
            Text("After an update, macOS may forget the permission. Then remove Command Tab from the list and add it again.")
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            HStack {
                Button("Quit", action: quit)
                Spacer()
                Button("Open System Settings", action: openSettings)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(20)
        .frame(width: 460)
    }
}

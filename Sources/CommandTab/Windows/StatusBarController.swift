import AppKit

/// UI layer: the menu bar icon and its menu (docs/kb/product-spec.md section 7).
@MainActor
final class StatusBarController: NSObject {
    var onSettings: () -> Void = {}
    var onPermission: () -> Void = {}

    private var item: NSStatusItem?

    /// Shows the "Grant Accessibility permission…" item.
    var permissionMissing = false {
        didSet { if oldValue != permissionMissing { item?.menu = makeMenu() } }
    }

    var isVisible: Bool { item != nil }

    func setVisible(_ visible: Bool) {
        if visible, item == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            let image = NSImage(systemSymbolName: "rectangle.stack", accessibilityDescription: "Command Tab")
            image?.isTemplate = true
            item.button?.image = image
            item.button?.toolTip = "Command Tab"
            item.menu = makeMenu()
            self.item = item
        } else if !visible, let item {
            NSStatusBar.system.removeStatusItem(item)
            self.item = nil
        }
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        let settings = NSMenuItem(title: "Settings…", action: #selector(settingsClicked), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        if permissionMissing {
            let permission = NSMenuItem(title: "Grant Accessibility permission…", action: #selector(permissionClicked),
                                        keyEquivalent: "")
            permission.target = self
            menu.addItem(permission)
        }
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Command Tab", action: #selector(quitClicked), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        return menu
    }

    @objc private func settingsClicked() { onSettings() }
    @objc private func permissionClicked() { onPermission() }
    @objc private func quitClicked() { NSApp.terminate(nil) }
}

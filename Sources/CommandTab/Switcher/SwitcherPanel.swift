import AppKit
import SwiftUI

/// UI layer: a borderless panel that never takes focus from the current app.
final class SwitcherWindow: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// UI layer: shows the switcher list in the middle of the screen that has the mouse pointer.
/// The size is computed from the row count (not from SwiftUI's fitting size), so the panel is never 0 × 0.
@MainActor
final class SwitcherPanel {
    private let window: SwitcherWindow
    private let model: SwitcherModel

    init(model: SwitcherModel, onClick: @escaping (Int) -> Void) {
        self.model = model
        window = SwitcherWindow(contentRect: NSRect(origin: .zero, size: model.panelSize),
                                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        window.isFloatingPanel = true
        window.level = .popUpMenu
        window.hasShadow = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        let host = NSHostingView(rootView: SwitcherView(model: model, onClick: onClick))
        // The window size is set by `place()`; the hosting view only fills it.
        host.sizingOptions = []
        host.autoresizingMask = [.width, .height]
        window.contentView = host
    }

    var isVisible: Bool { window.isVisible }
    var frame: NSRect { window.frame }

    func show() {
        let visible = Self.visibleFrameWithMouse()
        // The tiles layout fits its columns to this screen, so set it before the size is read.
        model.screenSize = visible.size
        place(center: NSPoint(x: visible.midX, y: visible.midY))
        window.orderFrontRegardless()
        window.invalidateShadow()
        Log.switcher.notice("panel shown: \(self.model.rows.count) rows, frame \(self.window.frame.logText, privacy: .public)")
    }

    /// Fits the panel to a new row count or layout while it is visible, keeping its center.
    func updateSize() {
        guard window.isVisible else { return }
        place(center: NSPoint(x: window.frame.midX, y: window.frame.midY))
        window.invalidateShadow()
    }

    func hide() {
        window.orderOut(nil)
    }

    private static func visibleFrameWithMouse() -> NSRect {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main ?? NSScreen.screens.first
        return screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    }

    private func place(center: NSPoint) {
        let size = model.panelSize
        let frame = NSRect(x: (center.x - size.width / 2).rounded(), y: (center.y - size.height / 2).rounded(),
                           width: size.width, height: size.height)
        window.setFrame(frame, display: true)
    }
}

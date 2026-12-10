import AppKit
import SwitcherCore
import SwitcherKit

/// Controller (UI layer): connects keys, window data and the panel (docs/kb/architecture.md).
/// The event tap asks `handle(type:event:)` about every key; the key router answers at once and the
/// commands run on the next main-queue turn, so the tap never waits for the UI or for AX calls.
@MainActor
final class SwitcherController {
    let tracker: WindowTracker
    let model = SwitcherModel()
    private lazy var panel = SwitcherPanel(model: model) { [weak self] index in self?.clicked(index) }
    private var router = KeyRouter()
    private var config: AppConfig
    /// The shortcut of the open session.
    private var session: ShortcutConfig?
    private var showWork: DispatchWorkItem?
    /// Rows closed or quit in this session; kept out of the list until the session ends.
    private var removedIDs = Set<ItemID>()
    private var quitPIDs = Set<Int32>()
    /// Window screenshots (Picture: Window screenshot). Taken only while the panel is visible.
    private let capture = WindowCapture()
    /// Windows with a new screenshot in this session.
    private var capturedWindows = Set<UInt32>()

    /// True while Settings records a shortcut: every key goes to the recorder.
    var isPaused = false

    /// Self-test only: rows and frontmost app used instead of the real window list.
    var testItems: [SwitcherItem]?
    var testFrontmostPID: Int32?
    /// Self-test only: screenshots used instead of real ones.
    var testThumbnails: [ItemID: NSImage]?

    init(tracker: WindowTracker, config: AppConfig) {
        self.tracker = tracker
        self.config = config
        router.triggers = config.activeTriggers
        applyLook(config)
        tracker.onRefresh = { [weak self] in self?.windowsChanged() }
    }

    var isOpen: Bool { session != nil }
    var panelIsVisible: Bool { panel.isVisible }
    var panelFrame: NSRect { panel.frame }

    func apply(_ config: AppConfig) {
        self.config = config
        router.triggers = config.activeTriggers
        applyLook(config)
        panel.updateSize()
    }

    private func applyLook(_ config: AppConfig) {
        model.maxVisibleRows = config.maxVisibleRows
        model.layout = config.layout
        model.preview = config.preview
    }

    // MARK: Keys

    /// Called by the event tap. Returns true to swallow the event.
    func handle(type: CGEventType, event: CGEvent) -> Bool {
        guard !isPaused, let keyEvent = KeyMapping.keyEvent(type: type, event: event) else { return false }
        return handle(keyEvent)
    }

    /// Also used by the self-test to send keys without an event tap.
    func handle(_ keyEvent: KeyEvent) -> Bool {
        let decision = router.handle(keyEvent)
        if !decision.commands.isEmpty {
            let commands = decision.commands
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated { self?.perform(commands) }
            }
        }
        return decision.swallow
    }

    private func perform(_ commands: [SwitcherCommand]) {
        for command in commands {
            switch command {
            case .open(let id): open(shortcutID: id)
            case .move(let delta): move(delta)
            case .moveRow(let delta): moveRow(delta)
            case .confirm: confirm()
            case .cancel: endSession()
            case .closeWindow: closeSelected()
            case .quitApp: quitSelected()
            }
        }
    }

    // MARK: Session

    private func open(shortcutID: String) {
        guard let shortcut = config.shortcut(id: shortcutID) else {
            router.end()
            return
        }
        session = shortcut
        removedIDs = []
        quitPIDs = []
        capturedWindows = []
        let items = currentItems()
        guard !items.isEmpty else {
            Log.switcher.notice("open \(shortcut.mode.rawValue, privacy: .public): no windows")
            endSession()
            return
        }
        model.set(items, selected: ListBuilder.initialSelection(items: items, frontmostPID: frontmostPID))
        showCachedPreviews()
        Log.switcher.notice("open \(shortcut.mode.rawValue, privacy: .public): \(items.count) rows")
        showWork?.cancel()
        if config.showDelayMs <= 0 {
            showPanel()
        } else {
            let work = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.isOpen else { return }
                    self.showPanel()
                }
            }
            showWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(config.showDelayMs), execute: work)
        }
        if testItems == nil {
            capture.keepOnly(Set(tracker.windows.map { $0.id.window }))
            tracker.refresh()
        }
    }

    private func showPanel() {
        panel.show()
        capturePreviews()
    }

    private var frontmostPID: Int32? {
        testFrontmostPID ?? NSWorkspace.shared.frontmostApplication?.processIdentifier
    }

    /// The rows for the open session, from the last window scan.
    private func currentItems() -> [SwitcherItem] {
        guard let session else { return [] }
        let windows = (testItems ?? tracker.windows).filter { !removedIDs.contains($0.id) && !quitPIDs.contains($0.pid) }
        let options = session.listOptions
        switch session.mode {
        case .allWindows:
            let apps = testItems == nil
                ? tracker.apps.filter { !quitPIDs.contains($0.pid) }
                    .map { SwitcherItem.appEntry(pid: $0.pid, appName: $0.name, bundleID: $0.bundleID, isHidden: $0.isHidden) }
                : []
            return ListBuilder.allWindows(windows: windows, apps: apps, windowMRU: tracker.windowMRU,
                                          appMRU: tracker.appMRU, options: options)
        case .appWindows:
            return ListBuilder.appWindows(windows: windows, frontmostPID: frontmostPID, windowMRU: tracker.windowMRU,
                                          appMRU: tracker.appMRU, options: options)
        }
    }

    /// A new scan came in: update the rows and keep the selection on the same window.
    private func windowsChanged() {
        guard isOpen else { return }
        let selectedID = model.selectedItem?.id
        let items = currentItems()
        if items.isEmpty {
            endSession()
            return
        }
        let index = items.firstIndex { $0.id == selectedID } ?? min(model.selected, items.count - 1)
        model.set(items, selected: index)
        showCachedPreviews()
        panel.updateSize()
        capturePreviews()
    }

    // MARK: Window screenshots

    /// Windows that can have a screenshot: real windows that are on screen.
    private func previewTargets(_ items: [SwitcherItem]) -> [SwitcherItem] {
        items.filter {
            $0.hasWindow && !$0.isMinimized && !$0.isAppHidden && WindowCapture.canCapture($0.id.window)
        }
    }

    /// Shows the screenshots taken before, at once (sample images in the self-test).
    private func showCachedPreviews() {
        guard config.preview == .screenshot else {
            model.setThumbnails([:])
            return
        }
        if let testThumbnails {
            model.setThumbnails(testThumbnails)
            return
        }
        var images: [ItemID: NSImage] = [:]
        for item in previewTargets(model.items) {
            if let image = model.thumbnails[item.id] {
                images[item.id] = image
            } else if let cg = capture.image(for: item.id.window) {
                images[item.id] = NSImage(cgImage: cg, size: .zero)
            }
        }
        model.setThumbnails(images)
    }

    /// Takes new screenshots of the listed windows, front ones first, while the panel is visible.
    /// Each one replaces the old picture when it is ready.
    private func capturePreviews() {
        guard config.preview == .screenshot, testItems == nil, testThumbnails == nil, panel.isVisible else { return }
        let targets = previewTargets(model.items).filter { !capturedWindows.contains($0.id.window) }
        guard !targets.isEmpty else { return }
        let ids = Dictionary(targets.map { ($0.id.window, $0.id) }, uniquingKeysWith: { first, _ in first })
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        let picture = model.metrics.pictureSize
        let pixels = CGSize(width: picture.width * scale, height: picture.height * scale)
        capture.capture(targets.map { $0.id.window }, maxPixelSize: pixels) { [weak self] number, image in
            guard let self, self.isOpen, let id = ids[number] else { return }
            self.capturedWindows.insert(number)
            self.model.setThumbnail(NSImage(cgImage: image, size: .zero), for: id)
        }
    }

    private func move(_ delta: Int) {
        guard isOpen else { return }
        model.move(by: delta)
    }

    private func moveRow(_ delta: Int) {
        guard isOpen else { return }
        model.moveRow(by: delta)
    }

    private func confirm() {
        guard isOpen else { return }
        let item = model.selectedItem
        endSession()
        if let item, testItems == nil { tracker.focus(item) }
    }

    private func clicked(_ index: Int) {
        guard isOpen else { return }
        model.select(index)
        confirm()
    }

    private func closeSelected() {
        guard isOpen, let item = model.selectedItem, item.hasWindow else { return }
        if testItems == nil { tracker.close(item) }
        removedIDs.insert(item.id)
        removeRows { $0.id == item.id }
    }

    private func quitSelected() {
        guard isOpen, let item = model.selectedItem else { return }
        if testItems == nil { tracker.quit(pid: item.pid) }
        quitPIDs.insert(item.pid)
        removeRows { $0.pid == item.pid }
    }

    private func removeRows(where shouldRemove: (SwitcherItem) -> Bool) {
        model.remove(where: shouldRemove)
        if model.rows.isEmpty {
            endSession()
        } else {
            panel.updateSize()
        }
    }

    /// Closes the panel. Also ends the key session (after a click or when nothing is left to show).
    func endSession() {
        session = nil
        router.end()
        showWork?.cancel()
        showWork = nil
        capture.cancel()
        panel.hide()
        model.clear()
    }
}

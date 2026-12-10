#if os(macOS)
import AppKit
import ApplicationServices
import SwitcherCore

/// Data layer: keeps the window list and the MRU order up to date, and focuses, closes and quits
/// (docs/kb/architecture.md, "Window tracking"). Lives on the main actor; AX calls run on `queue`.
@MainActor
public final class WindowTracker {
    /// The last window scan.
    public private(set) var windows: [SwitcherItem] = []
    /// Running apps with a Dock icon, from the last scan.
    public private(set) var apps: [AppRef] = []
    public private(set) var windowMRU = MRUList<ItemID>()
    public private(set) var appMRU = MRUList<Int32>()
    /// Called on the main actor after each scan.
    public var onRefresh: (() -> Void)?

    private var elements: [ItemID: AXUIElement] = [:]
    private var observers: [Int32: AXObserver] = [:]
    private var observerRetries: [Int32: Int] = [:]
    /// Apps whose observer is being set up on the AX queue.
    private var pendingObservers = Set<Int32>()
    private var tokens: [NSObjectProtocol] = []
    private let queue = DispatchQueue(label: "app.commandtab.ax", qos: .userInteractive)
    private let ownPID = ProcessInfo.processInfo.processIdentifier
    private var refreshing = false
    private var refreshAgain = false
    private var waiters: [() -> Void] = []
    private var refreshTimer: Timer?
    public private(set) var isStarted = false

    public init() {}

    // MARK: Start and stop

    public func start() {
        guard !isStarted else { return }
        isStarted = true
        AccessibilityPermission.setGlobalTimeout(0.25)
        seedFromScreen()
        let center = NSWorkspace.shared.notificationCenter
        let pidOf: (Notification) -> Int32? = { note in
            (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
        }
        tokens.append(center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let pid = pidOf(note)
            MainActor.assumeIsolated { self?.appActivated(pid) }
        })
        tokens.append(center.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let pid = pidOf(note)
            MainActor.assumeIsolated {
                if let pid { self?.observe(pid) }
                self?.scheduleRefresh()
            }
        })
        tokens.append(center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let pid = pidOf(note)
            MainActor.assumeIsolated { if let pid { self?.forget(pid) } }
        })
        for name in [NSWorkspace.didHideApplicationNotification, NSWorkspace.didUnhideApplicationNotification,
                     NSWorkspace.activeSpaceDidChangeNotification] {
            tokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.scheduleRefresh() }
            })
        }
        for app in regularApps() { observe(app.processIdentifier) }
        refresh()
        KitLog.windows.notice("window tracking started")
    }

    public func stop() {
        guard isStarted else { return }
        isStarted = false
        let center = NSWorkspace.shared.notificationCenter
        tokens.forEach { center.removeObserver($0) }
        tokens = []
        for observer in observers.values {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        observers = [:]
        observerRetries = [:]
        refreshTimer?.invalidate()
        KitLog.windows.notice("window tracking stopped")
    }

    // MARK: Scanning

    /// Scans all windows on the AX queue. `done` runs on the main actor when the new list is in.
    public func refresh(_ done: (() -> Void)? = nil) {
        if let done { waiters.append(done) }
        if refreshing {
            refreshAgain = true
            return
        }
        refreshing = true
        let apps = regularApps().map {
            AppRef(pid: $0.processIdentifier, name: $0.localizedName ?? "App", bundleID: $0.bundleIdentifier,
                   isHidden: $0.isHidden)
        }
        queue.async { [weak self] in
            let snapshot = WindowEnumerator.snapshot(apps: apps)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.apply(snapshot, apps: apps) }
            }
        }
    }

    private func apply(_ snapshot: WindowSnapshot, apps: [AppRef]) {
        windows = snapshot.windows
        elements = snapshot.elements
        self.apps = apps
        refreshing = false
        KitLog.windows.debug("scan: \(snapshot.windows.count) windows of \(apps.count) apps in \(Int(snapshot.duration * 1000)) ms")
        let done = waiters
        waiters = []
        done.forEach { $0() }
        onRefresh?()
        if refreshAgain {
            refreshAgain = false
            refresh()
        }
    }

    private func scheduleRefresh() {
        guard isStarted else { return }
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    private func regularApps() -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !$0.isTerminated && $0.processIdentifier != ownPID
        }
    }

    /// Starts the MRU order from the on-screen stacking order (front to back).
    private func seedFromScreen() {
        let order = WindowEnumerator.onScreenOrder().filter { $0.pid != ownPID }
        windowMRU.seed(order.map { ItemID(pid: $0.pid, window: $0.window) })
        var pids: [Int32] = []
        if let front = NSWorkspace.shared.frontmostApplication?.processIdentifier { pids.append(front) }
        pids += order.map { $0.pid }
        appMRU.seed(pids)
    }

    private func forget(_ pid: Int32) {
        if let observer = observers.removeValue(forKey: pid) {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        observerRetries[pid] = nil
        appMRU.remove(pid)
        windowMRU.removeAll { $0.pid == pid }
        windows.removeAll { $0.pid == pid }
        scheduleRefresh()
    }

    // MARK: MRU tracking

    private func appActivated(_ pid: Int32?) {
        guard let pid, pid != ownPID else { return }
        appMRU.touch(pid)
        let app = AXRef(element: AXUIElementCreateApplication(pid))
        queue.async { [weak self] in
            guard let window = app.element.element(kAXFocusedWindowAttribute) else { return }
            let id = ItemID(pid: pid, window: WindowEnumerator.windowNumber(of: window))
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.windowFocused(id) }
            }
        }
        scheduleRefresh()
    }

    private func windowFocused(_ id: ItemID) {
        // Only the frontmost app's focus counts; a background app can change its own main window.
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == id.pid else { return }
        windowMRU.touch(id)
        appMRU.touch(id.pid)
    }

    /// Watches one app for focus and window changes. The AX calls are IPC and can wait for a slow app
    /// (up to the global timeout per call), so they run on `queue`, never on the main thread.
    private func observe(_ pid: Int32) {
        guard isStarted, observers[pid] == nil, !pendingObservers.contains(pid), pid != ownPID else { return }
        pendingObservers.insert(pid)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        let refconBits = UInt(bitPattern: refcon)
        queue.async { [weak self] in
            let observer = WindowTracker.makeObserver(pid: pid, refcon: UnsafeMutableRawPointer(bitPattern: refconBits))
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.observerReady(pid: pid, box: observer) }
            }
        }
    }

    /// Runs on the AX queue. Returns nil when the app does not answer yet.
    nonisolated private static func makeObserver(pid: Int32, refcon: UnsafeMutableRawPointer?) -> ObserverBox? {
        var created: AXObserver?
        guard AXObserverCreate(pid, axObserverCallback, &created) == .success, let observer = created else { return nil }
        let app = AXUIElementCreateApplication(pid)
        let names = [kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification, kAXWindowCreatedNotification,
                     kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification]
        var added = 0
        for name in names where AXObserverAddNotification(observer, app, name as CFString, refcon) == .success {
            added += 1
        }
        return added > 0 ? ObserverBox(observer: observer) : nil
    }

    private func observerReady(pid: Int32, box: ObserverBox?) {
        pendingObservers.remove(pid)
        let running = NSRunningApplication(processIdentifier: pid).map { !$0.isTerminated } ?? false
        guard isStarted, running, observers[pid] == nil else { return }
        guard let observer = box?.observer else {
            // A just-launched app may not answer yet. Try again a few times.
            let tries = observerRetries[pid, default: 0]
            if tries < 5 {
                observerRetries[pid] = tries + 1
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                    MainActor.assumeIsolated { self?.observe(pid) }
                }
            }
            return
        }
        observerRetries[pid] = nil
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        observers[pid] = observer
    }

    fileprivate func axNotification(_ name: String, element: AXUIElement) {
        if name == kAXFocusedWindowChangedNotification || name == kAXMainWindowChangedNotification {
            let ref = AXRef(element: element)
            queue.async { [weak self] in
                guard let pid = ref.element.pid else { return }
                let id = ItemID(pid: pid, window: WindowEnumerator.windowNumber(of: ref.element))
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.windowFocused(id) }
                }
            }
        }
        scheduleRefresh()
    }

    // MARK: Actions

    /// Brings the window (or, for an app row, the app) to the front.
    public func focus(_ item: SwitcherItem) {
        if item.hasWindow { windowMRU.touch(item.id) }
        appMRU.touch(item.pid)
        let app = NSRunningApplication(processIdentifier: item.pid)
        if app?.isHidden == true { app?.unhide() }
        let element = elements[item.id].map(AXRef.init)
        let pid = item.pid
        let number = WindowEnumerator.isRealWindowNumber(item.id.window) ? item.id.window : 0
        let unminimize = item.isMinimized
        queue.async {
            if let element, unminimize {
                AXUIElementSetAttributeValue(element.element, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            }
            let fronted = PrivateAPI.bringToFront(pid: pid, windowNumber: number)
            if let element {
                AXUIElementSetAttributeValue(element.element, kAXMainAttribute as CFString, kCFBooleanTrue)
                AXUIElementPerformAction(element.element, kAXRaiseAction as CFString)
            }
            if !fronted {
                DispatchQueue.main.async {
                    _ = NSRunningApplication(processIdentifier: pid)?.activate(options: [.activateAllWindows])
                }
            }
        }
    }

    /// Presses the window's close button, like a click on the red button.
    public func close(_ item: SwitcherItem) {
        guard item.hasWindow, let element = elements[item.id].map(AXRef.init) else { return }
        queue.async {
            if let button = element.element.element(kAXCloseButtonAttribute) {
                AXUIElementPerformAction(button, kAXPressAction as CFString)
            }
        }
        windowMRU.remove(item.id)
        scheduleRefresh()
    }

    /// Asks the app to quit, like choosing Quit in its menu.
    public func quit(pid: Int32) {
        _ = NSRunningApplication(processIdentifier: pid)?.terminate()
    }
}

/// Carries an observer from the AX queue to the main actor.
private struct ObserverBox: @unchecked Sendable {
    let observer: AXObserver
}

private func axObserverCallback(observer: AXObserver, element: AXUIElement, notification: CFString,
                                refcon: UnsafeMutableRawPointer?) {
    guard let refcon else { return }
    let tracker = Unmanaged<WindowTracker>.fromOpaque(refcon).takeUnretainedValue()
    let name = notification as String
    // The observer's run loop source is on the main run loop.
    MainActor.assumeIsolated { tracker.axNotification(name, element: element) }
}
#endif

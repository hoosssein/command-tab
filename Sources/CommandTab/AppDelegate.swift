import AppKit
import SwitcherCore
import SwitcherKit

/// UI layer: starts everything and keeps it healthy (docs/kb/architecture.md, "Health check").
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let tracker = WindowTracker()
    let settings = SettingsWindowController()
    private(set) lazy var switcher = SwitcherController(tracker: tracker, config: settings.config)
    let statusBar = StatusBarController()
    let permission = PermissionWindowController()
    private var tap: EventTap?
    private var healthTimer: Timer?
    private var secureInputOn = false
    private var observers: [NSObjectProtocol] = []
    private var selfTest: SelfTest?

    var isSwitching: Bool { tap != nil }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        let osVersion = ProcessInfo.processInfo.operatingSystemVersionString
        Log.app.notice("Command Tab \(version, privacy: .public) started on macOS \(osVersion, privacy: .public)")
        NativeHotkeys.installExitHandlers()

        statusBar.onSettings = { [weak self] in self?.settings.show() }
        statusBar.onPermission = { [weak self] in self?.permission.show() }
        statusBar.setVisible(settings.config.showMenuBarIcon)
        settings.onChange = { [weak self] config in self?.configChanged(config) }
        settings.onRecording = { [weak self] recording in self?.switcher.isPaused = recording }

        observers.append(DistributedNotificationCenter.default().addObserver(
            forName: SingleInstance.showSettings, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                Log.app.notice("a second launch asked for Settings")
                self?.settings.show()
            }
        })

        healthCheck()
        if !AccessibilityPermission.isGranted {
            Log.app.notice("Accessibility permission is missing")
            permission.show()
        }
        healthTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.healthCheck() }
        }

        if let path = SelfTest.reportPath {
            selfTest = SelfTest(app: self, reportPath: path)
            selfTest?.run()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        NativeHotkeys.restore()
        Log.app.notice("quit; native shortcuts restored")
    }

    /// Opening the app again while it runs (Finder, Spotlight, Launchpad) opens Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settings.show()
        return false
    }

    // MARK: Health

    /// Every second: start or stop with the permission, and give the keys back to macOS during secure input.
    private func healthCheck() {
        let granted = AccessibilityPermission.isGranted
        statusBar.permissionMissing = !granted
        if !granted {
            if isSwitching {
                Log.app.notice("Accessibility permission was removed; stopping")
                stopSwitching()
                permission.show()
            }
            return
        }
        if !isSwitching {
            permission.close()
            startSwitching()
        }
        let secure = SecureInput.isOn
        if secure != secureInputOn {
            secureInputOn = secure
            Log.app.notice("secure input \(secure ? "on: native shortcuts back on" : "off", privacy: .public)")
            applyNativeHotkeys()
        }
    }

    private func startSwitching() {
        let tap = EventTap { [weak self] type, event in
            self?.switcher.handle(type: type, event: event) ?? false
        }
        guard tap.start() else {
            Log.app.error("cannot start the event tap; will try again")
            return
        }
        self.tap = tap
        tracker.start()
        applyNativeHotkeys()
    }

    private func stopSwitching() {
        switcher.endSession()
        tap?.stop()
        tap = nil
        tracker.stop()
        NativeHotkeys.restore()
    }

    /// Turns off the native shortcuts that use the same keys as an active shortcut, unless secure input is on.
    private func applyNativeHotkeys() {
        guard isSwitching, !secureInputOn else {
            NativeHotkeys.restore()
            return
        }
        let ids = KeyCodes.nativeHotKeyIDs(for: settings.config.activeTriggers)
        if ids.isEmpty {
            NativeHotkeys.restore()
        } else if !NativeHotkeys.disable(ids) {
            Log.app.error("cannot turn off the native app switcher; it may open together with Command Tab")
        }
    }

    private func configChanged(_ config: AppConfig) {
        switcher.apply(config)
        statusBar.setVisible(config.showMenuBarIcon)
        applyNativeHotkeys()
    }
}

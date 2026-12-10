import AppKit
import SwitcherCore
import SwitcherKit

/// UI layer: a smoke test for CI (docs/kb/architecture.md, "UI smoke test").
/// Run the app with `COMMANDTAB_SELFTEST=<report file>`. It uses sample rows (real app icons, fake windows),
/// sends keys through the real key router, checks the panel, writes a report and quits (0 = pass, 1 = fail).
/// Timeline (seconds after launch): 2 permission window · 3 ⌘⇥ · 3.6 checks · 4 moves · 5–7 light screenshot ·
/// 7.5 dark mode · 8–10 dark screenshot · 10.5 W closes a row · 11 Esc · 11.5 Settings · 12.5 quit.
/// Steps run one after another, never out of order: a step starts at its time or, if the main thread was busy,
/// 0.2 s after the step before it. Key commands run on the next main-queue turn, so checks after keys wait one turn.
@MainActor
final class SelfTest {
    static var reportPath: String? { ProcessInfo.processInfo.environment["COMMANDTAB_SELFTEST"] }

    private unowned let app: AppDelegate
    private let reportPath: String
    private var lines: [String] = []
    private var failures = 0
    private var steps: [(at: Double, action: @MainActor () -> Void)] = []
    private let start = Date()

    init(app: AppDelegate, reportPath: String) {
        self.app = app
        self.reportPath = reportPath
    }

    private var switcher: SwitcherController { app.switcher }

    private static let safari: Int32 = 900_001
    private static let terminal: Int32 = 900_002
    private static let finder: Int32 = 900_003
    private static let notes: Int32 = 900_004

    /// Safari's two titles share a long start, so the smart titles must cut it.
    static let sampleItems: [SwitcherItem] = [
        SwitcherItem(id: ItemID(pid: safari, window: 11), appName: "Safari", bundleID: "com.apple.Safari",
                     title: "GitHub – hoosssein/command-tab – Pull request 12: Show smart window titles in the switcher list and keep the selection",
                     stackOrder: 0),
        SwitcherItem(id: ItemID(pid: terminal, window: 21), appName: "Terminal", bundleID: "com.apple.Terminal",
                     title: "command-tab — swift test — 120×40", stackOrder: 1),
        SwitcherItem(id: ItemID(pid: safari, window: 12), appName: "Safari", bundleID: "com.apple.Safari",
                     title: "GitHub – hoosssein/command-tab – Issues – ⌘⇧ should move back in the window list while ⌘ is held",
                     stackOrder: 2),
        SwitcherItem(id: ItemID(pid: finder, window: 31), appName: "Finder", bundleID: "com.apple.finder",
                     title: "Downloads", stackOrder: 3),
        SwitcherItem(id: ItemID(pid: terminal, window: 22), appName: "Terminal", bundleID: "com.apple.Terminal",
                     title: "command-tab — log stream — 120×40", stackOrder: 4),
        SwitcherItem(id: ItemID(pid: notes, window: 41), appName: "Notes", bundleID: "com.apple.Notes",
                     title: "Ideas", isMinimized: true),
    ]

    func run() {
        log("screens: " + NSScreen.screens.map { NSStringFromRect($0.frame) }.joined(separator: ", "))
        step(2) {
            if AccessibilityPermission.isGranted {
                self.log("SKIP permission window: permission is already on")
            } else {
                self.expect(self.app.permission.isVisible, "permission window is visible")
                self.app.permission.close()
            }
        }
        step(3) {
            self.switcher.testItems = SelfTest.sampleItems
            self.switcher.testFrontmostPID = SelfTest.safari
            _ = self.switcher.handle(.modifiersChanged(.command))
            let swallowed = self.switcher.handle(.keyDown(code: KeyCodes.tab, key: .tab, modifiers: .command, isRepeat: false))
            self.expect(swallowed, "⌘⇥ is swallowed")
        }
        step(3.6) {
            let frame = self.switcher.panelFrame
            let onScreen = NSScreen.screens.contains { $0.frame.intersects(frame) }
            self.expect(self.switcher.panelIsVisible && onScreen && frame.width >= 300 && frame.height >= 100,
                        "panel visible: frame=\(NSStringFromRect(frame)) onScreen=\(onScreen)")
            self.expect(self.switcher.model.rows.count == SelfTest.sampleItems.count,
                        "rows: \(self.switcher.model.rows.count)")
            self.expect(self.switcher.model.selected == 1, "first selection is the previous window (row 1)")
            let shortened = self.switcher.model.rows.filter { $0.title.hasPrefix(TitleShortener.ellipsis) }.count
            self.expect(shortened >= 2, "smart titles: \(shortened) rows start with …")
        }
        step(4) {
            self.key(KeyCodes.tab, .tab)
            self.expectSelected(2, "Tab moves forward")
        }
        step(4.2) {
            _ = self.switcher.handle(.modifiersChanged([.command, .shift]))
            self.expectSelected(1, "Shift moves back")
        }
        step(4.4) {
            _ = self.switcher.handle(.modifiersChanged(.command))
            self.key(KeyCodes.down, .down)
            self.expectSelected(2, "↓ moves forward")
        }
        step(4.6) {
            self.key(KeyCodes.up, .up)
            self.key(KeyCodes.left, .left)
            self.expectSelected(0, "↑ and ← move back")
        }
        step(4.8) {
            self.key(KeyCodes.right, .right)
            self.expectSelected(1, "→ moves forward")
        }
        step(7.5) {
            NSApp.appearance = NSAppearance(named: .darkAqua)
            self.log("dark mode on")
        }
        step(10.5) {
            self.key(KeyCodes.ansiW, .w)
        }
        step(10.8) {
            self.expect(self.switcher.model.rows.count == SelfTest.sampleItems.count - 1, "W removes the window's row")
            self.expectSelected(1, "the next row is selected after W")
            self.key(KeyCodes.escape, .escape)
        }
        step(11.1) {
            self.expect(!self.switcher.panelIsVisible && !self.switcher.isOpen, "Esc closes the panel")
            _ = self.switcher.handle(.modifiersChanged([]))
            NSApp.appearance = nil
            // The second launch from CI may already have opened Settings; close it to test opening.
            self.app.settings.close()
            self.app.settings.show()
        }
        step(11.8) {
            self.expect(self.app.settings.isVisible, "Settings window opens")
        }
        step(12.5) { self.finish() }
        runNext()
    }

    private func key(_ code: UInt16, _ key: Key) {
        _ = switcher.handle(.keyDown(code: code, key: key, modifiers: .command, isRepeat: false))
        _ = switcher.handle(.keyUp(code: code, modifiers: .command))
    }

    private func step(_ seconds: Double, _ action: @escaping @MainActor () -> Void) {
        steps.append((seconds, action))
    }

    /// Runs the next step at its time (or now, if late), then lets queued commands run before the step after it.
    private func runNext() {
        guard !steps.isEmpty else { return }
        let next = steps.removeFirst()
        // At least 0.2 s apart, so the panel's show delay (100 ms) has passed even when a step is late.
        let wait = max(0.2, next.at - Date().timeIntervalSince(start))
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
            MainActor.assumeIsolated {
                next.action()
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self.runNext() }
                }
            }
        }
    }

    /// Key commands run on the next main-queue turn (FIFO), so the check is queued behind them.
    private func expectSelected(_ index: Int, _ name: String) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                self.expect(self.switcher.model.selected == index, "\(name): selected=\(self.switcher.model.selected)")
            }
        }
    }

    private func expect(_ ok: Bool, _ name: String) {
        log("\(ok ? "PASS" : "FAIL") \(name)")
        if !ok { failures += 1 }
    }

    private func log(_ line: String) {
        lines.append(line)
        print("SELFTEST " + line)
    }

    private func finish() {
        log(failures == 0 ? "RESULT pass" : "RESULT fail (\(failures))")
        try? lines.joined(separator: "\n").write(toFile: reportPath, atomically: true, encoding: .utf8)
        fflush(stdout)
        exit(failures == 0 ? 0 : 1)
    }
}

import XCTest
@testable import SwitcherCore

final class MRUListTests: XCTestCase {
    func testTouchMovesToFront() {
        var list = MRUList<Int>()
        list.touch(1)
        list.touch(2)
        list.touch(3)
        list.touch(1)
        XCTAssertEqual(list.keys, [1, 3, 2])
        XCTAssertEqual(list.rank(of: 3), 1)
        XCTAssertEqual(list.ranks, [1: 0, 3: 1, 2: 2])
    }

    func testSeedAppendsOnlyNewKeys() {
        var list = MRUList<Int>()
        list.touch(5)
        list.seed([1, 5, 2, 1])
        XCTAssertEqual(list.keys, [5, 1, 2])
    }

    func testRemoveAndCapacity() {
        var list = MRUList<Int>(capacity: 3)
        for i in 1...5 { list.touch(i) }
        XCTAssertEqual(list.keys, [5, 4, 3])
        list.remove(4)
        XCTAssertEqual(list.keys, [5, 3])
        list.removeAll { $0 > 4 }
        XCTAssertEqual(list.keys, [3])
    }
}

final class SelectionTests: XCTestCase {
    func testMoveWraps() {
        XCTAssertEqual(Selection.moved(0, by: -1, count: 3), 2)
        XCTAssertEqual(Selection.moved(2, by: 1, count: 3), 0)
        XCTAssertEqual(Selection.moved(1, by: 1, count: 3), 2)
        XCTAssertEqual(Selection.moved(0, by: 1, count: 0), 0)
    }

    func testAfterRemoval() {
        // Removing the selected row selects the row that took its place.
        XCTAssertEqual(Selection.afterRemoval(selected: 1, removed: [1], oldCount: 4), 1)
        // Removing the last row while it is selected selects the new last row.
        XCTAssertEqual(Selection.afterRemoval(selected: 3, removed: [3], oldCount: 4), 2)
        // Rows before the selection shift it up.
        XCTAssertEqual(Selection.afterRemoval(selected: 3, removed: [0, 1], oldCount: 4), 1)
        // Everything removed.
        XCTAssertEqual(Selection.afterRemoval(selected: 0, removed: [0], oldCount: 1), 0)
    }
}

final class ConfigTests: XCTestCase {
    func testDefaults() {
        let c = AppConfig.default
        XCTAssertEqual(c.showDelayMs, 100)
        XCTAssertEqual(c.maxVisibleRows, 10)
        XCTAssertTrue(c.showMenuBarIcon)
        XCTAssertEqual(c.shortcuts.map(\.id), ["all-windows", "app-windows"])
        XCTAssertEqual(c.shortcuts[0].keysText, "⌘ Tab")
        XCTAssertEqual(c.shortcuts[1].keysText, "⌘ `")
        XCTAssertTrue(c.shortcuts.allSatisfy { $0.onlyOpenWindows && $0.includeMinimized && $0.includeHiddenApps })
        XCTAssertEqual(c.activeTriggers.count, 2)
    }

    func testRoundTrip() throws {
        var c = AppConfig.default
        c.showDelayMs = 0
        var extra = ShortcutConfig.newShortcut()
        extra.onlyOpenWindows = false
        c.shortcuts.append(extra)
        let back = try ConfigStore.decode(ConfigStore.encode(c))
        XCTAssertEqual(back, c)
    }

    func testModifiersAreStoredAsNames() throws {
        let json = String(decoding: try ConfigStore.encode(.default), as: UTF8.self)
        XCTAssertTrue(json.contains("\"command\""), json)
    }

    func testMissingKeysUseDefaults() throws {
        let c = try ConfigStore.decode(Data("{\"showDelayMs\": 250}".utf8))
        XCTAssertEqual(c.showDelayMs, 250)
        XCTAssertEqual(c.shortcuts, AppConfig.default.shortcuts)
        let s = try ConfigStore.decode(Data("{\"shortcuts\": [{\"id\": \"x\", \"modifiers\": [\"option\"], \"keyCode\": 48}]}".utf8))
        XCTAssertEqual(s.shortcuts.count, 1)
        XCTAssertEqual(s.shortcuts[0].modifiers, .option)
        XCTAssertEqual(s.shortcuts[0].keyLabel, "Tab")
        XCTAssertTrue(s.shortcuts[0].onlyOpenWindows)
    }

    func testValuesAreClamped() throws {
        let c = try ConfigStore.decode(Data("{\"showDelayMs\": 99999, \"maxVisibleRows\": 1}".utf8))
        XCTAssertEqual(c.showDelayMs, 1000)
        XCTAssertEqual(c.maxVisibleRows, 4)
    }

    func testProblems() {
        var s = ShortcutConfig.allWindows
        XCTAssertNil(s.problem)
        s.modifiers = []
        XCTAssertNotNil(s.problem)
        s.modifiers = [.command, .shift]
        XCTAssertNotNil(s.problem)
        s.modifiers = .command
        s.keyCode = KeyCodes.escape
        s.keyLabel = "Esc"
        XCTAssertNotNil(s.problem)
        s.keyCode = 13
        s.keyLabel = "W"
        XCTAssertNotNil(s.problem)
        let config = AppConfig(shortcuts: [s])
        XCTAssertTrue(config.activeTriggers.isEmpty)
    }

    func testAppWindowsAlwaysOnlyOpenWindows() {
        var s = ShortcutConfig.appWindows
        s.onlyOpenWindows = false
        XCTAssertTrue(s.listOptions.onlyOpenWindows)
    }

    func testNativeHotKeys() {
        XCTAssertEqual(KeyCodes.nativeHotKeyIDs(for: AppConfig.default.activeTriggers), [1, 2, 6])
        let optTab = ShortcutTrigger(id: "a", modifiers: .option, keyCode: KeyCodes.tab)
        XCTAssertEqual(KeyCodes.nativeHotKeyIDs(for: [optTab]), [])
        XCTAssertEqual(KeyCodes.nativeHotKeyIDs(for: [ShortcutConfig.allWindows.trigger]), [1, 2])
    }
}

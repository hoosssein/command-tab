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

    func testMoveByRowKeepsTheColumnAndWraps() {
        // 3 columns, 8 items:  0 1 2 / 3 4 5 / 6 7
        XCTAssertEqual(Selection.movedByRow(1, by: 1, count: 8, columns: 3), 4)
        XCTAssertEqual(Selection.movedByRow(4, by: 1, count: 8, columns: 3), 7)
        XCTAssertEqual(Selection.movedByRow(7, by: 1, count: 8, columns: 3), 1)
        XCTAssertEqual(Selection.movedByRow(1, by: -1, count: 8, columns: 3), 7)
        XCTAssertEqual(Selection.movedByRow(3, by: -1, count: 8, columns: 3), 0)
    }

    func testMoveByRowGoesToTheLastItemOfAShortRow() {
        // 0 1 2 / 3 4 5 / 6 7: column 2 has no item in the last row.
        XCTAssertEqual(Selection.movedByRow(5, by: 1, count: 8, columns: 3), 7)
        XCTAssertEqual(Selection.movedByRow(2, by: -1, count: 8, columns: 3), 7)
    }

    func testMoveByRowWithOneRowMovesOneItem() {
        XCTAssertEqual(Selection.movedByRow(1, by: 1, count: 4, columns: 4), 2)
        XCTAssertEqual(Selection.movedByRow(0, by: -1, count: 4, columns: 6), 3)
        // A list is one column: a row is one item.
        XCTAssertEqual(Selection.movedByRow(2, by: 1, count: 3, columns: 1), 0)
        XCTAssertEqual(Selection.movedByRow(0, by: 1, count: 0, columns: 3), 0)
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

final class TileGridTests: XCTestCase {
    func testOneRowWhenTheyFit() {
        XCTAssertEqual(TileGrid.shape(count: 5, maxColumns: 8), GridShape(columns: 5, rows: 1))
        XCTAssertEqual(TileGrid.shape(count: 0, maxColumns: 8), GridShape(columns: 0, rows: 0))
    }

    func testRowsAreBalanced() {
        XCTAssertEqual(TileGrid.shape(count: 9, maxColumns: 8), GridShape(columns: 5, rows: 2))
        XCTAssertEqual(TileGrid.shape(count: 6, maxColumns: 3), GridShape(columns: 3, rows: 2))
        XCTAssertEqual(TileGrid.shape(count: 7, maxColumns: 1), GridShape(columns: 1, rows: 7))
    }

    func testFitting() {
        // 3 tiles of 100 with 10 between need 320.
        XCTAssertEqual(TileGrid.fitting(320, itemLength: 100, spacing: 10), 3)
        XCTAssertEqual(TileGrid.fitting(319, itemLength: 100, spacing: 10), 2)
        XCTAssertEqual(TileGrid.fitting(50, itemLength: 100, spacing: 10), 1)
    }
}

final class ConfigTests: XCTestCase {
    func testDefaults() {
        let c = AppConfig.default
        XCTAssertEqual(c.showDelayMs, 100)
        XCTAssertEqual(c.maxVisibleRows, 10)
        XCTAssertTrue(c.showMenuBarIcon)
        XCTAssertEqual(c.layout, .list)
        XCTAssertEqual(c.preview, .appIcon)
        XCTAssertEqual(c.shortcuts.map(\.id), ["all-windows", "app-windows"])
        XCTAssertEqual(c.shortcuts[0].keysText, "⌘ Tab")
        XCTAssertEqual(c.shortcuts[1].keysText, "⌘ `")
        XCTAssertTrue(c.shortcuts.allSatisfy { $0.onlyOpenWindows && $0.includeMinimized && $0.includeHiddenApps })
        XCTAssertEqual(c.activeTriggers.count, 2)
    }

    func testRoundTrip() throws {
        var c = AppConfig.default
        c.showDelayMs = 0
        c.layout = .horizontal
        c.preview = .screenshot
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

    func testLayoutAndPreviewKeys() throws {
        let c = try ConfigStore.decode(Data("{\"layout\": \"horizontal\", \"preview\": \"screenshot\"}".utf8))
        XCTAssertEqual(c.layout, .horizontal)
        XCTAssertEqual(c.preview, .screenshot)
        let json = String(decoding: try ConfigStore.encode(c), as: UTF8.self)
        XCTAssertTrue(json.contains("\"layout\" : \"horizontal\""), json)
        // Unknown values use the defaults and keep the other settings.
        let u = try ConfigStore.decode(Data("{\"layout\": \"cube\", \"preview\": 3, \"showDelayMs\": 0}".utf8))
        XCTAssertEqual(u.layout, .list)
        XCTAssertEqual(u.preview, .appIcon)
        XCTAssertEqual(u.showDelayMs, 0)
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

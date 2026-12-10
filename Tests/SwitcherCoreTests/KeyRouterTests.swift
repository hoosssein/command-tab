import XCTest
@testable import SwitcherCore

final class KeyRouterTests: XCTestCase {
    private let cmd: Modifiers = .command
    private let cmdShift: Modifiers = [.command, .shift]

    private func router() -> KeyRouter {
        KeyRouter(triggers: AppConfig.default.activeTriggers)
    }

    private func down(_ code: UInt16, _ key: Key, _ mods: Modifiers, repeat isRepeat: Bool = false) -> KeyEvent {
        .keyDown(code: code, key: key, modifiers: mods, isRepeat: isRepeat)
    }

    private let tab = (KeyCodes.tab, Key.tab)
    private let grave = (KeyCodes.grave, Key.aboveTab)

    func testCommandTabOpensAllWindowsAndSwallows() {
        var r = router()
        _ = r.handle(.modifiersChanged(cmd))
        let d = r.handle(down(tab.0, tab.1, cmd))
        XCTAssertEqual(d, KeyDecision(swallow: true, commands: [.open(shortcutID: "all-windows")]))
        XCTAssertTrue(r.isActive)
    }

    func testCommandGraveOpensAppWindows() {
        var r = router()
        let d = r.handle(down(grave.0, grave.1, cmd))
        XCTAssertEqual(d.commands, [.open(shortcutID: "app-windows")])
        XCTAssertTrue(d.swallow)
    }

    func testISOSectionKeyCountsAsKeyAboveTab() {
        var r = router()
        let d = r.handle(down(KeyCodes.normalized(KeyCodes.isoSection), .aboveTab, cmd))
        XCTAssertEqual(d.commands, [.open(shortcutID: "app-windows")])
    }

    func testTabAgainMovesForward() {
        var r = router()
        _ = r.handle(down(tab.0, tab.1, cmd))
        _ = r.handle(.keyUp(code: tab.0, modifiers: cmd))
        let d = r.handle(down(tab.0, tab.1, cmd))
        XCTAssertEqual(d, KeyDecision(swallow: true, commands: [.move(1)]))
    }

    func testHoldingTabRepeatsTheMove() {
        var r = router()
        _ = r.handle(down(tab.0, tab.1, cmd))
        XCTAssertEqual(r.handle(down(tab.0, tab.1, cmd, repeat: true)).commands, [.move(1)])
    }

    func testShiftAloneMovesBackOnlyWhenOpen() {
        var r = router()
        // Closed: ⌘⇧ does nothing and passes through.
        XCTAssertEqual(r.handle(.modifiersChanged(cmdShift)), .pass)
        _ = r.handle(.modifiersChanged(cmd))
        _ = r.handle(down(tab.0, tab.1, cmd))
        // Open: pressing Shift moves back once, and the modifier change still reaches the app.
        XCTAssertEqual(r.handle(.modifiersChanged(cmdShift)), KeyDecision(swallow: false, commands: [.move(-1)]))
        // Holding Shift does not move again.
        XCTAssertEqual(r.handle(.modifiersChanged(cmdShift)), .pass)
        // Releasing Shift does nothing.
        XCTAssertEqual(r.handle(.modifiersChanged(cmd)), .pass)
    }

    func testShiftTabMovesBackWhenOpen() {
        var r = router()
        _ = r.handle(down(tab.0, tab.1, cmd))
        _ = r.handle(.modifiersChanged(cmdShift))
        XCTAssertEqual(r.handle(down(tab.0, tab.1, cmdShift)).commands, [.move(-1)])
    }

    func testCommandShiftTabDoesNothingWhenClosed() {
        var r = router()
        _ = r.handle(.modifiersChanged(cmdShift))
        XCTAssertEqual(r.handle(down(tab.0, tab.1, cmdShift)), .pass)
        XCTAssertFalse(r.isActive)
    }

    func testReleasingCommandConfirmsAndPasses() {
        var r = router()
        _ = r.handle(down(tab.0, tab.1, cmd))
        XCTAssertEqual(r.handle(.modifiersChanged([])), KeyDecision(swallow: false, commands: [.confirm]))
        XCTAssertFalse(r.isActive)
    }

    func testKeyUpOfSwallowedKeyIsSwallowedEvenAfterRelease() {
        var r = router()
        _ = r.handle(down(tab.0, tab.1, cmd))
        _ = r.handle(.modifiersChanged([]))
        XCTAssertEqual(r.handle(.keyUp(code: tab.0, modifiers: [])), KeyDecision(swallow: true))
        // Only once.
        XCTAssertEqual(r.handle(.keyUp(code: tab.0, modifiers: [])), .pass)
    }

    func testOtherKeysPassWhenClosed() {
        var r = router()
        XCTAssertEqual(r.handle(down(KeyCodes.ansiW, .w, cmd)), .pass)
        XCTAssertEqual(r.handle(.keyUp(code: KeyCodes.ansiW, modifiers: cmd)), .pass)
        XCTAssertEqual(r.handle(down(KeyCodes.left, .left, cmd)), .pass)
        XCTAssertEqual(r.handle(down(tab.0, tab.1, [])), .pass)
        XCTAssertEqual(r.handle(down(tab.0, tab.1, [.command, .option])), .pass)
    }

    func testArrowsMove() {
        var r = router()
        _ = r.handle(down(tab.0, tab.1, cmd))
        XCTAssertEqual(r.handle(down(KeyCodes.left, .left, cmd)).commands, [.move(-1)])
        XCTAssertEqual(r.handle(down(KeyCodes.up, .up, cmd)).commands, [.moveRow(-1)])
        XCTAssertEqual(r.handle(down(KeyCodes.right, .right, cmd)).commands, [.move(1)])
        XCTAssertEqual(r.handle(down(KeyCodes.down, .down, cmd)).commands, [.moveRow(1)])
    }

    func testWClosesAndQQuitsWithoutRepeat() {
        var r = router()
        _ = r.handle(down(tab.0, tab.1, cmd))
        XCTAssertEqual(r.handle(down(KeyCodes.ansiW, .w, cmd)), KeyDecision(swallow: true, commands: [.closeWindow]))
        XCTAssertEqual(r.handle(down(KeyCodes.ansiW, .w, cmd, repeat: true)), KeyDecision(swallow: true))
        XCTAssertEqual(r.handle(down(KeyCodes.ansiQ, .q, cmd)), KeyDecision(swallow: true, commands: [.quitApp]))
        XCTAssertEqual(r.handle(down(KeyCodes.ansiQ, .q, cmd, repeat: true)), KeyDecision(swallow: true))
        XCTAssertTrue(r.isActive, "close and quit keep the switcher open")
    }

    func testEscapeCancels() {
        var r = router()
        _ = r.handle(down(tab.0, tab.1, cmd))
        XCTAssertEqual(r.handle(down(KeyCodes.escape, .escape, cmd)), KeyDecision(swallow: true, commands: [.cancel]))
        XCTAssertFalse(r.isActive)
        // The ⌘ release after Esc does nothing.
        XCTAssertEqual(r.handle(.modifiersChanged([])), .pass)
    }

    func testReturnConfirms() {
        var r = router()
        _ = r.handle(down(tab.0, tab.1, cmd))
        XCTAssertEqual(r.handle(down(KeyCodes.returnKey, .enter, cmd)).commands, [.confirm])
        XCTAssertFalse(r.isActive)
    }

    func testOtherKeysAreSwallowedWhenOpen() {
        var r = router()
        _ = r.handle(down(tab.0, tab.1, cmd))
        XCTAssertEqual(r.handle(down(8, .other, cmd)), KeyDecision(swallow: true))
        XCTAssertEqual(r.handle(.keyUp(code: 8, modifiers: cmd)), KeyDecision(swallow: true))
    }

    func testMissedReleaseConfirmsAndPassesTheKey() {
        var r = router()
        _ = r.handle(down(tab.0, tab.1, cmd))
        XCTAssertEqual(r.handle(down(8, .other, [])), KeyDecision(swallow: false, commands: [.confirm]))
        XCTAssertFalse(r.isActive)
    }

    func testEndStopsTheSession() {
        var r = router()
        _ = r.handle(down(tab.0, tab.1, cmd))
        r.end()
        XCTAssertFalse(r.isActive)
        XCTAssertEqual(r.handle(.modifiersChanged([])), .pass)
    }

    func testCustomShortcutWithOption() {
        var r = KeyRouter(triggers: [ShortcutTrigger(id: "opt-space", modifiers: .option, keyCode: KeyCodes.space)])
        XCTAssertEqual(r.handle(down(tab.0, tab.1, cmd)), .pass)
        XCTAssertEqual(r.handle(down(KeyCodes.space, .other, .option)).commands, [.open(shortcutID: "opt-space")])
        // The trigger key and Tab both move.
        XCTAssertEqual(r.handle(down(KeyCodes.space, .other, .option)).commands, [.move(1)])
        XCTAssertEqual(r.handle(down(tab.0, tab.1, .option)).commands, [.move(1)])
        // Releasing ⌥ confirms.
        XCTAssertEqual(r.handle(.modifiersChanged([])).commands, [.confirm])
    }

    func testTwoHeldModifiersReleaseOneConfirms() {
        var r = KeyRouter(triggers: [ShortcutTrigger(id: "x", modifiers: [.command, .option], keyCode: KeyCodes.tab)])
        XCTAssertEqual(r.handle(down(tab.0, tab.1, [.command, .option])).commands, [.open(shortcutID: "x")])
        XCTAssertEqual(r.handle(.modifiersChanged(.command)).commands, [.confirm])
    }

    func testFirstOfTwoEqualShortcutsWins() {
        var a = ShortcutConfig.allWindows
        a.id = "first"
        var b = ShortcutConfig.allWindows
        b.id = "second"
        let config = AppConfig(shortcuts: [a, b])
        XCTAssertEqual(config.activeTriggers.map(\.id), ["first"])
        XCTAssertEqual(config.duplicate(of: "second"), "All windows")
        XCTAssertNil(config.duplicate(of: "first"))
    }
}

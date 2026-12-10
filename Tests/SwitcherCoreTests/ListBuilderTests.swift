import XCTest
@testable import SwitcherCore

final class ListBuilderTests: XCTestCase {
    private func window(_ pid: Int32, _ number: UInt32, minimized: Bool = false, hidden: Bool = false,
                        stack: Int? = nil) -> SwitcherItem {
        SwitcherItem(id: ItemID(pid: pid, window: number), appName: "App\(pid)", title: "W\(number)",
                     isMinimized: minimized, isAppHidden: hidden, stackOrder: stack)
    }

    private func ids(_ items: [SwitcherItem]) -> [UInt32] { items.map(\.id.window) }

    func testMRUOrderComesFirst() {
        let windows = [window(1, 10), window(1, 11), window(2, 20)]
        var mru = MRUList<ItemID>()
        mru.touch(ItemID(pid: 1, window: 10))
        mru.touch(ItemID(pid: 2, window: 20))
        mru.touch(ItemID(pid: 1, window: 11))
        let list = ListBuilder.allWindows(windows: windows, windowMRU: mru, appMRU: MRUList(), options: ListOptions())
        XCTAssertEqual(ids(list), [11, 20, 10])
    }

    func testUnknownWindowsFollowStackThenAppThenMinimized() {
        let windows = [
            window(3, 30, minimized: true),
            window(2, 20),
            window(1, 10, stack: 1),
            window(1, 11, stack: 0),
        ]
        var mru = MRUList<ItemID>()
        mru.touch(ItemID(pid: 2, window: 20))
        var apps = MRUList<Int32>()
        apps.seed([2, 1, 3])
        let list = ListBuilder.allWindows(windows: windows, windowMRU: mru, appMRU: apps, options: ListOptions())
        XCTAssertEqual(ids(list), [20, 11, 10, 30])
    }

    func testFilters() {
        let windows = [window(1, 10), window(1, 11, minimized: true), window(2, 20, hidden: true)]
        let noMin = ListOptions(includeMinimized: false)
        XCTAssertEqual(ids(ListBuilder.allWindows(windows: windows, windowMRU: MRUList(), appMRU: MRUList(), options: noMin)), [10, 20])
        let noHidden = ListOptions(includeHiddenApps: false)
        XCTAssertEqual(ids(ListBuilder.allWindows(windows: windows, windowMRU: MRUList(), appMRU: MRUList(), options: noHidden)), [10, 11])
    }

    func testAppsWithoutWindowsAreNeverListedByDefault() {
        let windows = [window(1, 10)]
        let apps = [SwitcherItem.appEntry(pid: 1, appName: "A", bundleID: nil, isHidden: false),
                    SwitcherItem.appEntry(pid: 2, appName: "B", bundleID: nil, isHidden: false)]
        let list = ListBuilder.allWindows(windows: windows, apps: apps, windowMRU: MRUList(), appMRU: MRUList(),
                                          options: ListOptions())
        XCTAssertEqual(list.map(\.id), [ItemID(pid: 1, window: 10)])
    }

    func testAppsWithoutWindowsComeLastWhenTurnedOn() {
        let windows = [window(1, 10)]
        let apps = [SwitcherItem.appEntry(pid: 1, appName: "A", bundleID: nil, isHidden: false),
                    SwitcherItem.appEntry(pid: 2, appName: "B", bundleID: nil, isHidden: false),
                    SwitcherItem.appEntry(pid: 3, appName: "C", bundleID: nil, isHidden: true)]
        var appMRU = MRUList<Int32>()
        appMRU.seed([3, 2, 1])
        let all = ListBuilder.allWindows(windows: windows, apps: apps, windowMRU: MRUList(), appMRU: appMRU,
                                         options: ListOptions(onlyOpenWindows: false))
        XCTAssertEqual(all.map(\.id), [ItemID(pid: 1, window: 10), .app(3), .app(2)])
        let noHidden = ListBuilder.allWindows(windows: windows, apps: apps, windowMRU: MRUList(), appMRU: appMRU,
                                              options: ListOptions(onlyOpenWindows: false, includeHiddenApps: false))
        XCTAssertEqual(noHidden.map(\.id), [ItemID(pid: 1, window: 10), .app(2)])
    }

    func testAppWindowsUsesFrontmostApp() {
        let windows = [window(1, 10), window(2, 20), window(2, 21)]
        var mru = MRUList<ItemID>()
        mru.touch(ItemID(pid: 2, window: 20))
        mru.touch(ItemID(pid: 2, window: 21))
        let list = ListBuilder.appWindows(windows: windows, frontmostPID: 2, windowMRU: mru, appMRU: MRUList(),
                                          options: ListOptions())
        XCTAssertEqual(ids(list), [21, 20])
    }

    func testAppWindowsFallsBackToLastAppWithWindows() {
        // App 5 is frontmost but has no window (for example Finder with all windows closed).
        let windows = [window(1, 10), window(2, 20)]
        var apps = MRUList<Int32>()
        apps.seed([5, 2, 1])
        let list = ListBuilder.appWindows(windows: windows, frontmostPID: 5, windowMRU: MRUList(), appMRU: apps,
                                          options: ListOptions())
        XCTAssertEqual(ids(list), [20])
    }

    func testAppWindowsSkipsAppWhoseWindowsAreFilteredOut() {
        let windows = [window(1, 10, minimized: true), window(2, 20)]
        var apps = MRUList<Int32>()
        apps.seed([1, 2])
        let list = ListBuilder.appWindows(windows: windows, frontmostPID: 1, windowMRU: MRUList(), appMRU: apps,
                                          options: ListOptions(includeMinimized: false))
        XCTAssertEqual(ids(list), [20])
    }

    func testAppWindowsEmptyWhenNoWindows() {
        XCTAssertTrue(ListBuilder.appWindows(windows: [], frontmostPID: 1, windowMRU: MRUList(), appMRU: MRUList(),
                                             options: ListOptions()).isEmpty)
    }

    func testInitialSelection() {
        let items = [window(1, 10), window(2, 20)]
        XCTAssertEqual(ListBuilder.initialSelection(items: items, frontmostPID: 1), 1, "skip the current window")
        XCTAssertEqual(ListBuilder.initialSelection(items: items, frontmostPID: 9), 0, "frontmost app has no window")
        XCTAssertEqual(ListBuilder.initialSelection(items: [window(1, 10)], frontmostPID: 1), 0)
        XCTAssertEqual(ListBuilder.initialSelection(items: [], frontmostPID: 1), 0)
        let minimizedFirst = [window(1, 10, minimized: true), window(2, 20)]
        XCTAssertEqual(ListBuilder.initialSelection(items: minimizedFirst, frontmostPID: 1), 0)
    }
}

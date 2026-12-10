import XCTest
@testable import SwitcherCore

final class TitleShortenerTests: XCTestCase {
    /// Fits when at most `n` characters.
    private func fits(_ n: Int) -> (String) -> Bool { { $0.count <= n } }

    func testFullTitleWhenItFits() {
        let titles = ["GitHub – command-tab – Pull request 12", "GitHub – command-tab – Issues"]
        XCTAssertEqual(TitleShortener.shorten(titles[0], siblings: titles, fits: fits(100)), titles[0])
    }

    func testSharedStartIsCutAtWordBoundary() {
        let titles = ["GitHub – command-tab – Pull request 12", "GitHub – command-tab – Issues"]
        XCTAssertEqual(TitleShortener.shorten(titles[0], siblings: titles, fits: fits(20)), "…Pull request 12")
        XCTAssertEqual(TitleShortener.shorten(titles[1], siblings: titles, fits: fits(20)), "…Issues")
    }

    func testCutStopsAtSeparatorInsideAWord() {
        // Shared start is "Project A — file"; the cut goes back to "Project A — ".
        let titles = ["Project A — file1.swift", "Project A — file2.swift"]
        XCTAssertEqual(TitleShortener.shorten(titles[0], siblings: titles, fits: fits(15)), "…file1.swift")
    }

    func testMostSimilarSiblingWins() {
        let titles = ["Docs – Team – Plan for Q3", "Docs – Team – Plan for Q4", "Docs – Other"]
        XCTAssertEqual(TitleShortener.shorten(titles[0], siblings: titles, fits: fits(12)), "…Q3")
        XCTAssertEqual(TitleShortener.shorten(titles[2], siblings: titles, fits: fits(10)), "…Other")
    }

    func testSharedEndIsCutWhenStillTooLong() {
        let titles = ["Inbox (3) — Mail — Google Chrome", "Calendar — Week 50 — Google Chrome"]
        // No shared start; the shared end " — Google Chrome" is cut.
        XCTAssertEqual(TitleShortener.shorten(titles[0], siblings: titles, fits: fits(20)), "Inbox (3) — Mail…")
    }

    func testBothEndsCut() {
        let titles = ["Repo – main.swift – Edited – Xcode", "Repo – util.swift – Edited – Xcode"]
        XCTAssertEqual(TitleShortener.shorten(titles[0], siblings: titles, fits: fits(15)), "…main.swift…")
    }

    func testShortSharedStartIsKept() {
        let titles = ["A – first very long window title here", "A – second very long window title"]
        // "A – " is only 4 characters with the space: allowed. "A –" (3) would not be.
        XCTAssertEqual(TitleShortener.shorten(titles[0], siblings: titles, fits: fits(10)),
                       "…first very long window title here")
        let tiny = ["ab cdefghijklmnop", "ab xyzxyzxyzxyz"]
        XCTAssertEqual(TitleShortener.shorten(tiny[0], siblings: tiny, fits: fits(5)), tiny[0])
    }

    func testNoSiblingsOrIdenticalTitlesStayAsTheyAre() {
        let title = "A very long title that does not fit"
        XCTAssertEqual(TitleShortener.shorten(title, siblings: [title], fits: fits(5)), title)
        XCTAssertEqual(TitleShortener.shorten(title, siblings: [title, title], fits: fits(5)), title)
        XCTAssertEqual(TitleShortener.shorten(title, siblings: [], fits: fits(5)), title)
    }

    func testTitleThatIsAPrefixOfAnotherIsKept() {
        let titles = ["Notes – Ideas", "Notes – Ideas – Draft 2"]
        XCTAssertEqual(TitleShortener.shorten(titles[0], siblings: titles, fits: fits(5)), titles[0])
        XCTAssertEqual(TitleShortener.shorten(titles[1], siblings: titles, fits: fits(10)), "…Draft 2")
    }

    func testOnlyTitlesOfTheSameAppAreCompared() {
        let titles = ["Shared start – one", "Shared start – two"]
        let out = TitleShortener.displayTitles(titles, groups: [1, 2], fits: fits(10))
        XCTAssertEqual(out, titles)
        let same = TitleShortener.displayTitles(titles, groups: [1, 1], fits: fits(10))
        XCTAssertEqual(same, ["…one", "…two"])
    }

    func testEmptyTitle() {
        XCTAssertEqual(TitleShortener.shorten("", siblings: ["x"], fits: fits(0)), "")
    }
}

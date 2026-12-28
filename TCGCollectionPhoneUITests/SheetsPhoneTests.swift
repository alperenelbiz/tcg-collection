import XCTest

/// The sheets on a narrower iPhone (`-phoneWidth 375`) and at the largest text: everything inside the screen's sides, nothing
/// beside something it has no room beside, and every button within reach.
final class SheetsPhoneTests: PhoneUITestCase {
    private static let largestText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    private static let kaisa = "kai sa rebel"

    private func write(_ json: String, root: URL) throws {
        let folder = root.appending(path: "user", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(json.utf8).write(to: folder.appending(path: "riftbound.json"))
    }

    private func tapWhenReady(_ app: XCUIApplication, _ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = element(app, identifier)
        XCTAssertTrue(waitUntil(timeout: 30) { button.exists && button.isHittable }, "\(identifier) is not ready", file: file, line: line)
        button.tap()
    }

    /// Scrolled into reach, and between the sides of the screen, `width` wide.
    private func check(_ app: XCUIApplication, _ identifiers: [String], width: CGFloat? = nil, file: StaticString = #filePath, line: UInt = #line) {
        let screen = app.windows.firstMatch.frame, inset = (screen.width - (width ?? screen.width)) / 2
        for identifier in identifiers {
            let part = element(app, identifier)
            for _ in 0..<12 where !(part.exists && part.isHittable) { app.swipeUp(velocity: .slow) }
            XCTAssertTrue(part.exists && part.isHittable, "\(identifier) is out of reach", file: file, line: line)
            XCTAssertGreaterThanOrEqual(part.frame.minX, inset - 0.5, "\(identifier) \(part.frame)", file: file, line: line)
            XCTAssertLessThanOrEqual(part.frame.maxX, screen.width - inset + 0.5, "\(identifier) \(part.frame)", file: file, line: line)
        }
    }

    /// One word on one line: at the largest text a line of a button is 70 pt at most.
    private func checkWhole(_ app: XCUIApplication, _ identifiers: [String], file: StaticString = #filePath, line: UInt = #line) {
        for identifier in identifiers {
            XCTAssertLessThan(element(app, identifier).frame.height, 80, "\(identifier) is broken in two", file: file, line: line)
        }
    }

    func testSettingsAndQuickAddOnANarrowPhone() {
        let app = launch(extra: ["-screen", "collection", "-phoneWidth", "375"])
        openProfile(app)
        openSettingsPage(app, "games")
        let player = app.switches["profile-player-riftbound"].firstMatch, collector = app.switches["profile-collector-riftbound"].firstMatch
        XCTAssertEqual(player.frame.midY, collector.frame.midY, accuracy: 1, "the roles have room side by side")
        shot("narrow-settings")
        check(app, ["profile-followed-riftbound", "profile-collector-riftbound", "settings-note"], width: 375)
        goBack(app)
        openSettingsPage(app, "catalog")
        check(app, ["settings-refresh", "settings-rebuild", "catalog-download-history"], width: 375)
        goBack(app)
        closeProfile(app)
        tapWhenReady(app, "quick-add-open")
        let set = app.buttons["quick-add-set"].firstMatch, foil = app.buttons["quick-add-finish-Foil"].firstMatch
        XCTAssertTrue(waitUntil(timeout: 60) { set.exists && set.isEnabled && foil.exists }, "Quick Add stays off")
        XCTAssertEqual(set.frame.midY, foil.frame.midY, accuracy: 1, "set \(set.frame), Foil \(foil.frame)")
        shot("narrow-quick-add")
        check(app, ["quick-add-undo", "quick-add-done", "quick-add-set", "quick-add-finish-Foil", "quick-add-add"], width: 375)
        XCTAssertGreaterThan(element(app, "quick-add-done").frame.maxX - element(app, "quick-add-undo").frame.minX, 330)
    }

    func testSettingsAtTheLargestText() {
        let app = launch(extra: ["-screen", "collection"] + Self.largestText)
        openProfile(app)
        openSettingsPage(app, "games")
        let player = app.switches["profile-player-magic-the-gathering"].firstMatch
        let collector = app.switches["profile-collector-magic-the-gathering"].firstMatch
        XCTAssertGreaterThanOrEqual(collector.frame.minY, player.frame.maxY - 1, "\(player.frame), \(collector.frame)")
        shot("largest-settings")
        check(app, ["profile-followed-cyberpunk", "settings-note"])
        goBack(app)
        openSettingsPage(app, "folder")
        check(app, ["settings-choose-folder"])
        goBack(app)
        openSettingsPage(app, "catalog")
        check(app, ["settings-refresh"])
        let refresh = element(app, "settings-refresh"), rebuild = element(app, "settings-rebuild")
        XCTAssertGreaterThanOrEqual(rebuild.frame.minY, refresh.frame.maxY, "\(refresh.frame), \(rebuild.frame)")
        shot("largest-settings-catalog")
        check(app, ["settings-rebuild", "catalog-download-history"])
        goBack(app)
        check(app, ["status-line"])
    }

    func testNewDeckAtTheLargestText() {
        let app = launch(extra: ["-screen", "decks"] + Self.largestText)
        tapWhenReady(app, "sidebar-new-deck")
        XCTAssertTrue(element(app, "new-deck-sheet").waitForExistence(timeout: 10), "no New Deck")
        shot("largest-new-deck")
        check(app, ["new-deck-name", "new-deck-paste", "new-deck-cancel", "new-deck-create"])
        element(app, "new-deck-paste").tap()
        XCTAssertTrue(element(app, "paste-sheet").waitForExistence(timeout: 10), "no paste sheet")
        shot("largest-paste")
        check(app, ["paste-cancel", "paste-read"])
        checkWhole(app, ["paste-cancel", "paste-read"])
    }

    func testImportAtTheLargestText() throws {
        let path = Self.fixturesDirectory.appending(path: "collection-riftbound.csv").path
        let app = launch(extra: ["-importCSV", path] + Self.largestText, prepare: { root in
            try self.write(#"""
                {"version": 1, "collection": [{"productID": 721334, "finish": "Foil", "count": 1, "condition": "", "name": "Dockside Lock-Up"},
                                              {"productID": 555, "finish": "Normal", "count": 2, "condition": "", "name": "Only Here"}]}
                """#, root: root)
        })
        XCTAssertTrue(element(app, "import-new-riftbound").waitForExistence(timeout: 60), "no comparison")
        shot("largest-import")
        check(app, ["import-cancel", "import-apply", "import-count-722282-Normal", "import-count-721334-Foil", "import-missing-all-riftbound",
                    "import-remove-555-Normal", "import-count-555-Normal", "import-skipped"])
        shot("largest-import-end")
    }

    func testSharingAtTheLargestText() throws {
        let deck = { (id: String, name: String, count: Int) in
            #"{"id":"\#(id)","name":"\#(name)","format":"standard","active":true,"cards":[{"cardKey":"\#(Self.kaisa)","name":"Kai'Sa, Rebel","section":"main","count":\#(count)}]}"#
        }
        let app = launch(extra: ["-screen", "wanted"] + Self.largestText, prepare: { root in
            try self.write(#"""
                {"version": 1, "collection": [{"productID": 721337, "finish": "Normal", "count": 1, "condition": "", "name": "Kai'Sa, Rebel"}],
                 "decks": [\#(deck("a", "Wind", 1)), \#(deck("b", "Cheap", 1))]}
                """#, root: root)
        })
        tapWhenReady(app, "wanted-more")
        tapWhenReady(app, "wanted-decisions")
        XCTAssertTrue(element(app, "sharing-sheet").waitForExistence(timeout: 10), "no sharing sheet")
        shot("largest-sharing")
        check(app, ["sharing-share-all", "sharing-buy-all", "sharing-cancel", "sharing-done", "sharing-share-\(Self.kaisa)", "sharing-buy-\(Self.kaisa)"])
        checkWhole(app, ["sharing-cancel", "sharing-done", "sharing-share-\(Self.kaisa)", "sharing-buy-\(Self.kaisa)"])
        let share = app.buttons["sharing-share-\(Self.kaisa)"].firstMatch
        share.tap()
        XCTAssertTrue(waitUntil(timeout: 5) { share.isSelected && self.element(app, "sharing-done").isEnabled }, "the choice was not taken")
        shot("largest-sharing-chosen")
    }

    /// A gallery and a card's page: nothing leaves the screen, and what has no room beside something stands under it.
    func testAGalleryAndACardPageAtTheLargestText() throws {
        let app = launch(game: "yu-gi-oh", extra: ["-screen", "all-cards"] + Self.largestText, prepare: { root in
            let folder = root.appending(path: "user", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(#"""
                {"version": 1, "collection": [{"productID": 719834, "finish": "1st Edition", "count": 2, "condition": "", "name": "Swiftwind Panther Warrior"}],
                 "wanted": [{"cardKey": "swiftwind panther warrior", "name": "Swiftwind Panther Warrior", "count": 1}],
                 "decks": [{"id": "a", "name": "Wind", "format": "standard", "active": true, "cards": [
                     {"cardKey": "swiftwind panther warrior", "name": "Swiftwind Panther Warrior", "section": "main", "count": 1}]}]}
                """#.utf8).write(to: folder.appending(path: "yu-gi-oh.json"))
            try self.writePinPrices(in: root)
        })
        let cell = app.buttons["card-cell-swiftwind panther warrior"].firstMatch
        XCTAssertTrue(waitUntil(timeout: 60) { cell.exists && cell.isHittable }, "no cell")
        shot("largest-gallery")
        cell.tap()
        XCTAssertTrue(element(app, "card-panel-page").waitForExistence(timeout: 10), "no card sheet")
        check(app, ["card-panel-page"])
        element(app, "card-panel-page").tap()
        XCTAssertTrue(element(app, "card-page").waitForExistence(timeout: 10), "no card page")
        XCTAssertTrue(element(app, "count-plus-1st Edition").waitForExistence(timeout: 20), "no finish")
        check(app, ["card-title", "card-facts-line", "open-tcgplayer"])
        shot("largest-card-page")
        check(app, ["card-finish-1st Edition", "count-plus-1st Edition", "sale-plus-1st Edition"])
        shot("largest-card-page-counts")
        check(app, ["wanted-plus", "wanted-pin"])
        shot("largest-card-page-wanted")
        check(app, ["deck-line-printing-a-main", "deck-line-plus-a-main", "card-add-to-deck"])
        shot("largest-card-page-decks")
        app.swipeUp()
        shot("largest-card-page-history")
        for _ in 0..<4 { app.swipeUp() }
        shot("largest-card-page-end")
    }
}

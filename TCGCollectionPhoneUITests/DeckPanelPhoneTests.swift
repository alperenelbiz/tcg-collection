import XCTest

/// Efficiency step 6: the deck summary on the deck page, and "Add cards" with the deck in a panel at the bottom. The fixture
/// catalog's Riftbound cards: Kai'Sa, Rebel; Dockside Lock-Up; Calm Rune (a basic rune, never missing).
final class DeckPanelPhoneTests: PhoneUITestCase {
    private static let deck = """
        {"version": 1, "collection": [],
         "decks": [{"id": "rb1", "name": "Wind", "format": "standard", "active": true,
                    "cards": [{"cardKey": "kai sa rebel", "name": "Kai'Sa, Rebel", "section": "main", "count": 2},
                              {"cardKey": "calm rune", "name": "Calm Rune", "section": "runes", "count": 1}]}]}
        """
    private static let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    private static let smallest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXS"]

    private func launchDeck(extra: [String] = [], user content: String = deck) -> XCUIApplication {
        let app = launch(extra: ["-screen", "deck:rb1"] + extra, prepare: { root in
            let user = root.appending(path: "user", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
            try Data(content.utf8).write(to: user.appending(path: "riftbound.json"))
        })
        XCTAssertTrue(element(app, "deck-screen").waitForExistence(timeout: 30), "no deck page")
        return app
    }

    private func tapWhenReady(_ app: XCUIApplication, _ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(app, identifier).firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 30), "no \(identifier)", file: file, line: line)
        XCTAssertTrue(waitUntil(timeout: 20) { target.isEnabled && target.isHittable }, "\(identifier) is off", file: file, line: line)
        target.tap()
    }

    /// The deck page → "Add cards", once the search has its cells.
    private func openSearch(_ app: XCUIApplication) {
        let add = app.buttons["deck-add-cards"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 30), "no Add cards")
        XCTAssertEqual(add.label, "Add a card")
        XCTAssertGreaterThanOrEqual(add.frame.height, 43.5, "Add a card is no touch target")
        tapWhenReady(app, "deck-add-cards")
        XCTAssertTrue(element(app, "deck-add-screen").waitForExistence(timeout: 10), "no deck search")
        XCTAssertTrue(app.buttons["card-cell-calm rune"].firstMatch.waitForExistence(timeout: 30), "no cells")
        XCTAssertTrue(top(app).waitForExistence(timeout: 10), "no deck panel")
    }

    /// What VoiceOver says of a result's `+`.
    private func inDeck(_ app: XCUIApplication, _ key: String) -> String? { app.buttons["deck-add-plus-\(key)"].firstMatch.value as? String }

    private func top(_ app: XCUIApplication) -> XCUIElement { element(app, "deck-panel-top").firstMatch }

    private func assertPanel(_ app: XCUIApplication, _ prefix: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(waitUntil(timeout: 10) { self.top(app).label.hasPrefix(prefix) }, top(app).label, file: file, line: line)
    }

    private func storedCounts() -> [String: Int] {
        guard let file = root?.appending(path: "user/riftbound.json"), let data = try? Data(contentsOf: file),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cards = (object["decks"] as? [[String: Any]])?.first?["cards"] as? [[String: Any]] else { return [:] }
        return Dictionary(cards.map { ("\($0["cardKey"] ?? "")|\($0["section"] ?? "")", $0["count"] as? Int ?? -1) }, uniquingKeysWith: +)
    }

    /// `+` in the search: the panel follows, the message stands above it, Undo takes the copy back. The panel opens, a count
    /// in it changes the deck, and it closes.
    func testTheDeckFollowsInItsPanel() {
        let app = launchDeck()
        openSearch(app)
        assertPanel(app, "3 cards, 53 to go")
        let tabBar = app.tabBars.firstMatch.frame
        XCTAssertLessThanOrEqual(top(app).frame.maxY, tabBar.minY + 0.5, "the closed panel is under the tab bar")
        shot("deck-panel-01-closed")

        tapWhenReady(app, "deck-add-plus-dockside lock up")
        assertPanel(app, "4 cards, 52 to go")
        let message = element(app, "change-message").firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 5), "no message")
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        shot("deck-panel-02-message")
        if message.exists {
            XCTAssertLessThanOrEqual(message.frame.maxY, top(app).frame.minY + 0.5, "the message lies over the panel")
        }
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedCounts()["dockside lock up|main"] == 1 }, "\(storedCounts())")
        tapWhenReady(app, "deck-undo")
        assertPanel(app, "3 cards, 53 to go")
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedCounts()["dockside lock up|main"] == nil }, "\(storedCounts())")

        top(app).tap()
        let plus = app.buttons["deck-cell-plus-kai sa rebel-main"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 10), "the open panel has no cards")
        XCTAssertTrue(waitUntil(timeout: 5) { plus.isHittable })
        shot("deck-panel-03-open")
        plus.tap()
        assertPanel(app, "4 cards, 52 to go")
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedCounts()["kai sa rebel|main"] == 3 }, "\(storedCounts())")
        XCTAssertFalse(message.exists, "the message lies over the open panel")
        tapWhenReady(app, "deck-undo")
        assertPanel(app, "3 cards, 53 to go")
        XCTAssertTrue(message.waitForExistence(timeout: 5), "the open panel hides what was undone")
        XCTAssertFalse(app.buttons["deck-undo"].firstMatch.isEnabled, "Undo reaches past the deck's own screens")

        // A drag on its top closes it, and opens it again.
        drag(app, by: 500)
        XCTAssertTrue(waitUntil(timeout: 10) { !plus.exists }, "a drag down leaves the panel open: \(top(app).frame)")
        drag(app, by: -400)
        XCTAssertTrue(waitUntil(timeout: 10) { plus.exists && plus.isHittable }, "a drag up opens nothing")
    }

    private func drag(_ app: XCUIApplication, by height: CGFloat) {
        let start = top(app).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: height)))
    }

    /// The card sheet over the search and over the open panel; the keyboard with one line of the deck above it.
    func testTheSheetAndTheKeyboardShareTheBottom() {
        let app = launchDeck()
        openSearch(app)
        app.buttons["card-cell-dockside lock up"].firstMatch.tap()
        let sheet = element(app, "card-panel")
        XCTAssertTrue(sheet.waitForExistence(timeout: 10), "a press on a picture opens no sheet")
        XCTAssertTrue(app.buttons["deck-add-plus-dockside lock up"].firstMatch.exists)
        shot("deck-panel-04-sheet")
        app.buttons["card-panel-close"].firstMatch.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !sheet.exists })

        top(app).tap()
        let row = app.buttons["deck-cell-kai sa rebel-main"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(waitUntil(timeout: 5) { row.isHittable })
        row.tap()
        XCTAssertTrue(sheet.waitForExistence(timeout: 10), "a press on a card of the panel opens no sheet")
        shot("deck-panel-05-sheet-over-open")
        app.buttons["card-panel-page"].firstMatch.tap()
        XCTAssertTrue(element(app, "card-page").waitForExistence(timeout: 10), "no card page")
        XCTAssertFalse(top(app).exists, "the panel lies over a card page")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(row.waitForExistence(timeout: 10), "the panel did not stay open")
        top(app).tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !row.exists })
        // The message keeps clear of the panel after Back too.
        tapWhenReady(app, "deck-add-plus-calm rune")
        let message = element(app, "change-message").firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 5), "no message")
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        if message.exists {
            XCTAssertLessThanOrEqual(message.frame.maxY, top(app).frame.minY + 0.5, "the message lies over the panel")
        }
        tapWhenReady(app, "deck-undo")

        // The results are not left behind an open panel.
        top(app).tap()
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !row.exists }, "typing left the panel open")
        field.typeText("dock")
        XCTAssertTrue(waitUntil(timeout: 10) { !app.buttons["card-cell-calm rune"].firstMatch.exists }, "no search")
        shot("deck-panel-06-keyboard")
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists {
            XCTAssertLessThanOrEqual(top(app).frame.maxY, keyboard.frame.minY + 0.5, "the keyboard covers the deck's line")
        }
        tapWhenReady(app, "deck-add-plus-dockside lock up")
        assertPanel(app, "4 cards, 52 to go")
    }

    /// While the keyboard is up the tools give way, but a filter that is on can still be taken off.
    func testClearStaysWhileTyping() {
        let app = launchDeck()
        openSearch(app)
        tapWhenReady(app, "filter-rarity")
        let epic = app.buttons["Epic"].firstMatch
        XCTAssertTrue(epic.waitForExistence(timeout: 5), "no Epic")
        epic.tap()
        let calm = app.buttons["card-cell-calm rune"].firstMatch, clear = app.buttons["catalog-clear-filters"].firstMatch
        XCTAssertTrue(waitUntil(timeout: 10) { !calm.exists }, "Epic did not filter")
        app.searchFields.firstMatch.tap()
        XCTAssertTrue(waitUntil(timeout: 5) { !app.buttons["filter-rarity"].exists }, "the tools stay over the keyboard")
        XCTAssertTrue(clear.exists && clear.isHittable, "no Clear while typing")
        XCTAssertGreaterThanOrEqual(clear.frame.height, 43.5)
        shot("deck-panel-07-clear")
        clear.tap()
        XCTAssertTrue(calm.waitForExistence(timeout: 10), "Clear did not clear")
        XCTAssertFalse(clear.exists, "Clear stays")
    }

    /// Two fast taps on "Add a card" open one search: one Back is the deck page again.
    func testTwoFastTapsOpenOneSearch() {
        let app = launchDeck()
        let add = app.buttons["deck-add-cards"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 30), "no Add cards")
        XCTAssertTrue(waitUntil(timeout: 20) { add.isEnabled && add.isHittable })
        add.doubleTap()
        XCTAssertTrue(element(app, "deck-add-screen").waitForExistence(timeout: 10), "no deck search")
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(waitUntil(timeout: 5) { !self.element(app, "deck-add-screen").exists && add.isHittable }, "a second search under the first")
    }

    /// The search: three columns, "own n", a `+` on each picture and the deck's copies as its badge, the filters in the page. An
    /// add moves nothing; a long press takes a copy off.
    func testThePicturesOfTheSearch() {
        let app = launchDeck(user: Self.deck.replacingOccurrences(of: #""collection": []"#, with: """
            "collection": [{"productID": 721334, "finish": "Normal", "count": 1, "name": "Dockside Lock-Up", "condition": "Near Mint"}]
            """))
        openSearch(app)
        let cells = ["calm rune", "dockside lock up", "kai sa rebel"].map { app.buttons["card-cell-\($0)"].firstMatch }
        XCTAssertEqual(Set(cells.map { Int($0.frame.minY.rounded()) }).count, 1, "not three in a row: \(cells.map(\.frame))")
        for name in ["set", "type", "rarity"] { XCTAssertTrue(element(app, "filter-\(name)").firstMatch.isHittable, "no \(name)") }
        XCTAssertTrue(waitUntil(timeout: 10) { cells[1].label.hasPrefix("Dockside Lock-Up, own 1, ") }, cells[1].label)
        XCTAssertTrue(cells[2].label.hasPrefix("Kai'Sa, Rebel, 2 in the deck, own 0"), cells[2].label)
        XCTAssertEqual(inDeck(app, "kai sa rebel"), "2 in the deck")
        XCTAssertEqual(inDeck(app, "dockside lock up"), "0 in the deck")
        XCTAssertFalse(app.buttons["deck-add-minus-kai sa rebel"].exists)

        let before = cells.map(\.frame)
        tapWhenReady(app, "deck-add-plus-dockside lock up")
        XCTAssertTrue(waitUntil(timeout: 10) { self.inDeck(app, "dockside lock up") == "1 in the deck" })
        XCTAssertEqual(cells.map(\.frame), before, "an add moves the list")
        shot("deck-add-01-badges")
        XCTAssertTrue(waitUntil(timeout: 12) { !self.element(app, "change-message").exists })
        cells[2].press(forDuration: 1.2)
        let remove = app.buttons["Remove One"].firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 5), "no menu")
        remove.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedCounts()["kai sa rebel|main"] == 1 }, "\(storedCounts())")
        XCTAssertTrue(waitUntil(timeout: 5) { self.inDeck(app, "kai sa rebel") == "1 in the deck" })

        // `−` in the card sheet takes the last one off; the sheet stays, and `+` brings it back.
        cells[2].tap()
        let count = app.staticTexts["deck-line-count-value"].firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 10), "no copies in this deck in the sheet")
        XCTAssertEqual(text(count), "1")
        app.buttons["deck-line-count-minus"].firstMatch.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedCounts()["kai sa rebel|main"] == nil }, "\(storedCounts())")
        XCTAssertEqual(text(count), "0")
        XCTAssertTrue(waitUntil(timeout: 5) { self.inDeck(app, "kai sa rebel") == "0 in the deck" })
        shot("deck-add-02-sheet")
        app.buttons["deck-line-count-plus"].firstMatch.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedCounts()["kai sa rebel|main"] == 1 }, "\(storedCounts())")
    }

    /// The open panel: what the rules still want, and the deck page's headings, which fold in both together. A copy added under
    /// a folded heading opens it.
    func testThePanelHasThePagesHeadings() {
        let app = launchDeck()
        openSearch(app)
        XCTAssertLessThanOrEqual(top(app).frame.height, 60, "the closed panel is more than its line")
        XCTAssertFalse(element(app, "deck-panel-rules").exists)
        top(app).tap()
        let row = app.buttons["deck-cell-kai sa rebel-main"].firstMatch, units = app.buttons["deck-heading-main|Units"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "the open panel has no cards")
        XCTAssertTrue(units.exists, "no heading of the type")
        XCTAssertTrue(app.buttons["deck-heading-runes"].firstMatch.exists)
        XCTAssertTrue(text(element(app, "deck-panel-rules")).contains("needs"), "nothing about the rules")
        XCTAssertFalse(app.buttons["deck-focus-type-Units"].exists)
        for name in ["minus", "plus"] {
            let step = app.buttons["deck-cell-\(name)-kai sa rebel-main"].firstMatch.frame
            XCTAssertGreaterThanOrEqual(min(step.width, step.height), 43.5, "\(name) is no touch target")
        }
        XCTAssertTrue(waitUntil(timeout: 5) { units.isHittable })
        units.tap()
        XCTAssertTrue(waitUntil(timeout: 5) { !row.exists }, "the heading does not fold")
        shot("deck-panel-07-folded")
        top(app).tap()
        XCTAssertTrue(waitUntil(timeout: 5) { !units.exists })
        tapWhenReady(app, "deck-add-plus-kai sa rebel")
        top(app).tap()
        XCTAssertTrue(row.waitForExistence(timeout: 10), "a copy added under a folded heading stays hidden")
        // The page has the same: folded in the panel, folded there.
        XCTAssertTrue(waitUntil(timeout: 5) { units.isHittable })
        units.tap()
        XCTAssertTrue(waitUntil(timeout: 5) { !row.exists })
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["deck-header-missing"].firstMatch.waitForExistence(timeout: 10), "no deck page")
        XCTAssertTrue(waitUntil(timeout: 5) { units.exists && units.value as? String == "folded" })
    }

    func testTheLargestText() {
        let app = launchDeck(extra: Self.largest)
        XCTAssertTrue(app.buttons["deck-header-missing"].firstMatch.waitForExistence(timeout: 30))
        shot("deck-largest-01-page")
        openSearch(app)
        shot("deck-largest-02-search")
        let window = app.windows.firstMatch.frame
        XCTAssertLessThan(top(app).frame.height, window.height * 0.35, "the closed panel leaves no room: \(top(app).frame)")
        XCTAssertGreaterThanOrEqual(top(app).frame.minX, 0)
        XCTAssertLessThanOrEqual(top(app).frame.maxX, window.maxX + 0.5)
        top(app).tap()
        let plus = app.buttons["deck-cell-plus-kai sa rebel-main"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 10))
        for _ in 0..<4 where !plus.isHittable { element(app, "deck-panel").swipeUp() }
        XCTAssertTrue(plus.isHittable, "no count within reach")
        shot("deck-largest-03-open")
        plus.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedCounts()["kai sa rebel|main"] == 3 }, "\(storedCounts())")
    }

    func testTheSmallestText() {
        let app = launchDeck(extra: Self.smallest)
        XCTAssertTrue(app.buttons["deck-header-missing"].firstMatch.waitForExistence(timeout: 30))
        shot("deck-smallest-01-page")
        openSearch(app)
        shot("deck-smallest-02-search")
        XCTAssertGreaterThanOrEqual(top(app).frame.height, 43.5)
        top(app).tap()
        XCTAssertTrue(app.buttons["deck-cell-plus-kai sa rebel-main"].firstMatch.waitForExistence(timeout: 10))
        shot("deck-smallest-03-open")
    }
}

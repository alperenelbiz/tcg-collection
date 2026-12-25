import XCTest

/// Efficiency step 2 on the iPhone: a tap on a card opens its sheet over the lower half, and the list above stays usable.
final class CardSheetPhoneTests: PhoneUITestCase {
    private static let foil = "collection-cell-721334-Foil", normal = "collection-cell-721334-Normal"
    private static let kaisa = "collection-cell-721337-Normal", rune = "collection-cell-722282-Normal"

    private static let file = """
        {"version": 1,
         "collection": [{"productID": 721334, "finish": "Normal", "count": 1, "condition": "", "name": "Dockside Lock-Up"},
                        {"productID": 721334, "finish": "Foil", "count": 2, "condition": "", "name": "Dockside Lock-Up"},
                        {"productID": 721337, "finish": "Normal", "count": 1, "condition": "", "name": "Kai'Sa, Rebel"},
                        {"productID": 721337, "finish": "Foil", "count": 1, "condition": "", "name": "Kai'Sa, Rebel"},
                        {"productID": 722282, "finish": "Foil", "count": 1, "condition": "", "name": "Calm Rune (R02a)"},
                        {"productID": 722282, "finish": "Normal", "count": 3, "condition": "", "name": "Calm Rune (R02a)"}],
         "forSale": [{"productID": 721334, "finish": "Foil", "count": 1, "name": "Dockside Lock-Up"}],
         "wanted": [{"cardKey": "calm rune", "name": "Calm Rune", "count": 2}],
         "decks": [{"id": "rb1", "name": "Wind", "format": "standard", "active": false,
                    "cards": [{"cardKey": "kai sa rebel", "name": "Kai'Sa, Rebel", "section": "main", "count": 1}]}]}
        """

    /// By name, three in a row: Calm Rune Foil and Normal, Dockside Lock-Up Foil; Dockside Lock-Up Normal, Kai'Sa Foil and Normal.
    private func launchLists(screen: String = "collection", extra: [String] = [], game: String = "riftbound",
                             file: String = file) -> XCUIApplication {
        launch(game: game, extra: ["-screen", screen] + extra, prepare: { root in
            let folder = root.appending(path: "user", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(file.utf8).write(to: folder.appending(path: "\(game).json"))
        })
    }

    /// The first deck's cards in the file: `<card key>|<section>` with the count and the printing.
    private func storedCards(game: String = "riftbound") -> [String: (count: Int, productID: Int?)] {
        guard let file = root?.appending(path: "user/\(game).json"), let data = try? Data(contentsOf: file),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cards = (object["decks"] as? [[String: Any]])?.first?["cards"] as? [[String: Any]] else { return [:] }
        return Dictionary(cards.map { ("\($0["cardKey"] ?? "")|\($0["section"] ?? "")", ($0["count"] as? Int ?? -1, $0["productID"] as? Int)) },
                          uniquingKeysWith: { first, _ in first })
    }

    /// Drags the sheet by its top edge.
    private func pull(_ app: XCUIApplication, up: Bool) {
        let window = app.windows.firstMatch
        let start = window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: window.frame.midX, dy: sheet(app).frame.minY + 8))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: up ? -350 : 350)))
    }

    private func assertTouchTarget(_ target: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(target.waitForExistence(timeout: 5), "no \(target)", file: file, line: line)
        XCTAssertGreaterThanOrEqual(target.frame.height, 43.5, "\(target.identifier)", file: file, line: line)
        XCTAssertGreaterThanOrEqual(target.frame.width, 43.5, "\(target.identifier)", file: file, line: line)
    }

    private func tab(_ app: XCUIApplication, _ title: String) -> XCUIElement { app.tabBars.buttons[title].firstMatch }
    private func sheet(_ app: XCUIApplication) -> XCUIElement { element(app, "card-panel") }

    /// Taps the cell and waits for its card in the sheet.
    private func select(_ app: XCUIApplication, _ cell: String, title: String, file: StaticString = #filePath,
                        line: UInt = #line) {
        let button = app.buttons[cell].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 30), "no \(cell)", file: file, line: line)
        XCTAssertTrue(waitUntil(timeout: 20) { button.isHittable }, "\(cell) is not hittable", file: file, line: line)
        tapVisible(app, button)
        waitForTitle(app, title, file: file, line: line)
    }

    /// Taps the cell where it shows: its middle can lie under the top bars, the tab bar or the sheet.
    private func tapVisible(_ app: XCUIApplication, _ cell: XCUIElement) {
        let screen = app.windows.firstMatch, frame = cell.frame
        let bottom = sheet(app).exists ? screen.frame.midY - 30 : screen.frame.maxY - 120
        let y = min(max(frame.midY, 200), bottom)
        screen.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: y)).tap()
    }

    private func waitForTitle(_ app: XCUIApplication, _ title: String, file: StaticString = #filePath, line: UInt = #line) {
        let shown = app.staticTexts["card-panel-title"].firstMatch
        XCTAssertTrue(waitUntil(timeout: 10) { shown.exists && self.text(shown) == title },
                      "\(shown.exists ? text(shown) : "no sheet"), not \(title)", file: file, line: line)
    }

    private func close(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        app.buttons["card-panel-close"].firstMatch.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !self.sheet(app).exists }, "Close left the sheet", file: file, line: line)
    }

    /// Scrolls the sheet until the control is whole inside the screen, and above the buttons at the sheet's foot.
    private func reveal(_ app: XCUIApplication, _ identifier: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let target = app.buttons[identifier].firstMatch, screen = app.windows.firstMatch.frame
        XCTAssertTrue(target.waitForExistence(timeout: 5), "no \(identifier)", file: file, line: line)
        let foot = app.buttons["card-panel-page"].firstMatch
        func bottom() -> CGFloat {
            let isCount = identifier.contains("-plus") && foot.exists && foot.frame.minY > screen.midY
            return isCount ? min(foot.frame.minY, screen.maxY - 20) : screen.maxY - 20
        }
        for _ in 0..<12 where !target.isHittable || target.frame.maxY > bottom() {
            let panel = sheet(app)
            panel.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.7))
                .press(forDuration: 0.05, thenDragTo: panel.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4)))
        }
        XCTAssertTrue(target.isHittable, "\(identifier) is out of reach: \(target.frame)", file: file, line: line)
        return target
    }

    func testATapOpensTheSheetAndPlusAdds() {
        let app = launchLists()
        XCTAssertTrue(app.buttons[Self.foil].firstMatch.waitForExistence(timeout: 30))
        let left = app.buttons[Self.foil].firstMatch.frame.minX
        select(app, Self.foil, title: "Dockside Lock-Up")
        XCTAssertTrue(app.buttons[Self.foil].firstMatch.isSelected, "the cell is not selected")
        XCTAssertFalse(element(app, "card-page").exists, "a tap opened the page")
        XCTAssertGreaterThan(app.staticTexts["card-panel-title"].firstMatch.frame.minY, app.windows.firstMatch.frame.midY * 0.8,
                             "the sheet covers the upper half")
        let undo = app.buttons["card-panel-undo"].firstMatch
        XCTAssertFalse(reveal(app, "card-panel-page").frame.isEmpty)
        XCTAssertFalse(undo.isEnabled, "Undo is on with nothing to undo")
        let plus = app.buttons["count-plus-Foil"].firstMatch
        XCTAssertGreaterThanOrEqual(plus.frame.height, 44 - 0.5)
        XCTAssertGreaterThanOrEqual(plus.frame.width, 44 - 0.5)
        plus.tap()
        let cell = app.buttons[Self.foil].firstMatch
        XCTAssertTrue(waitUntil(timeout: 10) { cell.label.contains("×3") }, cell.label)
        XCTAssertEqual(text(app.staticTexts["count-value-Foil"].firstMatch), "3")
        XCTAssertFalse(element(app, "change-message").exists, "the message lies under the sheet")
        XCTAssertEqual(cell.frame.minX, left, accuracy: 1, "the list moved sideways")
        shot("card-sheet-01-selected")
        XCTAssertTrue(undo.isEnabled)
        XCTAssertEqual(undo.label, "Undo Add Dockside Lock-Up")
        undo.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { cell.label.contains("×2") }, cell.label)
        close(app)
        XCTAssertFalse(cell.isSelected, "a selection without its sheet")
        XCTAssertEqual(cell.frame.minX, left, accuracy: 1, "the list moved sideways")
    }

    func testAnotherCardChangesTheOpenSheet() {
        let app = launchLists()
        select(app, "collection-cell-722282-Foil", title: "Calm Rune (R02a)")
        let other = app.buttons[Self.rune].firstMatch
        XCTAssertTrue(other.isHittable, "the list is not usable")
        tapVisible(app, other)
        XCTAssertTrue(waitUntil(timeout: 10) { other.isSelected && !app.buttons["collection-cell-722282-Foil"].firstMatch.isSelected })
        // The list scrolls above the sheet; a card further down is one tap away.
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)))
        XCTAssertTrue(sheet(app).exists, "a scroll of the list closed the sheet")
        select(app, Self.kaisa, title: "Kai'Sa, Rebel")
        XCTAssertEqual(app.staticTexts.matching(identifier: "card-panel-title").count, 1, "a second sheet")
        shot("card-sheet-02-another-card")
        close(app)
        XCTAssertFalse(sheet(app).exists)
    }

    func testTheSelectedCardStaysAboveTheSheet() {
        let app = launchLists()
        let cell = app.buttons[Self.normal].firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 30))
        let before = cell.frame
        XCTAssertGreaterThan(before.maxY, app.windows.firstMatch.frame.midY + 40, "the test's cell is not in the lower half")
        select(app, Self.normal, title: "Dockside Lock-Up")
        let title = app.staticTexts["card-panel-title"].firstMatch
        XCTAssertTrue(waitUntil(timeout: 10) { cell.frame.maxY <= title.frame.minY }, "the cell ends at \(cell.frame.maxY), under the sheet")
        XCTAssertGreaterThan(cell.frame.maxY, title.frame.minY - 120, "it scrolled further than needed: \(cell.frame)")
        shot("card-sheet-03-above-the-sheet")
        // The last card of the list too.
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42))
            .press(forDuration: 0.05, thenDragTo: app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02)))
        let last = app.buttons[Self.kaisa].firstMatch
        XCTAssertTrue(waitUntil(timeout: 10) { last.isHittable }, "the end of the list stays under the sheet")
        tapVisible(app, last)
        XCTAssertTrue(waitUntil(timeout: 10) { last.isSelected && last.frame.maxY <= title.frame.minY }, "\(last.frame)")
    }

    /// Review Focus 4: each opens what it says, once the card sheet is gone.
    func testOtherSheetsOpenFromTheCardSheet() {
        let app = launchLists()
        select(app, "collection-cell-722282-Foil", title: "Calm Rune (R02a)")
        app.buttons["settings-button"].firstMatch.tap()
        let done = app.buttons["settings-done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5), "the gear opened nothing")
        XCTAssertFalse(sheet(app).exists)
        done.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !done.exists })
        XCTAssertEqual(app.buttons["collection-cell-722282-Foil"].firstMatch.frame.minX, 16, accuracy: 1, "the list moved sideways")

        select(app, "collection-cell-722282-Foil", title: "Calm Rune (R02a)")
        reveal(app, "card-add-to-deck").tap()
        let newDeck = app.buttons["New Deck…"].firstMatch
        XCTAssertTrue(newDeck.waitForExistence(timeout: 5), "no New Deck… in the menu")
        newDeck.tap()
        XCTAssertTrue(element(app, "new-deck-sheet").waitForExistence(timeout: 5), "New Deck… opened nothing")
        app.buttons["new-deck-cancel"].firstMatch.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !self.element(app, "new-deck-sheet").exists })

        select(app, "collection-cell-722282-Foil", title: "Calm Rune (R02a)")
        app.buttons["collection-more"].firstMatch.tap()
        let importCSV = app.buttons["collection-import"].firstMatch
        XCTAssertTrue(importCSV.waitForExistence(timeout: 5))
        importCSV.tap()
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 10), "Files did not open")
        shot("card-sheet-04-files")
        cancel.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !cancel.exists })

        element(app, "collection-switch").buttons["For sale"].tap()
        select(app, "for-sale-cell-721334-Foil", title: "Dockside Lock-Up")
        let sold = app.buttons["for-sale-sold-721334-Foil"].firstMatch
        XCTAssertTrue(waitUntil(timeout: 10) { sold.isHittable }, "Sold lies under the sheet: \(sold.frame)")
        sold.tap()
        XCTAssertTrue(app.buttons["Sold 1"].firstMatch.waitForExistence(timeout: 5), "Sold asked nothing")
        XCTAssertFalse(sheet(app).exists)
        XCTAssertEqual(app.buttons["for-sale-cell-721334-Foil"].firstMatch.frame.minX, 16, accuracy: 1, "the list moved sideways")
        shot("card-sheet-05-sold")
    }

    /// A filter shows another printing in the selected cell: the open sheet follows.
    func testTheOpenSheetFollowsItsCell() {
        let app = launch(game: "yu-gi-oh", extra: ["-screen", "all-cards"])
        func choose(_ rarity: String) {
            let menu = app.buttons["filter-rarity"].firstMatch
            XCTAssertTrue(menu.waitForExistence(timeout: 5), "no Rarity in the page")
            menu.tap()
            let choice = app.buttons[rarity].firstMatch
            XCTAssertTrue(choice.waitForExistence(timeout: 5), "no \(rarity)")
            choice.tap()
            XCTAssertTrue(waitUntil(timeout: 10) { !choice.exists })
        }
        XCTAssertTrue(app.buttons["card-cell-swiftwind panther warrior"].firstMatch.waitForExistence(timeout: 30))
        choose("Super Rare")
        select(app, "card-cell-swiftwind panther warrior", title: "Swiftwind Panther Warrior")
        let facts = app.staticTexts["card-panel-facts"].firstMatch
        XCTAssertTrue(waitUntil(timeout: 10) { self.text(facts).contains("Super Rare") }, text(facts))
        choose("Starlight Rare")
        XCTAssertTrue(waitUntil(timeout: 10) { facts.exists && self.text(facts).contains("Starlight Rare") },
                      facts.exists ? text(facts) : "the sheet closed")
    }

    func testTheCardPageFromTheSheet() {
        let app = launchLists()
        let cell = app.buttons["collection-cell-722282-Foil"].firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 30))
        XCTAssertTrue(waitUntil(timeout: 20) { cell.isHittable })
        openPage(cell)
        XCTAssertTrue(element(app, "card-page").waitForExistence(timeout: 10), "no card page")
        XCTAssertTrue(waitUntil(timeout: 10) { !self.sheet(app).exists }, "the sheet lies over the card's own page")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(waitUntil(timeout: 10) { cell.isHittable }, "Back did not show the list")
        XCTAssertFalse(sheet(app).exists, "the sheet came back with the list")
    }

    /// A game switch makes every stack anew; a set's page has cards of its own.
    func testAPageOpensAfterAGameSwitch() {
        let app = launchLists()
        for game in ["cyberpunk", "riftbound"] {
            app.buttons["game-menu"].firstMatch.tap()
            let item = app.buttons["game-menu-\(game)"].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5), "no \(game) in the game menu")
            item.tap()
            XCTAssertTrue(waitUntil(timeout: 10) { !item.exists })
        }
        let cell = app.buttons["collection-cell-722282-Foil"].firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 30))
        openPage(cell)
        let title = app.staticTexts["card-title"].firstMatch
        XCTAssertTrue(waitUntil(timeout: 10) { title.exists && self.text(title) == "Calm Rune" }, "no page after the switch")
        tab(app, "Sets").tap()
        let row = app.buttons["sets-row-24819"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        row.tap()
        let card = app.buttons["set-cell-721337-Normal"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        openPage(card)
        XCTAssertTrue(waitUntil(timeout: 10) { title.exists && self.text(title) == "Kai'Sa, Rebel" }, "no page from a set")
    }

    func testEveryPhoneListOpensTheSheet() {
        let app = launchLists(screen: "for-sale")
        select(app, "for-sale-cell-721334-Foil", title: "Dockside Lock-Up")
        close(app)
        tab(app, "Wanted").tap()
        select(app, "wanted-cell-calm rune", title: "Calm Rune")
        shot("card-sheet-06-wanted")
        close(app)
        tab(app, "Search").tap()
        select(app, "card-cell-calm rune", title: "Calm Rune")
        close(app)
        tab(app, "Sets").tap()
        let row = app.buttons["sets-row-24819"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        row.tap()
        select(app, "set-cell-721337-Normal", title: "Kai'Sa, Rebel")
        // Leaving the page takes its sheet along.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !self.sheet(app).exists }, "the sheet of a page that is gone")
        tab(app, "Decks").tap()
        element(app, "sidebar-deck-rb1").tap()
        select(app, "deck-cell-kai sa rebel-main", title: "Kai'Sa, Rebel")
        shot("card-sheet-07-deck")
        let cell = app.buttons["deck-cell-kai sa rebel-main"].firstMatch
        XCTAssertTrue(waitUntil(timeout: 10) { cell.frame.maxY <= app.staticTexts["card-panel-title"].firstMatch.frame.minY },
                      "the row lies under the sheet: \(cell.frame)")
        close(app)
        let add = app.buttons["deck-add-cards"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        if !add.isHittable { element(app, "deck-screen").swipeDown() }
        add.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !self.sheet(app).exists }, "the deck's card lies over Add cards")
        select(app, "card-cell-calm rune", title: "Calm Rune")
        XCTAssertTrue(element(app, "deck-add-screen").exists)
    }

    /// A row's copies are those of its section; at 0 the sheet stays, and `+` brings the card back where it was.
    func testTheSheetChangesTheDecksCopies() {
        let app = launchLists(screen: "deck:rb1")
        let key = "kai sa rebel|main"
        select(app, "deck-cell-kai sa rebel-main", title: "Kai'Sa, Rebel")
        let count = app.staticTexts["deck-line-count-value"].firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 5), "no row for the deck")
        XCTAssertEqual(text(count), "1")
        XCTAssertFalse(app.buttons["card-add-to-deck"].firstMatch.exists, "Add to deck beside the deck's own row")
        // The first three rows are in reach at half height, without a scroll.
        let foot = app.buttons["card-panel-page"].firstMatch.frame.minY
        for name in ["deck-line-count-plus", "count-plus-Normal", "count-plus-Foil"] {
            let plus = app.buttons[name].firstMatch
            assertTouchTarget(plus)
            XCTAssertTrue(plus.isHittable && plus.frame.midY + 15 <= foot, "\(name) is under the foot: \(plus.frame), \(foot)")
        }
        assertTouchTarget(app.buttons["card-panel-close"].firstMatch)
        assertTouchTarget(app.buttons["deck-line-count-minus"].firstMatch)
        shot("card-sheet-10-in-this-deck")
        let plus = app.buttons["deck-line-count-plus"].firstMatch, minus = app.buttons["deck-line-count-minus"].firstMatch
        plus.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedCards()[key]?.count == 2 }, "\(storedCards())")
        minus.tap()
        minus.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedCards()[key] == nil }, "\(storedCards())")
        XCTAssertEqual(text(count), "0")
        XCTAssertFalse(minus.isEnabled)
        plus.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedCards()[key]?.count == 1 }, "\(storedCards())")
        XCTAssertTrue(element(app, "deck-cell-kai sa rebel-main").waitForExistence(timeout: 5), "the card did not come back")
        XCTAssertEqual(text(count), "1")
        waitForTitle(app, "Kai'Sa, Rebel")
        close(app)
        tab(app, "Collection").tap()
        select(app, Self.kaisa, title: "Kai'Sa, Rebel")
        XCTAssertFalse(app.buttons["deck-line-count-plus"].firstMatch.exists, "a deck's row in the Collection")
        XCTAssertTrue(app.buttons["card-add-to-deck"].firstMatch.exists)
    }

    /// In Add cards a result stands for the card: its copies over all sections.
    func testTheSheetInAddCardsCountsEverySection() {
        let file = """
            {"version": 1, "collection": [],
             "decks": [{"id": "rb1", "name": "Wind", "format": "standard", "active": true,
                        "cards": [{"cardKey": "kai sa rebel", "name": "Kai'Sa, Rebel", "section": "main", "count": 2},
                                  {"cardKey": "kai sa rebel", "name": "Kai'Sa, Rebel", "section": "sideboard", "count": 1}]}]}
            """
        let app = launchLists(screen: "deck:rb1", file: file)
        let add = element(app, "deck-add-cards").firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 30))
        XCTAssertTrue(waitUntil(timeout: 20) { add.isEnabled && add.isHittable })
        add.tap()
        select(app, "card-cell-kai sa rebel", title: "Kai'Sa, Rebel")
        let count = app.staticTexts["deck-line-count-value"].firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 5), "no row for the deck")
        XCTAssertEqual(text(count), "3")
        app.buttons["deck-line-count-plus"].firstMatch.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedCards().values.reduce(0) { $0 + $1.count } == 4 }, "\(storedCards())")
        XCTAssertEqual(text(count), "4")
        // The new copy is in the card's own section.
        XCTAssertEqual(storedCards()["kai sa rebel|main"]?.count, 3)
        XCTAssertEqual(storedCards()["kai sa rebel|sideboard"]?.count, 1)
        shot("card-sheet-11-add-cards")
    }

    func testThePrintingsMenuSetsTheDecksPrinting() {
        let file = """
            {"version": 1, "collection": [],
             "decks": [{"id": "yg1", "name": "Wind", "format": "standard", "active": true,
                        "cards": [{"cardKey": "swiftwind panther warrior", "name": "Swiftwind Panther Warrior", "section": "main",
                                   "count": 1, "productID": 719834}]}]}
            """
        let app = launchLists(screen: "deck:yg1", game: "yu-gi-oh", file: file)
        select(app, "deck-cell-swiftwind panther warrior-main", title: "Swiftwind Panther Warrior")
        let menu = app.buttons["card-panel-printing"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10), "no printings menu")
        XCTAssertEqual(menu.label, "2 printings")
        assertTouchTarget(menu)
        menu.tap()
        let other = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Starlight Rare'")).firstMatch
        XCTAssertTrue(other.waitForExistence(timeout: 5), "no other printing in the menu")
        other.tap()
        let key = "swiftwind panther warrior|main"
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedCards(game: "yu-gi-oh")[key]?.productID == 719835 }, "\(storedCards(game: "yu-gi-oh"))")
        let facts = app.staticTexts["card-panel-facts"].firstMatch
        XCTAssertTrue(waitUntil(timeout: 10) { facts.exists && self.text(facts).contains("Starlight Rare") }, "the sheet did not follow")
        shot("card-sheet-12-printing")
    }

    /// The picture stands left of the name; pulled up, across the sheet, with the name under it.
    func testPulledUpThePictureFillsTheSheet() {
        let app = launchLists()
        select(app, Self.foil, title: "Dockside Lock-Up")
        let title = app.staticTexts["card-panel-title"].firstMatch, window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(title.frame.minX, 110, "no picture beside the name")
        pull(app, up: true)
        XCTAssertTrue(waitUntil(timeout: 10) { title.exists && title.frame.minX < 20 }, "\(title.frame)")
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        shot("card-sheet-13-pulled-up")
        let picture = (window.width - 32) * 86 / 59
        XCTAssertGreaterThan(title.frame.minY - sheet(app).frame.minY, picture, "the picture is not as wide as the sheet")
        assertTouchTarget(app.buttons["card-panel-close"].firstMatch)
        XCTAssertFalse(reveal(app, "wanted-plus").frame.isEmpty)
        shot("card-sheet-14-pulled-up-end")
        pull(app, up: false)
        XCTAssertTrue(waitUntil(timeout: 10) { title.exists && title.frame.minX > 110 }, "\(title.frame)")
        // From its top, though it was scrolled.
        XCTAssertTrue(waitUntil(timeout: 5) { app.buttons["card-panel-close"].firstMatch.isHittable }, "Close is scrolled away")
        close(app)
    }

    func testTheSheetAtTheLargestTextSize() {
        let app = launchLists(extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        // The first cell: the others are under the edge at this size.
        select(app, "collection-cell-722282-Foil", title: "Calm Rune (R02a)")
        shot("card-sheet-08-largest-text")
        for control in ["card-panel-close", "count-plus-Normal", "count-plus-Foil", "sale-plus-Normal", "sale-plus-Foil", "wanted-plus",
                        "card-add-to-deck", "card-panel-page"] {
            let target = reveal(app, control)
            XCTAssertLessThanOrEqual(target.frame.maxX, app.windows.firstMatch.frame.maxX + 0.5, "\(control): \(target.frame)")
        }
        shot("card-sheet-09-largest-text-end")
    }
}

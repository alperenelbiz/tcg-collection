import XCTest

/// Selecting a card on the Mac (efficiency step 2): a click selects, the inspector shows the card's counts, a double-click
/// opens its page.
final class SelectionFlowTests: UITestCase {
    private static let foil = "collection-cell-721334-Foil", normal = "collection-cell-721334-Normal"
    private static let kaisa = "collection-cell-721337-Normal", rune = "collection-cell-722282-Normal"

    /// Riftbound's Collection beside the open inspector, by name: Calm Rune ×3, Dockside Lock-Up Foil ×1 and Normal ×2,
    /// Kai'Sa ×1.
    private func launchCollection(_ extra: [String] = ["-inspector", "YES"]) throws -> XCUIApplication {
        let app = try launch(game: "riftbound", extra: ["-screen", "collection"] + extra) { root in
            try self.writeCollection([StoredRow(productID: 721334, finish: "Normal", count: 2, name: "Dockside Lock-Up"),
                                      StoredRow(productID: 721334, finish: "Foil", count: 1, name: "Dockside Lock-Up"),
                                      StoredRow(productID: 721337, finish: "Normal", count: 1, name: "Kai'Sa, Rebel"),
                                      StoredRow(productID: 722282, finish: "Normal", count: 3, name: "Calm Rune (R02a)")],
                                     game: "riftbound", in: root)
        }
        XCTAssertTrue(app.buttons[Self.foil].waitForExistence(timeout: 30))
        XCTAssertTrue(waitUntilSynced(app))
        return app
    }

    private func waitForText(_ app: XCUIApplication, _ identifier: String, _ expected: String,
                             file: StaticString = #filePath, line: UInt = #line) {
        let target = element(app, identifier)
        XCTAssertTrue(waitUntil { target.exists && self.text(target) == expected },
                      "\(identifier): \(target.exists ? text(target) : "not there"), not \(expected)", file: file, line: line)
    }

    private func assertSelected(_ app: XCUIApplication, _ identifier: String, file: StaticString = #filePath,
                                line: UInt = #line) {
        XCTAssertTrue(waitUntil { app.buttons[identifier].exists && app.buttons[identifier].isSelected },
                      "\(identifier) is not selected", file: file, line: line)
    }

    /// Scrolls the panel until the whole of `identifier` is in the window and at rest. The 450 pt window is shorter than
    /// the panel.
    private func reveal(_ app: XCUIApplication, _ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(app, identifier), panel = element(app, "card-panel"), window = app.windows.firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 5), "no \(identifier)", file: file, line: line)
        var last = CGRect.null
        let whole = waitUntil(timeout: 15) {
            let frame = target.frame
            if frame.maxY > window.frame.maxY - 4 {
                panel.scroll(byDeltaX: 0, deltaY: -60)
            } else if frame.minY < window.frame.minY + 60 {
                panel.scroll(byDeltaX: 0, deltaY: 60)
            } else if frame == last {
                return true
            }
            last = target.frame
            return false
        }
        XCTAssertTrue(whole, "\(identifier) does not come into the window: \(target.frame)", file: file, line: line)
    }

    private func goBack(_ app: XCUIApplication) {
        let back = app.toolbars.buttons["Back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5), "no Back button")
        back.click()
    }

    /// The panel's copies over all finishes.
    private func ownedCopies(_ app: XCUIApplication) -> String {
        element(app, "card-panel-owned").value as? String ?? ""
    }

    private func sort(_ app: XCUIApplication, _ item: String) {
        openTool(app, "collection-sort", of: "collection")
        let choice = app.menuItems[item].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 5), "no \(item) in the Sort menu")
        choice.click()
    }

    func testAClickSelectsAndThePanelChangesTheCount() throws {
        let app = try launchCollection()
        waitForText(app, "card-panel-empty", "Select a card to see and change its counts.")
        shot("select-01-nothing-selected")
        app.buttons[Self.foil].click()
        assertSelected(app, Self.foil)
        XCTAssertFalse(app.buttons[Self.normal].isSelected, "the other finish of the card is selected too")
        waitForText(app, "card-panel-title", "Dockside Lock-Up")
        waitForText(app, "card-panel-set", "Radiance")
        XCTAssertEqual(text(element(app, "card-panel-facts")), "136/167")
        XCTAssertEqual(ownedCopies(app), "3")
        XCTAssertEqual(text(element(app, "card-panel-price")), "~$9.50", "not the price of the cell's finish")
        reveal(app, "count-plus-Foil")
        XCTAssertEqual(text(element(app, "count-value-Foil")), "1")
        element(app, "count-plus-Foil").click()
        waitForText(app, "count-value-Foil", "2")
        XCTAssertTrue(waitUntil { app.buttons[Self.foil].label == "Dockside Lock-Up, ×2, Foil, Radiance, ~$9.50" },
                      app.buttons[Self.foil].label)
        // Two finishes are owned: a for-sale row each, never over the owned count.
        reveal(app, "sale-plus-Normal")
        element(app, "sale-plus-Normal").click()
        element(app, "sale-plus-Normal").click()
        waitForText(app, "sale-value-Normal", "2")
        XCTAssertTrue(waitUntil { !self.element(app, "sale-plus-Normal").isEnabled }, "more for sale than owned")
        reveal(app, "wanted-plus")
        element(app, "wanted-plus").click()
        waitForText(app, "wanted-value", "1")
        XCTAssertTrue(element(app, "collection-screen").exists)
        XCTAssertFalse(element(app, "card-page").exists, "a click opened the page")
        shot("select-02-selected")
    }

    func testDoubleClickAndReturnOpenThePage() throws {
        let app = try launchCollection()
        openPage(app.buttons[Self.normal])
        XCTAssertTrue(element(app, "card-page").waitForExistence(timeout: 5), "a double-click opened no page")
        XCTAssertFalse(element(app, "card-panel").exists, "the panel stands beside the card's own page")
        shot("select-03-card-page")
        goBack(app)
        assertSelected(app, Self.normal)
        XCTAssertTrue(element(app, "card-panel").waitForExistence(timeout: 5), "the panel did not come back")

        app.buttons[Self.foil].click()
        assertSelected(app, Self.foil)
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(element(app, "card-page").waitForExistence(timeout: 5), "Return opened no page")
        goBack(app)
        assertSelected(app, Self.foil)
        reveal(app, "card-panel-page")
        element(app, "card-panel-page").click()
        XCTAssertTrue(element(app, "card-page").waitForExistence(timeout: 5), "Card page opened no page")
    }

    /// Review Focus 5: the same keys belong to the text while the search field has the focus.
    func testArrowKeysMoveTheSelectionAndPlusAdds() throws {
        let app = try launchCollection()
        XCTAssertEqual(identifiersInOrder(app, .collectionCells), [Self.rune, Self.foil, Self.normal, Self.kaisa])
        app.buttons[Self.rune].click()
        assertSelected(app, Self.rune)
        app.typeKey(.rightArrow, modifierFlags: [])
        assertSelected(app, Self.foil)
        app.typeKey(.downArrow, modifierFlags: [])
        assertSelected(app, Self.kaisa)
        XCTAssertTrue(waitUntil { app.buttons[Self.kaisa].isHittable }, "the selected card is out of sight")
        app.typeKey(.leftArrow, modifierFlags: [])
        assertSelected(app, Self.normal)
        app.typeText("+")
        waitForText(app, "count-value-Normal", "3")
        app.typeText("-")
        waitForText(app, "count-value-Normal", "2")

        let search = searchField(app)
        search.click()
        search.typeText("dockside")
        XCTAssertTrue(waitUntil { self.identifiers(app, .collectionCells) == [Self.foil, Self.normal] })
        app.typeText("+")
        app.typeKey(.leftArrow, modifierFlags: [])
        app.typeKey(.return, modifierFlags: [])
        XCTAssertEqual(text(search), "dockside+")
        XCTAssertEqual(text(element(app, "count-value-Normal")), "2")
        XCTAssertFalse(element(app, "card-page").exists, "Return in the search field opened a page")
        assertSelected(app, Self.normal)
    }

    /// Review Focus 1.
    func testMinusToZeroKeepsTheCardInThePanel() throws {
        let app = try launchCollection()
        app.buttons[Self.kaisa].click()
        reveal(app, "count-minus-Normal")
        element(app, "count-minus-Normal").click()
        XCTAssertTrue(waitUntil { !app.buttons[Self.kaisa].exists }, "the cell stays")
        waitForText(app, "count-value-Normal", "0")
        XCTAssertEqual(text(element(app, "card-panel-title")), "Kai'Sa, Rebel")
        shot("select-04-counted-down-to-zero")
        element(app, "count-plus-Normal").click()
        assertSelected(app, Self.kaisa)
        XCTAssertTrue(waitUntil { (try? self.storedCollection(game: "riftbound"))?
                .contains(StoredRow(productID: 721337, finish: "Normal", count: 1, name: "Kai'Sa, Rebel")) == true })
    }

    /// A card counted down to 0 leaves its place to the next one: the arrow and `+` mean that card.
    func testTheArrowsGoOnFromACardThatIsGone() throws {
        let app = try launchCollection()
        app.buttons[Self.foil].click()
        assertSelected(app, Self.foil)
        app.typeText("-")
        XCTAssertTrue(waitUntil { !app.buttons[Self.foil].exists }, "the cell stays")
        app.typeKey(.rightArrow, modifierFlags: [])
        assertSelected(app, Self.normal)
        app.typeText("+")
        waitForText(app, "count-value-Normal", "3")
        XCTAssertTrue(waitUntil { app.buttons[Self.normal].label.contains("×3") }, app.buttons[Self.normal].label)
        XCTAssertTrue(app.buttons[Self.rune].label.contains("×3"), "+ changed the first card: \(app.buttons[Self.rune].label)")
    }

    /// Review Focus 2.
    func testTheOrderHoldsStillWhileSortedByCopies() throws {
        let app = try launchCollection()
        sort(app, "Copies")
        let byCopies = [Self.rune, Self.normal, Self.foil, Self.kaisa]
        XCTAssertTrue(waitUntil { self.identifiersInOrder(app, .collectionCells) == byCopies },
                      "\(identifiersInOrder(app, .collectionCells))")
        app.buttons[Self.foil].click()
        app.typeText("+++")
        XCTAssertTrue(waitUntil { app.buttons[Self.foil].label.contains("×4") }, app.buttons[Self.foil].label)
        XCTAssertEqual(identifiersInOrder(app, .collectionCells), byCopies)
        sort(app, "Name")
        sort(app, "Copies")
        XCTAssertTrue(waitUntil { self.identifiersInOrder(app, .collectionCells) == [Self.foil, Self.rune, Self.normal, Self.kaisa] },
                      "the next sort does not count the new copies: \(identifiersInOrder(app, .collectionCells))")
    }

    /// Review Focus 3.
    func testTheInspectorFitsTheSmallWindow() throws {
        let app = try launchCollection()
        XCTAssertEqual(app.windows.firstMatch.frame.size, CGSize(width: 900, height: 450))
        app.buttons[Self.foil].click()
        XCTAssertTrue(element(app, "card-panel").waitForExistence(timeout: 5))
        XCTAssertEqual(app.windows.firstMatch.frame.size, CGSize(width: 900, height: 450), "the panel made the window grow")
        XCTAssertTrue(element(app, "sidebar-collection").isHittable)
        let first = app.buttons[Self.rune].frame, second = app.buttons[Self.foil].frame
        XCTAssertEqual(first.minY, second.minY, accuracy: 1, "one column")
        XCTAssertLessThan(second.maxX, element(app, "card-panel").frame.minX)
        for control in ["count-plus-Normal", "count-plus-Foil", "sale-plus-Normal", "sale-plus-Foil", "wanted-plus",
                        "card-add-to-deck", "card-panel-page"] {
            reveal(app, control)
            XCTAssertTrue(element(app, control).isHittable, "\(control) is out of reach")
            XCTAssertLessThanOrEqual(element(app, control).frame.maxX, app.windows.firstMatch.frame.maxX)
        }
        shot("select-05-small-window")
        for item in ["collection-field", "collection-filter", "collection-more", "inspector-close"] {
            XCTAssertTrue(element(app, item).isHittable, "\(item) is not in the page")
        }
    }

    /// `-inspector stored`: no override, the root's own preference.
    func testTheInspectorIsRemembered() throws {
        let app = try launchCollection(["-inspector", "stored"])
        let file = try XCTUnwrap(root).appending(path: "user/riftbound.json"), before = try Data(contentsOf: file)
        let empty = element(app, "card-panel-empty")
        XCTAssertTrue(empty.waitForExistence(timeout: 5), "not open the first time")
        element(app, "inspector-close").click()
        XCTAssertTrue(waitUntil { !empty.exists }, "the X did not hide it")
        XCTAssertTrue(element(app, "inspector-toggle").isHittable, "no button to open it again")
        shot("select-06-closed")
        // A press on a card opens it, the X closes it, a key does not open it.
        app.buttons[Self.foil].click()
        XCTAssertTrue(element(app, "card-panel").waitForExistence(timeout: 5), "a press did not open it")
        element(app, "inspector-close").click()
        XCTAssertTrue(waitUntil { !self.element(app, "card-panel").exists }, "the X did not close it")
        assertSelected(app, Self.foil)
        app.typeKey(.rightArrow, modifierFlags: [])
        assertSelected(app, Self.normal)
        XCTAssertFalse(element(app, "card-panel").exists, "a key opened it")
        app.buttons[Self.foil].click()
        XCTAssertTrue(element(app, "card-panel").waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(waitUntil { !self.element(app, "card-panel").exists }, "Escape did not close it")

        app.menuBars.menuBarItems["View"].click()
        let show = app.menuItems["Show Card Panel"].firstMatch
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        show.click()
        XCTAssertTrue(element(app, "card-panel").waitForExistence(timeout: 5), "the View menu did not show it")
        app.typeKey("i", modifierFlags: [.command, .control])
        XCTAssertTrue(waitUntil { !self.element(app, "card-panel").exists }, "Control-Command-I did not hide it")
        quit(app)
        app.launch()
        XCTAssertTrue(app.buttons[Self.foil].waitForExistence(timeout: 30))
        XCTAssertFalse(empty.exists, "open after a relaunch")
        XCTAssertEqual(try Data(contentsOf: file), before)
    }

    // MARK: The other lists

    /// A click selects in every list: the panel names the card, the screen stays, no page opens.
    func testEveryListSelects() throws {
        let app = try launch(game: "riftbound", extra: ["-screen", "for-sale", "-inspector", "YES"]) { _ in
            try self.writeUserFile(game: "riftbound", json: """
            {"version": 1,
             "collection": [{"productID": 721334, "finish": "Foil", "count": 2, "condition": "", "name": "Dockside Lock-Up"}],
             "forSale": [{"productID": 721334, "finish": "Foil", "count": 1, "name": "Dockside Lock-Up"}],
             "wanted": [{"cardKey": "calm rune", "name": "Calm Rune", "count": 2}],
             "decks": [{"id": "rb1", "name": "Wind", "format": "standard", "active": false,
                        "cards": [{"cardKey": "kai sa rebel", "name": "Kai'Sa, Rebel", "section": "main", "count": 1},
                                  {"cardKey": "dockside lock up", "name": "Dockside Lock-Up", "section": "main", "count": 1}]}]}
            """)
        }
        XCTAssertTrue(app.buttons["for-sale-cell-721334-Foil"].waitForExistence(timeout: 30))
        XCTAssertTrue(waitUntilSynced(app))

        func select(_ cell: String, title: String, screen: String, picture: String, line: UInt = #line) {
            let button = app.buttons[cell]
            XCTAssertTrue(button.waitForExistence(timeout: 10), "no \(cell)", line: line)
            button.click()
            assertSelected(app, cell, line: line)
            waitForText(app, "card-panel-title", title, line: line)
            XCTAssertTrue(element(app, screen).exists, "\(screen) is gone", line: line)
            XCTAssertFalse(element(app, "card-page").exists, "a click opened a page", line: line)
            shot(picture)
        }
        select("for-sale-cell-721334-Foil", title: "Dockside Lock-Up", screen: "for-sale-screen", picture: "select-07-for-sale")
        element(app, "sidebar-wanted").click()
        select("wanted-cell-calm rune", title: "Calm Rune", screen: "wanted-screen", picture: "select-08-wanted")
        XCTAssertEqual(ownedCopies(app), "0")
        element(app, "sidebar-all-cards").click()
        select("card-cell-kai sa rebel", title: "Kai'Sa, Rebel", screen: "gallery", picture: "select-09-all-cards")

        element(app, "sidebar-sets").click()
        let row = element(app, "sets-row-24819")
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.click()
        select("set-cell-721334-Foil", title: "Dockside Lock-Up", screen: "set-screen", picture: "select-10-set-page")

        element(app, "sidebar-deck-rb1").click()
        select("deck-cell-kai sa rebel-main", title: "Kai'Sa, Rebel", screen: "deck-screen", picture: "select-11-deck")
        app.radioButtons["deck-view-gallery"].click()
        assertSelected(app, "deck-cell-kai sa rebel-main")
        app.radioButtons["deck-view-list"].click()
        assertSelected(app, "deck-cell-kai sa rebel-main")
        shot("select-12-deck-list")
        // The arrow shows that the keys reach the list.
        app.buttons["deck-cell-kai sa rebel-main"].click()
        app.typeKey(.downArrow, modifierFlags: [])
        assertSelected(app, "deck-cell-dockside lock up-main")
        app.typeKey(.upArrow, modifierFlags: [])
        assertSelected(app, "deck-cell-kai sa rebel-main")
        app.typeText("+")
        sleep(1)
        XCTAssertEqual(ownedCopies(app), "0", "+ on a deck page changed the owned copies")
        waitForText(app, "deck-cell-value-kai sa rebel-main", "2")
        // Beside the panel there is no room for both panes: the search lies over the deck.
        element(app, "deck-search-toggle").click()
        XCTAssertTrue(element(app, "deck-add-screen").waitForExistence(timeout: 10))
        select("card-cell-dockside lock up", title: "Dockside Lock-Up", screen: "deck-add-screen", picture: "select-13-add-cards")

        // Each list keeps its own card.
        element(app, "sidebar-wanted").click()
        waitForText(app, "card-panel-title", "Calm Rune")
        assertSelected(app, "wanted-cell-calm rune")
    }

    /// All cards: the menu switches the counts to another printing of the card, and "Card page" opens that one.
    func testAnotherPrintingInThePanel() throws {
        let app = try launch(game: "yu-gi-oh", extra: ["-inspector", "YES"]) { root in
            try self.writePinPrices(in: root)
            try self.writeCollection([StoredRow(productID: 719835, finish: "1st Edition", count: 3,
                                                name: "Swiftwind Panther Warrior (Starlight Rare)")], game: "yu-gi-oh", in: root)
        }
        let cell = app.buttons["card-cell-swiftwind panther warrior"]
        XCTAssertTrue(cell.waitForExistence(timeout: 30))
        XCTAssertTrue(waitUntilSynced(app))
        cell.click()
        let menu = element(app, "card-panel-printing")
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "no menu for a card with two printings")
        // By the identifier alone: a menu button has a title here and no label, and so had the second one of an earlier build.
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "card-panel-printing").count, 1,
                       "VoiceOver reads the menu more than once")
        XCTAssertEqual(menu.label.isEmpty ? menu.title : menu.label, "Printings")
        let facts = element(app, "card-panel-facts")
        let starlightFirst = text(facts).contains("Starlight")
        let other = starlightFirst ? "Super Rare" : "Starlight Rare"
        XCTAssertEqual(ownedCopies(app), starlightFirst ? "3" : "0")
        reveal(app, "card-panel-printing")
        menu.click()
        let item = app.menuItems["Beyond the Brave · BETB-EN001 · \(other) · \(starlightFirst ? "$9.00" : "$3.10")"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "no \(other) in the menu")
        item.click()
        XCTAssertTrue(waitUntil { self.text(facts).contains(other) }, text(facts))
        XCTAssertTrue(waitUntil { self.ownedCopies(app) == (starlightFirst ? "0" : "3") }, ownedCopies(app))
        XCTAssertTrue(cell.isSelected)
        shot("select-14-another-printing")
        reveal(app, "card-panel-page")
        element(app, "card-panel-page").click()
        let line = app.staticTexts["card-facts-line"]
        XCTAssertTrue(line.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntil { self.text(line).contains(other) }, text(line))
    }

    /// All cards: a filter that shows another printing in the selected cell. The ring, the panel and Return mean that one.
    func testThePanelFollowsItsCell() throws {
        let app = launch(game: "yu-gi-oh", extra: ["-inspector", "YES"])
        let cell = app.buttons["card-cell-swiftwind panther warrior"], facts = element(app, "card-panel-facts")
        XCTAssertTrue(cell.waitForExistence(timeout: 30))
        XCTAssertTrue(waitUntilSynced(app))
        for rarity in ["Super Rare", "Starlight Rare"] {
            element(app, "filter-rarity").click()
            let choice = app.menuItems[rarity].firstMatch
            XCTAssertTrue(choice.waitForExistence(timeout: 5), "no \(rarity) in the Rarity menu")
            choice.click()
            XCTAssertTrue(cell.waitForExistence(timeout: 5))
            if rarity == "Super Rare" { cell.click() }
            XCTAssertTrue(waitUntil { facts.exists && self.text(facts).contains(rarity) },
                          "\(rarity): \(facts.exists ? text(facts) : "no panel")")
            XCTAssertTrue(cell.isSelected)
        }
        cell.click()
        app.typeKey(.return, modifierFlags: [])
        let line = app.staticTexts["card-facts-line"]
        XCTAssertTrue(line.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntil { self.text(line).contains("Starlight Rare") }, text(line))
    }

    func testAPrintingThatLeftTheCatalogCanBeSelected() throws {
        let app = try launch(game: "riftbound", extra: ["-screen", "collection", "-inspector", "YES"]) { root in
            try self.writeCollection([StoredRow(productID: 999999, finish: "Normal", count: 2, name: "Gone Card")],
                                     game: "riftbound", in: root)
        }
        let gone = app.buttons["collection-cell-999999-Normal"]
        XCTAssertTrue(gone.waitForExistence(timeout: 30))
        gone.click()
        waitForText(app, "card-panel-title", "Gone Card")
        XCTAssertEqual(text(element(app, "card-panel-facts")), "This printing is not in the catalog any more.")
        XCTAssertFalse(element(app, "card-panel-price").exists)
        XCTAssertFalse(element(app, "wanted-plus").exists, "a printing without a card to want")
        XCTAssertFalse(element(app, "card-add-to-deck").exists)
        reveal(app, "count-minus-Normal")
        element(app, "count-minus-Normal").click()
        waitForText(app, "count-value-Normal", "1")
        shot("select-15-left-the-catalog")
        XCTAssertTrue(waitUntil { (try? self.storedCollection(game: "riftbound"))
                == [StoredRow(productID: 999999, finish: "Normal", count: 1, name: "Gone Card")] })
    }

    /// A game switch makes every stack anew. Each list, a second deck, and the pages with cards of their own (a set, Add
    /// cards) still open a card's page, not SwiftUI's empty one.
    func testEveryListOpensAPageAfterAGameSwitch() throws {
        let app = try launch(game: "cyberpunk", extra: ["-screen", "collection"]) { _ in
            try self.writeUserFile(game: "riftbound", json: """
            {"version": 1,
             "collection": [{"productID": 721334, "finish": "Foil", "count": 2, "condition": "", "name": "Dockside Lock-Up"},
                            {"productID": 999999, "finish": "Normal", "count": 1, "condition": "", "name": "Gone Card"}],
             "forSale": [{"productID": 721334, "finish": "Foil", "count": 1, "name": "Dockside Lock-Up"}],
             "wanted": [{"cardKey": "calm rune", "name": "Calm Rune", "count": 2},
                        {"cardKey": "gone wish", "name": "Gone Wish", "count": 1}],
             "decks": [{"id": "rb1", "name": "Wind", "format": "standard", "active": false,
                        "cards": [{"cardKey": "kai sa rebel", "name": "Kai'Sa, Rebel", "section": "main", "count": 1}]},
                       {"id": "rb2", "name": "Cheap", "format": "standard", "active": false,
                        "cards": [{"cardKey": "dockside lock up", "name": "Dockside Lock-Up", "section": "main", "count": 1}]}]}
            """)
        }
        XCTAssertTrue(waitUntilSynced(app))
        element(app, "game-picker").click()
        XCTAssertTrue(app.menuItems["Riftbound"].firstMatch.waitForExistence(timeout: 5))
        app.menuItems["Riftbound"].firstMatch.click()

        func open(_ cell: String, title: String, line: UInt = #line) {
            let button = app.buttons[cell]
            XCTAssertTrue(button.waitForExistence(timeout: 10), "no \(cell)", line: line)
            openPage(button)
            let shown = app.staticTexts["card-title"]
            XCTAssertTrue(shown.waitForExistence(timeout: 5), "no page from \(cell)", line: line)
            XCTAssertTrue(waitUntil { self.text(shown) == title }, "\(cell) opened \(text(shown))", line: line)
            goBack(app)
            XCTAssertTrue(button.waitForExistence(timeout: 5), "Back from \(cell)", line: line)
        }
        open(Self.foil, title: "Dockside Lock-Up")
        open("collection-cell-999999-Normal", title: "Gone Card")
        element(app, "sidebar-wanted").click()
        open("wanted-cell-calm rune", title: "Calm Rune")
        open("wanted-cell-gone wish", title: "Gone Wish")
        element(app, "sidebar-for-sale").click()
        open("for-sale-cell-721334-Foil", title: "Dockside Lock-Up")
        element(app, "sidebar-all-cards").click()
        open("card-cell-calm rune", title: "Calm Rune")
        element(app, "sidebar-sets").click()
        XCTAssertTrue(element(app, "sets-row-24819").waitForExistence(timeout: 10))
        element(app, "sets-row-24819").click()
        open("set-cell-721337-Normal", title: "Kai'Sa, Rebel")
        element(app, "sidebar-deck-rb1").click()
        open("deck-cell-kai sa rebel-main", title: "Kai'Sa, Rebel")
        element(app, "sidebar-deck-rb2").click()
        open("deck-cell-dockside lock up-main", title: "Dockside Lock-Up")
        XCTAssertTrue(element(app, "deck-add-screen").waitForExistence(timeout: 10))
        open("card-cell-calm rune", title: "Calm Rune")
    }
}

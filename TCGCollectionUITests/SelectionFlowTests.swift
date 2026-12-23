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

    private func sort(_ app: XCUIApplication, _ item: String) {
        element(app, "collection-sort").click()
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
        XCTAssertEqual(text(element(app, "card-panel-facts")), "136/167 · Epic · Gear")
        XCTAssertEqual(text(element(app, "card-panel-owned")), "3")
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
        app.typeText("+-")
        app.typeKey(.leftArrow, modifierFlags: [])
        app.typeKey(.return, modifierFlags: [])
        XCTAssertEqual(text(search), "dockside+-")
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
        for item in ["collection-import", "collection-filter", "collection-sort", "inspector-toggle"] {
            XCTAssertTrue(element(app, item).isHittable, "\(item) is not in the toolbar")
        }
    }

    /// `-inspector stored`: no override, the root's own preference.
    func testTheInspectorIsRemembered() throws {
        let app = try launchCollection(["-inspector", "stored"])
        let file = try XCTUnwrap(root).appending(path: "user/riftbound.json"), before = try Data(contentsOf: file)
        let empty = element(app, "card-panel-empty")
        XCTAssertTrue(empty.waitForExistence(timeout: 5), "not open the first time")
        element(app, "inspector-toggle").click()
        XCTAssertTrue(waitUntil { !empty.exists }, "the button did not hide it")
        // A click never opens what the user closed.
        app.buttons[Self.foil].click()
        assertSelected(app, Self.foil)
        XCTAssertFalse(element(app, "card-panel").exists)
        shot("select-06-closed")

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
}

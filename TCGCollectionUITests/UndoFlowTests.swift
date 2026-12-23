import XCTest

/// Undo on the Mac (efficiency step 1): Edit › Undo and Redo, Cmd-Z and Shift-Cmd-Z, and the message after a change.
final class UndoFlowTests: UITestCase {
    private static let dockside = "dockside lock up"
    private static let oneFoil = [StoredRow(productID: 721334, finish: "Foil", count: 1, name: "Dockside Lock-Up")]

    /// Opens Dockside Lock-Up's page from All cards, with the prices in (the Foil line is the price table's).
    private func openDockside(_ app: XCUIApplication) {
        let card = element(app, "card-cell-\(Self.dockside)")
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntilSynced(app))
        openPage(card)
        XCTAssertTrue(element(app, "count-plus-Foil").waitForExistence(timeout: 10))
    }

    private func waitForText(_ app: XCUIApplication, _ identifier: String, _ expected: String,
                             file: StaticString = #filePath, line: UInt = #line) {
        let target = element(app, identifier)
        XCTAssertTrue(waitUntil { target.exists && self.text(target) == expected },
                      "\(identifier): \(target.exists ? text(target) : "not there"), not \(expected)", file: file, line: line)
    }

    /// Clicks the message's Undo. For a second after a change the message lets clicks through to what lies under it
    /// (`AppModel.messageClickDelay`).
    private func clickMessageUndo(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let button = element(app, "change-message-undo")
        XCTAssertTrue(button.waitForExistence(timeout: 5), "no Undo in the message", file: file, line: line)
        sleep(2)
        XCTAssertTrue(button.exists, "the message left too early", file: file, line: line)
        button.click()
    }

    private func undo(_ app: XCUIApplication) { app.typeKey("z", modifierFlags: .command) }
    private func redo(_ app: XCUIApplication) { app.typeKey("z", modifierFlags: [.command, .shift]) }

    /// The Edit menu's items by title: each one's enabled state (nil: no such item). The menu is closed again.
    private func editMenu(_ app: XCUIApplication, _ titles: [String], picture: String? = nil) -> [Bool?] {
        app.menuBars.menuBarItems["Edit"].click()
        let first = app.menuBars.menuItems["Select All"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5), "the Edit menu did not open")
        let states = titles.map { title -> Bool? in
            let item = app.menuBars.menuItems[title].firstMatch
            return item.exists ? item.isEnabled : nil
        }
        if let picture { shot(picture, of: app.menuBars.menuBarItems["Edit"].menus.firstMatch) }
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(waitUntil { !first.exists || !first.isHittable }, "the Edit menu stayed open")
        return states
    }

    /// The first Cmd-Z comes before the Edit menu was ever opened after the change: a menu item SwiftUI has not brought up
    /// to date would swallow it (`TextUndoWatcher`).
    func testUndoAndRedoFromTheEditMenu() throws {
        let app = launch(game: "riftbound")
        openDockside(app)
        XCTAssertEqual(editMenu(app, ["Undo", "Redo"]), [false, false], "Undo is on with nothing to undo")
        element(app, "count-plus-Foil").click()
        waitForText(app, "count-value-Foil", "1")
        XCTAssertTrue(waitUntil { (try? self.storedCollection(game: "riftbound")) == Self.oneFoil })

        undo(app)
        waitForText(app, "count-value-Foil", "0")
        XCTAssertTrue(waitUntil { (try? self.storedCollection(game: "riftbound")) == [] }, "the row is still in the file")
        redo(app)
        waitForText(app, "count-value-Foil", "1")
        XCTAssertTrue(waitUntil { (try? self.storedCollection(game: "riftbound")) == Self.oneFoil }, "the row is not back")

        XCTAssertEqual(editMenu(app, ["Undo Add Dockside Lock-Up", "Redo"], picture: "undo-01-edit-menu"), [true, false])
        app.menuBars.menuBarItems["Edit"].click()
        app.menuBars.menuItems["Undo Add Dockside Lock-Up"].firstMatch.click()
        waitForText(app, "count-value-Foil", "0")
        XCTAssertEqual(editMenu(app, ["Undo", "Redo Add Dockside Lock-Up"]), [false, true])
    }

    func testTheMessageOffersUndo() throws {
        let app = launch(game: "riftbound")
        openDockside(app)
        XCTAssertFalse(element(app, "change-message").exists, "a message before a change")
        element(app, "count-plus-Foil").click()
        waitForText(app, "change-message", "Added Dockside Lock-Up")
        shot("undo-02-message")
        clickMessageUndo(app)
        waitForText(app, "change-message", "Undid: Add Dockside Lock-Up")
        waitForText(app, "count-value-Foil", "0")
        XCTAssertFalse(element(app, "change-message-undo").exists, "Undo beside what was undone")
        shot("undo-03-message-undone")
        XCTAssertTrue(waitUntil { (try? self.storedCollection(game: "riftbound")) == [] }, "the row is still in the file")
        XCTAssertTrue(waitUntil(timeout: 9) { !self.element(app, "change-message").exists }, "the message stays")
    }

    /// Review Focus 4. On a card page the search field is gone; in a deck's search it keeps the keyboard focus while a
    /// card is added, so there Cmd-Z has two things to take back.
    func testTypedTextAndCardsAreUndoneInOrder() throws {
        let app = try launch(game: "riftbound") { _ in
            try self.writeUserFile(game: "riftbound", json: """
            {"version": 1, "decks": [{"id": "rb1", "name": "Wind", "format": "standard", "active": false, "cards": []}]}
            """)
        }
        XCTAssertTrue(element(app, "card-cell-\(Self.dockside)").waitForExistence(timeout: 20))
        searchField(app).click()
        searchField(app).typeText("dockside")
        openDockside(app)
        element(app, "count-plus-Foil").click()
        waitForText(app, "count-value-Foil", "1")
        undo(app)
        waitForText(app, "count-value-Foil", "0")
        app.toolbars.buttons["Back"].firstMatch.click()
        XCTAssertTrue(waitUntil { self.searchField(app).exists && self.text(self.searchField(app)) == "dockside" },
                      "the typed text went with the card")

        element(app, "sidebar-deck-rb1").click()
        let add = element(app, "deck-add-cards")
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        XCTAssertTrue(waitUntil { add.isEnabled })
        add.click()
        XCTAssertTrue(element(app, "deck-add-screen").waitForExistence(timeout: 10))
        searchField(app).click()
        searchField(app).typeText("dockside")
        let plus = element(app, "deck-add-plus-\(Self.dockside)")
        XCTAssertTrue(plus.waitForExistence(timeout: 10))
        XCTAssertTrue(waitUntil { plus.isEnabled })
        plus.click()
        waitForText(app, "deck-add-value-\(Self.dockside)", "1")
        shot("undo-04-deck-search")
        undo(app)
        waitForText(app, "deck-add-value-\(Self.dockside)", "0")
        XCTAssertEqual(text(searchField(app)), "dockside", "the typed text went with the card")
        undo(app)                                                // no change is left: the typing goes now
        XCTAssertTrue(waitUntil { self.text(self.searchField(app)) != "dockside" }, "typed text is not undone")
        XCTAssertEqual(text(element(app, "deck-add-value-\(Self.dockside)")), "0")
        redo(app)                                                // the text was changed last
        XCTAssertTrue(waitUntil { self.text(self.searchField(app)) == "dockside" }, text(searchField(app)))
        XCTAssertEqual(text(element(app, "deck-add-value-\(Self.dockside)")), "0")
    }

    /// Also: in the Rename sheet Cmd-Z takes back the typing alone.
    func testADeletedDeckComesBack() throws {
        let json = """
        {"version": 1,
         "decks": [{"id": "rb1", "name": "Wind", "format": "standard", "active": false,
                    "cards": [{"cardKey": "kai sa rebel", "name": "Kai'Sa, Rebel", "section": "main", "count": 2}]},
                   {"id": "rb2", "name": "Cheap", "format": "standard", "active": false, "cards": []}]}
        """
        let app = try launch(game: "riftbound", extra: ["-screen", "deck:rb1"]) { _ in
            try self.writeUserFile(game: "riftbound", json: json)
        }
        XCTAssertTrue(element(app, "deck-cell-kai sa rebel-main").waitForExistence(timeout: 20))
        element(app, "deck-cell-plus-kai sa rebel-main").click()
        waitForText(app, "deck-cell-value-kai sa rebel-main", "3")

        element(app, "deck-menu").click()
        app.menuItems["Rename…"].firstMatch.click()
        let field = element(app, "deck-rename-field")
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntil(timeout: 3) { !self.element(app, "change-message").exists }, "the message shows under a sheet")
        field.click()
        field.typeText("y")
        XCTAssertTrue(waitUntil { self.text(field).count == 5 }, text(field))
        undo(app)
        XCTAssertTrue(waitUntil { self.text(field) == "Wind" }, text(field))
        undo(app)                                                // nothing typed is left, and the sheet is open
        element(app, "deck-rename-cancel").click()
        XCTAssertTrue(waitUntil { app.sheets.count == 0 })
        waitForText(app, "deck-cell-value-kai sa rebel-main", "3")

        element(app, "deck-menu").click()
        app.menuItems["Delete Deck…"].firstMatch.click()
        let delete = app.sheets.buttons["Delete"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.click()
        XCTAssertTrue(element(app, "collection-screen").waitForExistence(timeout: 10))
        XCTAssertTrue(waitUntil { !self.element(app, "sidebar-deck-rb1").exists && app.sheets.count == 0 })
        waitForText(app, "change-message", "Deleted deck Wind")
        undo(app)
        let row = element(app, "sidebar-deck-rb1")
        XCTAssertTrue(row.waitForExistence(timeout: 10), "the deck did not come back")
        XCTAssertLessThan(row.frame.minY, element(app, "sidebar-deck-rb2").frame.minY, "it lost its place")
        row.click()
        waitForText(app, "deck-cell-value-kai sa rebel-main", "3")
        XCTAssertTrue(waitUntil {
            let decks = (try? self.storedUserFile(game: "riftbound"))?["decks"] as? [[String: Any]]
            let cards = decks?.first?["cards"] as? [[String: Any]]
            return decks?.map { $0["id"] as? String } == ["rb1", "rb2"] && cards?.first?["count"] as? Int == 3
        }, "\(String(describing: try? storedUserFile(game: "riftbound")))")
    }

    /// Review Focus 5: the message stands in the sidebar, beside everything a click can change: `+`, then `−` on the same
    /// control while the message shows.
    func testTheMessageCoversNoControl() throws {
        let app = try launch(game: "riftbound", extra: ["-screen", "deck:rb1"]) { _ in
            try self.writeUserFile(game: "riftbound", json: Self.emptyDeck)
        }
        let plus = try openAddCards(app)
        plus.click()
        waitForText(app, "deck-add-value-\(Self.dockside)", "1")
        let message = element(app, "change-message")
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(message.frame.maxX, element(app, "deck-add-screen").frame.minX + 1, "it lies over the content")
        XCTAssertLessThanOrEqual(message.frame.maxY, element(app, "status-line").frame.minY + 1, "it lies over the status line")
        shot("undo-05-in-the-sidebar")
        element(app, "deck-add-minus-\(Self.dockside)").click()
        waitForText(app, "deck-add-value-\(Self.dockside)", "0")
    }

    /// With the sidebar hidden the message comes over the content, here over the middle card's count control. A second fast
    /// click on `+` still adds a copy, and does not press the message's Undo.
    func testTwoFastClicksUnderTheMessageAddTwoCopies() throws {
        let app = try launch(game: "riftbound", extra: ["-screen", "deck:rb1"]) { _ in
            try self.writeUserFile(game: "riftbound", json: Self.emptyDeck)
        }
        addTeardownBlock { @MainActor in
            if app.state == .runningForeground { self.showSidebar(app, true) }
        }
        let plus = try openAddCards(app)
        showSidebar(app, false)
        let window = app.windows.firstMatch
        func point(_ frame: CGRect) -> XCUICoordinate {
            // A point of the window: a click on the element would first look whether something covers it.
            window.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: frame.midX - window.frame.minX, dy: frame.midY - window.frame.minY))
        }
        let place = point(plus.frame)
        place.click()
        place.click()
        waitForText(app, "deck-add-value-\(Self.dockside)", "2")
        XCTAssertTrue(element(app, "change-message").exists, "no message without the sidebar")
        shot("undo-06-over-the-content")
        clickMessageUndo(app)
        XCTAssertTrue(waitUntil { self.text(self.element(app, "deck-add-value-\(Self.dockside)")) != "2" }, "Undo did nothing")
        showSidebar(app, true)
    }

    /// Shows or hides the sidebar with the system's button, first in the bar. AppKit keeps that choice in the Debug app's
    /// own preferences, not in the test's root: a test that hides it must show it again for the tests after it.
    private func showSidebar(_ app: XCUIApplication, _ shows: Bool, file: StaticString = #filePath, line: UInt = #line) {
        let row = element(app, "sidebar-collection")
        guard row.exists != shows else { return }
        app.toolbars.buttons.element(boundBy: 0).click()
        XCTAssertTrue(waitUntil { row.exists == shows }, "the sidebar did not change", file: file, line: line)
    }

    private static let emptyDeck = """
    {"version": 1, "decks": [{"id": "rb1", "name": "Wind", "format": "standard", "active": false, "cards": []}]}
    """

    /// The empty deck's card search; gives Dockside Lock-Up's `+`.
    private func openAddCards(_ app: XCUIApplication) throws -> XCUIElement {
        let add = element(app, "deck-empty-add-cards")
        XCTAssertTrue(add.waitForExistence(timeout: 20))
        // A run that was stopped may have left it hidden.
        showSidebar(app, true)
        XCTAssertTrue(waitUntilSynced(app))
        add.click()
        let plus = element(app, "deck-add-plus-\(Self.dockside)")
        XCTAssertTrue(plus.waitForExistence(timeout: 10))
        XCTAssertTrue(waitUntil { plus.isEnabled })
        return plus
    }

    /// The Settings window shows no card: Cmd-Z there changes none. Back in the main window it does.
    func testCmdZInSettingsChangesNoCard() throws {
        let app = launch(game: "riftbound")
        openDockside(app)
        element(app, "count-plus-Foil").click()
        waitForText(app, "count-value-Foil", "1")
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(element(app, "settings-games").waitForExistence(timeout: 5))
        undo(app)
        sleep(1)
        XCTAssertEqual(text(element(app, "count-value-Foil")), "1", "a card changed behind Settings")
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(waitUntil { !self.element(app, "settings-games").exists })
        undo(app)
        waitForText(app, "count-value-Foil", "0")
    }
}

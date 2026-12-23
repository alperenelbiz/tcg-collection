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
        card.click()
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

    /// Review Focus 5: a long deck list in the 450 pt window; the row beside the message takes the click on its `+`.
    func testTheMessageCoversNoControl() throws {
        let cards = (10..<30).map { #"{"cardKey": "card \#($0)", "name": "Card \#($0)", "section": "main", "count": 1}"# }
        let app = try launch(game: "riftbound", extra: ["-screen", "deck:rb1"]) { _ in
            try self.writeUserFile(game: "riftbound", json: """
            {"version": 1, "decks": [{"id": "rb1", "name": "Wind", "format": "standard", "active": false,
                                      "cards": [\(cards.joined(separator: ","))]}]}
            """)
        }
        let list = element(app, "deck-view-list")
        XCTAssertTrue(list.waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntilSynced(app))
        list.click()
        XCTAssertTrue(element(app, "deck-cell-plus-card 10-main").waitForExistence(timeout: 10))
        // The rows scroll by less than their height until one stands beside the message; each look makes a new message.
        var beside: SnapshotElement?, message = CGRect.zero
        for _ in 0..<6 where beside == nil {
            let pluses = elementsInOrder(app, ElementMatch(.any, "identifier BEGINSWITH 'deck-cell-plus-'"))
            let window = app.windows.firstMatch.frame
            let visible = try XCTUnwrap(pluses.first { $0.frame.minY > window.midY && $0.frame.maxY < window.maxY - 60 })
            element(app, visible.identifier).click()
            XCTAssertTrue(element(app, "change-message").waitForExistence(timeout: 5))
            message = element(app, "change-message").frame
            beside = pluses.first { $0.frame.minY >= message.minY && $0.frame.maxY <= message.maxY }
            if beside == nil { element(app, "deck-screen").scroll(byDeltaX: 0, deltaY: -10) }
        }
        let plus = try XCTUnwrap(beside, "no row stood beside the message at \(message)")
        XCTAssertFalse(message.intersects(plus.frame), "the message lies over \(plus.identifier)")
        XCTAssertEqual(message.height, 36, accuracy: 1)
        let value = plus.identifier.replacingOccurrences(of: "-plus-", with: "-value-")
        let before = try XCTUnwrap(Int(text(element(app, value))))
        shot("undo-05-beside-a-control")
        element(app, plus.identifier).click()
        waitForText(app, value, "\(before + 1)")
        XCTAssertTrue(element(app, "change-message").exists, "the message had left before the click")
    }

    /// In a deck's search the message comes over the middle card's count control. A second fast click on `+` still adds a
    /// copy, and does not press the message's Undo.
    func testTwoFastClicksUnderTheMessageAddTwoCopies() throws {
        let app = try launch(game: "riftbound", extra: ["-screen", "deck:rb1"]) { _ in
            try self.writeUserFile(game: "riftbound", json: """
            {"version": 1, "decks": [{"id": "rb1", "name": "Wind", "format": "standard", "active": false, "cards": []}]}
            """)
        }
        let add = element(app, "deck-empty-add-cards")
        XCTAssertTrue(add.waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntilSynced(app))
        add.click()
        let plus = element(app, "deck-add-plus-\(Self.dockside)")
        XCTAssertTrue(plus.waitForExistence(timeout: 10))
        XCTAssertTrue(waitUntil { plus.isEnabled })
        let frame = plus.frame, window = app.windows.firstMatch
        // A point of the window: a click on the element would first look whether something covers it.
        let point = window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.midX - window.frame.minX, dy: frame.midY - window.frame.minY))
        point.click()
        point.click()
        waitForText(app, "deck-add-value-\(Self.dockside)", "2")
        let message = element(app, "change-message")
        XCTAssertTrue(message.exists && message.frame.intersects(frame), "the message does not cover the control")
        shot("undo-06-over-a-control")
        clickMessageUndo(app)
        XCTAssertTrue(waitUntil { self.text(self.element(app, "deck-add-value-\(Self.dockside)")) != "2" }, "Undo did nothing")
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

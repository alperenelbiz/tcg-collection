import XCTest

/// Efficiency step 5: the Mac's deck page, the card search on its left and the deck on its right.
final class DeckWorkspaceFlowTests: UITestCase {
    private static let dockside = "dockside lock up", kaisa = "kai sa rebel", rune = "calm rune"

    private func launchDeck(_ cards: String = "", extra: [String] = []) throws -> XCUIApplication {
        let app = try launch(game: "riftbound", extra: ["-screen", "deck:rb1"] + extra) { _ in
            try self.writeUserFile(game: "riftbound", json: """
            {"version": 1,
             "collection": [{"productID": 721337, "finish": "Normal", "count": 1, "condition": "", "name": "Kai'Sa, Rebel"}],
             "decks": [{"id": "rb1", "name": "Wind", "format": "standard", "active": false, "cards": [\(cards)]},
                       {"id": "rb2", "name": "Other", "format": "standard", "active": false,
                        "cards": [{"cardKey": "calm rune", "name": "Calm Rune", "section": "runes", "count": 1}]}]}
            """)
        }
        XCTAssertTrue(element(app, "deck-screen").waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntilSynced(app))
        return app
    }

    private static let twoCards = """
        {"cardKey": "kai sa rebel", "name": "Kai'Sa, Rebel", "section": "main", "count": 2},
        {"cardKey": "dockside lock up", "name": "Dockside Lock-Up", "section": "main", "count": 1}
        """

    private func stored() -> [String] {
        let decks = (try? storedUserFile(game: "riftbound"))?["decks"] as? [[String: Any]]
        return (decks?.first?["cards"] as? [[String: Any]] ?? []).map {
            "\($0["cardKey"] as? String ?? "")|\($0["section"] as? String ?? "")|\($0["count"] as? Int ?? -1)"
        }
    }

    /// Goal of the spec: a deck built without the pointer. Names and Enter, typed without a pause; then one card is taken
    /// back with Command-Z.
    func testADeckIsBuiltWithTheKeyboardAlone() throws {
        let app = try launchDeck()
        app.typeKey("f", modifierFlags: .command)
        app.typeText("dock\rkai\rkai\rcalm\r")
        XCTAssertTrue(waitUntil { self.stored() == ["\(Self.dockside)|main|1", "\(Self.kaisa)|main|2", "\(Self.rune)|runes|1"] }, "\(stored())")
        XCTAssertEqual(deckSearchField(app).value as? String, "")
        shot("workspace-01-built-by-keyboard")
        app.typeText("\r")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(waitUntil { self.stored() == ["\(Self.dockside)|main|1", "\(Self.kaisa)|main|2"] }, "\(stored())")
        // The keys are still the field's; a name the catalog lacks is said and stays to be corrected.
        app.typeText("zzz\r")
        XCTAssertTrue(element(app, "deck-search-note").waitForExistence(timeout: 5))
        XCTAssertEqual(text(element(app, "deck-search-note")), "No card matches \"zzz\".")
        XCTAssertEqual(deckSearchField(app).value as? String, "zzz")
        XCTAssertEqual(stored().count, 2)
    }

    /// The picture selects and adds nothing; the `+` on it adds; the badge and the row say so.
    func testThePictureSelectsAndTheCrossAdds() throws {
        let app = try launchDeck(Self.twoCards)
        let result = app.buttons["card-cell-\(Self.rune)"]
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        result.click()
        XCTAssertTrue(waitUntil { result.isSelected }, "a click did not select")
        XCTAssertEqual(deckCopies(app, Self.rune), "0")
        XCTAssertEqual(deckCopies(app, Self.kaisa), "2")
        element(app, "deck-add-plus-\(Self.rune)").click()
        XCTAssertTrue(waitUntil { self.deckCopies(app, Self.rune) == "1" })
        XCTAssertTrue(element(app, "deck-cell-\(Self.rune)-runes").waitForExistence(timeout: 5), "no row beside the search")
        shot("workspace-02-both-panes")
        // One selection for both panes.
        let row = app.buttons["deck-cell-\(Self.kaisa)-main"]
        // It stands at the window's edge, where a click is the window's.
        element(app, "deck-screen").coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.85)).scroll(byDeltaX: 0, deltaY: -80)
        XCTAssertTrue(waitUntil { row.frame.maxY < app.windows.firstMatch.frame.maxY - 20 })
        row.click()
        XCTAssertTrue(waitUntil { row.isSelected && !result.isSelected })
        app.typeText("+")
        XCTAssertTrue(waitUntil { self.stored().first == "\(Self.kaisa)|main|3" }, "\(stored())")
    }

    /// "Card Search" hides the search: the large picture shows the card under the pointer. The state and the divider's place
    /// are kept over a relaunch; the window keeps its size.
    func testTheSearchIsHiddenAndTheDividerIsDragged() throws {
        let app = try launchDeck(Self.twoCards)
        let pane = element(app, "deck-add-screen"), divider = element(app, "deck-divider")
        XCTAssertTrue(divider.waitForExistence(timeout: 5), "no divider")
        let before = pane.frame.width
        divider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .click(forDuration: 0.2, thenDragTo: divider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: 40, dy: 0)))
        XCTAssertTrue(waitUntil { abs(pane.frame.width - before - 40) < 4 }, "\(before) became \(pane.frame.width)")
        let dragged = pane.frame.width
        element(app, "deck-search-toggle").click()
        XCTAssertTrue(waitUntil { !pane.exists }, "the search stayed")
        let picture = element(app, "deck-picture")
        XCTAssertTrue(picture.waitForExistence(timeout: 5), "no large picture")
        element(app, "deck-cell-\(Self.dockside)-main").hover()
        XCTAssertTrue(waitUntil { self.text(picture).contains("Dockside Lock-Up") }, text(picture))
        element(app, "deck-cell-\(Self.kaisa)-main").hover()
        XCTAssertTrue(waitUntil { self.text(picture).contains("Kai'Sa, Rebel") }, text(picture))
        shot("workspace-03-search-hidden")
        XCTAssertEqual(app.windows.firstMatch.frame.size, CGSize(width: 900, height: 450))

        quit(app)
        app.launch()
        XCTAssertTrue(element(app, "deck-cell-\(Self.kaisa)-main").waitForExistence(timeout: 20))
        XCTAssertFalse(pane.exists, "the hidden search came back")
        app.menuBars.menuBarItems["View"].click()
        let show = app.menuItems["Show Card Search"].firstMatch
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        show.click()
        XCTAssertTrue(pane.waitForExistence(timeout: 5))
        XCTAssertEqual(pane.frame.width, dragged, accuracy: 2, "the divider's place was not kept")
    }

    /// The summary counts along, and its buttons look at a part of the deck; the last missing copy ends "Missing".
    func testTheSummaryCountsAndLooksAtAPart() throws {
        let app = try launchDeck(Self.twoCards)
        let summary = element(app, "deck-summary")
        XCTAssertTrue(waitUntil { summary.label.hasPrefix("3 cards, ") && summary.label.contains(", 2 missing") }, summary.label)
        let missing = app.buttons["deck-focus-missing"], units = app.buttons["deck-focus-type-Units"]
        XCTAssertTrue(units.waitForExistence(timeout: 5), "no button for the units")
        units.click()
        XCTAssertTrue(waitUntil { units.isSelected })
        shot("workspace-06-units")
        missing.click()
        XCTAssertTrue(waitUntil { missing.isSelected && !units.isSelected })
        shot("workspace-07-missing")
        missing.click()
        XCTAssertTrue(waitUntil { !missing.isSelected }, "a second press did not end it")
        element(app, "deck-cell-plus-\(Self.dockside)-main").click()
        XCTAssertTrue(waitUntil { summary.label.hasPrefix("4 cards, ") }, summary.label)
    }

    /// Beside the card panel a 900 pt window has no room for both panes: the deck shows, and the search opens over it.
    func testWithoutRoomTheSearchOpensOverTheDeck() throws {
        let app = try launchDeck(Self.twoCards, extra: ["-inspector", "YES"])
        let row = element(app, "deck-cell-\(Self.kaisa)-main"), pane = element(app, "deck-add-screen")
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertFalse(pane.exists, "the search hides the deck")
        let toggle = element(app, "deck-search-toggle")
        XCTAssertTrue(toggle.isHittable, "Card Search is not in the toolbar")
        toggle.click()
        XCTAssertTrue(pane.waitForExistence(timeout: 5))
        XCTAssertFalse(row.isHittable, "the deck shows through")
        app.typeText("calm\r")
        XCTAssertTrue(waitUntil { self.stored().last == "\(Self.rune)|runes|1" }, "\(stored())")
        shot("workspace-04-search-over-the-deck")
        XCTAssertEqual(app.windows.firstMatch.frame.size, CGSize(width: 900, height: 450))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(waitUntil { !pane.exists && row.isHittable }, "Escape did not bring the deck back")
        // Another deck does not open behind the search of this one.
        toggle.click()
        XCTAssertTrue(pane.waitForExistence(timeout: 5))
        element(app, "sidebar-deck-rb2").click()
        XCTAssertTrue(element(app, "deck-cell-\(Self.rune)-runes").waitForExistence(timeout: 10))
        XCTAssertFalse(pane.exists)
    }

    /// The context menu's moves are in the Deck menu too, for the selected row; without one they are off.
    func testTheDeckMenuMovesTheSelectedRow() throws {
        let app = try launchDeck(Self.twoCards)
        let row = app.buttons["deck-cell-\(Self.kaisa)-main"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        element(app, "deck-menu").click()
        let moveTo = app.menuItems["Move to"].firstMatch
        XCTAssertTrue(moveTo.waitForExistence(timeout: 5))
        XCTAssertFalse(moveTo.isEnabled, "Move to is on without a card")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(waitUntil { !moveTo.exists })
        row.click()
        XCTAssertTrue(waitUntil { row.isSelected })
        element(app, "deck-menu").click()
        let moveOne = app.menuItems["Move one to"].firstMatch
        XCTAssertTrue(moveOne.waitForExistence(timeout: 5))
        moveOne.hover()
        let sideboard = moveOne.menuItems["Sideboard"].firstMatch
        XCTAssertTrue(sideboard.waitForExistence(timeout: 5))
        shot("workspace-05-deck-menu")
        sideboard.click()
        XCTAssertTrue(waitUntil { self.stored() == ["\(Self.kaisa)|main|1", "\(Self.dockside)|main|1", "\(Self.kaisa)|sideboard|1"] }, "\(stored())")
    }

    /// The toolbar's actions are in the menu bar too: the Deck menu, on a deck's page only.
    func testTheMenuBarHasTheDecksActions() throws {
        let app = try launchDeck(Self.twoCards)
        let row = app.buttons["deck-cell-\(Self.kaisa)-main"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.click()
        XCTAssertTrue(waitUntil { row.isSelected })
        app.menuBars.menuBarItems["Deck"].click()
        for item in ["Paste into Deck…", "Rename Deck…", "Export Deck…", "Active Deck", "Move Card to", "Show Deck as Gallery"] {
            XCTAssertTrue(app.menuItems[item].firstMatch.waitForExistence(timeout: 5) && app.menuItems[item].firstMatch.isEnabled, item)
        }
        shot("workspace-08-menu-bar")
        app.menuItems["Active Deck"].firstMatch.click()
        XCTAssertTrue(element(app, "sidebar-deck-missing-rb1").waitForExistence(timeout: 5), "Active Deck did nothing")
        openPage(row)
        XCTAssertTrue(element(app, "card-page").waitForExistence(timeout: 10))
        app.menuBars.menuBarItems["Deck"].click()
        XCTAssertFalse(app.menuItems["Rename Deck…"].firstMatch.exists, "the deck under a card's page can be renamed")
        app.typeKey(.escape, modifierFlags: [])
        app.menuBars.menuBarItems["View"].click()
        XCTAssertFalse(app.menuItems["Show Card Search"].firstMatch.isEnabled, "Show Card Search is on under a card's page")
        app.typeKey(.escape, modifierFlags: [])
    }
}

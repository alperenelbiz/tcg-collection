import XCTest

/// The Mac's deck page: its header, tools, rows and pictures, and the card search that opens beside it.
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

    /// The `+` on a result adds; the badge and the row beside it say so. The picture adds nothing: it selects the card and
    /// opens the panel, and in a 900 pt window the search then lies over the deck.
    func testThePictureSelectsAndTheCrossAdds() throws {
        let app = try launchDeck(Self.twoCards)
        app.typeKey("f", modifierFlags: .command)
        let result = app.buttons["card-cell-\(Self.rune)"], row = app.buttons["deck-cell-\(Self.kaisa)-main"]
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        XCTAssertEqual(deckCopies(app, Self.rune), "0")
        XCTAssertEqual(deckCopies(app, Self.kaisa), "2")
        element(app, "deck-add-plus-\(Self.rune)").click()
        XCTAssertTrue(waitUntil { self.deckCopies(app, Self.rune) == "1" })
        XCTAssertTrue(element(app, "deck-cell-\(Self.rune)-runes").waitForExistence(timeout: 5), "no row beside the search")
        shot("workspace-02-both-panes")
        result.click()
        XCTAssertTrue(waitUntil { result.isSelected }, "a click did not select")
        XCTAssertTrue(element(app, "card-panel").waitForExistence(timeout: 5), "a press on a result opened no panel")
        XCTAssertEqual(deckCopies(app, Self.rune), "1", "the picture added a copy")
        XCTAssertTrue(waitUntil { !row.exists }, "the deck stands under the search")
        XCTAssertTrue(result.isHittable, "the results went away with the press")
        shot("workspace-02b-search-over-the-deck")
        // One selection for both panes.
        element(app, "inspector-close").click()
        XCTAssertTrue(waitUntil { row.exists && row.isHittable }, "the deck did not come back beside the search")
        row.click()
        XCTAssertTrue(waitUntil { row.isSelected && !(result.exists && result.isSelected) })
        app.typeText("+")
        XCTAssertTrue(waitUntil { self.stored().first == "\(Self.kaisa)|main|3" }, "\(stored())")
    }

    /// A deck opens without the search. The first letter typed into "Add a card" opens it and none is lost; Escape empties the
    /// field, then closes the search; the X closes it; the filters stay. Then the panel: its X, and Escape.
    func testTheSearchOpensByTypingAndCloses() throws {
        let app = try launchDeck(Self.twoCards)
        let pane = element(app, "deck-add-screen"), row = app.buttons["deck-cell-\(Self.kaisa)-main"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertFalse(pane.exists, "a deck opens with the search")
        XCTAssertTrue(app.textFields["deck-add-field"].isHittable, "no field above the deck")
        shot("workspace-10-deck-alone")
        searchInDeck(app, "dockside")
        XCTAssertTrue(app.buttons["card-cell-\(Self.dockside)"].waitForExistence(timeout: 10))
        XCTAssertTrue(waitUntil { self.element(app, "deck-search-hint").exists }, "nothing says what Return does")
        XCTAssertTrue(row.isHittable, "the deck went away")
        shot("workspace-11-search-by-typing")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(waitUntil { self.deckSearchField(app).value as? String == "" }, "Escape did not empty the field")
        XCTAssertTrue(pane.exists, "the first Escape closed the search too")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(waitUntil { !pane.exists }, "the second Escape left the search")

        app.typeKey("f", modifierFlags: .command)
        XCTAssertTrue(pane.waitForExistence(timeout: 5), "Command-F did not open the search")
        element(app, "deck-search-close").click()
        XCTAssertTrue(waitUntil { !pane.exists }, "the X left the search")

        for close in ["X", "Escape"] {
            row.click()
            XCTAssertTrue(element(app, "card-panel").waitForExistence(timeout: 5), "a press opened no panel")
            XCTAssertFalse(element(app, "inspector-toggle").exists, "two buttons for the panel")
            if close == "X" { element(app, "inspector-close").click() } else { app.typeKey(.escape, modifierFlags: []) }
            XCTAssertTrue(waitUntil { !self.element(app, "card-panel").exists }, "\(close) left the panel")
            XCTAssertTrue(waitUntil { row.isSelected }, "\(close) took the selection")
        }
        element(app, "inspector-toggle").click()
        XCTAssertTrue(element(app, "card-panel").waitForExistence(timeout: 5), "the tools' button did not open the panel")
    }

    /// The divider is dragged; the search is closed after a relaunch, and comes back as wide as it was left. The window keeps
    /// its size.
    func testTheDividerIsDraggedAndItsPlaceKept() throws {
        let app = try launchDeck(Self.twoCards)
        let pane = element(app, "deck-add-screen"), divider = element(app, "deck-divider")
        app.typeKey("f", modifierFlags: .command)
        XCTAssertTrue(divider.waitForExistence(timeout: 5), "no divider")
        let before = pane.frame.width
        divider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .click(forDuration: 0.2, thenDragTo: divider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: -24, dy: 0)))
        XCTAssertTrue(waitUntil { abs(pane.frame.width - before + 24) < 4 }, "\(before) became \(pane.frame.width)")
        let dragged = pane.frame.width
        shot("workspace-03-dragged")
        XCTAssertEqual(app.windows.firstMatch.frame.size, CGSize(width: 900, height: 450))

        quit(app)
        app.launch()
        XCTAssertTrue(element(app, "deck-cell-\(Self.kaisa)-main").waitForExistence(timeout: 20))
        XCTAssertFalse(pane.exists, "the search was open at the start")
        app.menuBars.menuBarItems["View"].click()
        let show = app.menuItems["Show Card Search"].firstMatch
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        show.click()
        XCTAssertTrue(pane.waitForExistence(timeout: 5))
        XCTAssertEqual(pane.frame.width, dragged, accuracy: 2, "the divider's place was not kept")
    }

    /// The header counts along; "2 missing" fades the other cards and opens a folded heading that has a missing one. By the
    /// pointer with the facts on one line, then on two beside the card panel.
    func testTheHeaderCountsAndMissingIsPressed() throws {
        let app = try launchDeck(Self.twoCards)
        let summary = element(app, "deck-summary"), missing = app.buttons["deck-header-missing"]
        XCTAssertTrue(waitUntil { summary.label.hasPrefix("3 cards, ") && summary.label.contains(", 2 missing") }, summary.label)
        XCTAssertTrue(missing.label.hasPrefix("2 missing"), missing.label)
        XCTAssertEqual(missing.frame.midY, summary.frame.midY, accuracy: 3, "the facts are not on one line")
        let units = element(app, "deck-heading-main|Units"), row = app.buttons["deck-cell-\(Self.kaisa)-main"]
        units.click()
        XCTAssertTrue(waitUntil { units.value as? String == "folded" && !row.exists }, "the heading did not fold")
        missing.click()
        XCTAssertTrue(waitUntil { missing.isSelected }, "a press on the missing cards did nothing")
        XCTAssertTrue(waitUntil { units.value as? String == "open" && row.exists }, "a missing card stays folded away")
        shot("workspace-07-missing")
        missing.click()
        XCTAssertTrue(waitUntil { !missing.isSelected }, "a second press did not end it")

        row.click()
        XCTAssertTrue(element(app, "card-panel").waitForExistence(timeout: 5))
        shot("workspace-06-beside-the-panel")
        for expected in [true, false] {
            missing.click()
            XCTAssertTrue(waitUntil { missing.isSelected == expected }, "beside the panel a press did nothing")
        }
        element(app, "deck-cell-plus-\(Self.dockside)-main").click()
        XCTAssertTrue(waitUntil { summary.label.hasPrefix("4 cards, ") }, summary.label)
        XCTAssertEqual(app.windows.firstMatch.frame.size, CGSize(width: 900, height: 450))
    }

    /// Folding takes a heading's rows away and is not kept; Group and Sort are, for every deck, and write nothing to the user
    /// folder.
    func testFoldingGroupAndSort() throws {
        let app = try launchDeck(Self.twoCards)
        let file = try XCTUnwrap(root).appending(path: "user/riftbound.json"), before = try Data(contentsOf: file)
        let gear = element(app, "deck-heading-main|Gear"), dockside = app.buttons["deck-cell-\(Self.dockside)-main"]
        let kaisa = app.buttons["deck-cell-\(Self.kaisa)-main"]
        XCTAssertTrue(gear.waitForExistence(timeout: 10))
        XCTAssertEqual(gear.value as? String, "open")
        gear.click()
        XCTAssertTrue(waitUntil { gear.value as? String == "folded" && !dockside.exists }, "Gear did not fold")
        XCTAssertTrue(kaisa.exists, "another heading folded too")
        XCTAssertEqual(deckHeading(app, "main|Gear"), "Gear, 1 card")
        shot("workspace-12-folded")
        gear.click()
        XCTAssertTrue(waitUntil { gear.value as? String == "open" && dockside.exists }, "Gear did not open again")

        deckMenuItem(app, "None", in: "deck-tools-group").click()
        XCTAssertTrue(waitUntil { self.deckHeading(app, "main") == "Main Deck, 3 cards" && !gear.exists }, "not one heading")
        XCTAssertLessThan(dockside.frame.minY, kaisa.frame.minY, "not by name")
        deckMenuItem(app, "Price", in: "deck-tools-sort").click()
        shot("workspace-13-group-none-sort-price")
        XCTAssertEqual(try Data(contentsOf: file), before, "Group or Sort wrote the user folder")

        quit(app)
        app.launch()
        XCTAssertTrue(kaisa.waitForExistence(timeout: 20))
        XCTAssertEqual(deckHeading(app, "main"), "Main Deck, 3 cards", "Group was not kept")
        XCTAssertTrue(waitUntilSynced(app))
        XCTAssertEqual(element(app, "deck-tools-sort").value as? String, "Price", "Sort was not kept")
    }

    /// Beside the card panel a 900 pt window has no room for both panes: the deck shows, and the search opens over it.
    func testWithoutRoomTheSearchOpensOverTheDeck() throws {
        let app = try launchDeck(Self.twoCards, extra: ["-inspector", "YES"])
        let row = element(app, "deck-cell-\(Self.kaisa)-main"), pane = element(app, "deck-add-screen")
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertFalse(pane.exists, "the search hides the deck")
        // The narrow page (366 pt): View stays, without its grey name; since the menus have a chevron Group and Sort have no room
        // beside it and are in "…" (`DeckTools`).
        shot("workspace-14-narrow-tools")
        for menu in ["deck-tools-view", "deck-more"] {
            XCTAssertTrue(element(app, menu).isHittable, "\(menu) has no room")
        }
        element(app, "deck-more").click()
        for menu in ["Group", "Sort"] {
            XCTAssertTrue(app.menuItems[menu].firstMatch.waitForExistence(timeout: 5), "\(menu) is not in …")
        }
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(waitUntil { !app.menuItems["Group"].firstMatch.exists || !app.menuItems["Group"].firstMatch.isHittable })

        searchInDeck(app, "calm")
        XCTAssertFalse(row.exists && row.isHittable, "the deck shows through")
        app.typeText("\r")
        XCTAssertTrue(waitUntil { self.stored().last == "\(Self.rune)|runes|1" }, "\(stored())")
        shot("workspace-04-search-over-the-deck")
        XCTAssertEqual(app.windows.firstMatch.frame.size, CGSize(width: 900, height: 450))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(waitUntil { !pane.exists && row.isHittable }, "Escape did not bring the deck back")
        XCTAssertTrue(element(app, "card-panel-empty").exists, "one Escape closed the panel too")
        // Another deck does not open behind the search of this one.
        app.typeKey("f", modifierFlags: .command)
        XCTAssertTrue(pane.waitForExistence(timeout: 5))
        clickInSidebar(app, "sidebar-deck-rb2")
        XCTAssertTrue(element(app, "deck-cell-\(Self.rune)-runes").waitForExistence(timeout: 10))
        XCTAssertFalse(pane.exists)
    }

    /// The context menu's moves are in "…" too, for the selected row; without one they are off.
    func testTheDeckMenuMovesTheSelectedRow() throws {
        let app = try launchDeck(Self.twoCards)
        let row = app.buttons["deck-cell-\(Self.kaisa)-main"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        element(app, "deck-more").click()
        let moveTo = app.menuItems["Move to"].firstMatch
        XCTAssertTrue(moveTo.waitForExistence(timeout: 5))
        XCTAssertFalse(moveTo.isEnabled, "Move to is on without a card")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(waitUntil { !moveTo.exists })
        row.click()
        XCTAssertTrue(waitUntil { row.isSelected })
        // The press opened the panel, which moves the tools.
        XCTAssertTrue(element(app, "card-panel").waitForExistence(timeout: 5))
        sleep(1)
        element(app, "deck-more").click()
        let moveOne = app.menuItems["Move one to"].firstMatch
        XCTAssertTrue(moveOne.waitForExistence(timeout: 5))
        moveOne.hover()
        let sideboard = moveOne.menuItems["Sideboard"].firstMatch
        XCTAssertTrue(sideboard.waitForExistence(timeout: 5))
        shot("workspace-05-deck-menu")
        sideboard.click()
        XCTAssertTrue(waitUntil { self.stored() == ["\(Self.kaisa)|main|1", "\(Self.dockside)|main|1", "\(Self.kaisa)|sideboard|1"] }, "\(stored())")
    }

    /// The page's actions are in the menu bar too: the Deck menu, on a deck's page only.
    func testTheMenuBarHasTheDecksActions() throws {
        let app = try launchDeck(Self.twoCards)
        let row = app.buttons["deck-cell-\(Self.kaisa)-main"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.click()
        XCTAssertTrue(waitUntil { row.isSelected })
        app.menuBars.menuBarItems["Deck"].click()
        for item in ["Paste into Deck…", "Rename Deck…", "Export Deck…", "Active Deck", "Move Card to", "Show Deck as Gallery", "Group Deck by",
                     "Sort Deck by"] {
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

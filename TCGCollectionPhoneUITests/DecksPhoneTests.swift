import XCTest

/// Phase 6A task 5: the Decks tab on the iPhone (A51): the deck list (the Mac sidebar's rows, missing counts, the
/// unreadable line, "New Deck…"), a deck page's "…" menu, the deck sheets (New Deck and Rename medium, Paste and Sharing
/// large). The fixture catalog's Riftbound cards: Kai'Sa, Rebel; Dockside Lock-Up; Calm Rune (a basic rune).
final class DecksPhoneTests: PhoneUITestCase {
    /// A deck name of 40 characters: it fits the iPhone 17's row, so the test checks only that the row stays inside the
    /// screen (no truncation is seen).
    private static let longName = "The Very Long Deck Name Of Forty Letters"

    /// Kai'Sa ×2 in an active deck, none owned: the deck misses 2. A second deck with a long name, not active; and one deck
    /// this build cannot read (no id).
    private static let missingFile = """
        {"version": 1, "collection": [],
         "decks": [{"id": "rb1", "name": "Wind", "format": "standard", "active": true,
                    "cards": [{"cardKey": "kai sa rebel", "name": "Kai'Sa, Rebel", "section": "main", "count": 2}]},
                   {"id": "rb2", "name": "\(longName)", "format": "standard", "active": false, "cards": []},
                   {"name": "no id"}]}
        """

    /// Two active decks use Kai'Sa ×2 each and 2 are owned, with no sharing answer: one pending card.
    private static let twoDecksOneKaisa = """
        {"version": 1,
         "collection": [{"productID": 721337, "finish": "Normal", "count": 2, "condition": "", "name": "Kai'Sa, Rebel"}],
         "decks": [{"id": "rb1", "name": "Wind", "format": "standard", "active": true,
                    "cards": [{"cardKey": "kai sa rebel", "name": "Kai'Sa, Rebel", "section": "main", "count": 2}]},
                   {"id": "rb2", "name": "Cheap", "format": "standard", "active": true,
                    "cards": [{"cardKey": "kai sa rebel", "name": "Kai'Sa, Rebel", "section": "main", "count": 2}]}]}
        """

    private func tab(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.tabBars.buttons[title].firstMatch
    }

    private func writeUserFile(_ json: String, game: String, root: URL) throws {
        let folder = root.appending(path: "user", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(json.utf8).write(to: folder.appending(path: "\(game).json"))
    }

    private func storedUserFile(game: String) throws -> [String: Any]? {
        let file = try XCTUnwrap(root).appending(path: "user").appending(path: "\(game).json")
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        return try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
    }

    /// The file's decks as `<id>|<cardKey>|<section>|<count>` per card (a deck with no card: `<id>|`).
    private func storedDeckCards(game: String) -> [String] {
        guard let decks = (try? storedUserFile(game: game))?["decks"] as? [[String: Any]] else { return [] }
        return decks.flatMap { deck -> [String] in
            let id = deck["id"] as? String ?? "", cards = deck["cards"] as? [[String: Any]] ?? []
            if cards.isEmpty { return ["\(id)|"] }
            return cards.map { "\(id)|\($0["cardKey"] as? String ?? "")|\($0["section"] as? String ?? "")|\($0["count"] as? Int ?? -1)" }
        }
    }

    private var screen: CGRect { XCUIApplication(bundleIdentifier: Self.debugBundleID).windows.firstMatch.frame }

    /// `element` is hittable and wholly inside the screen.
    private func assertOnScreen(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.isHittable, "\(element.identifier) is not hittable", file: file, line: line)
        XCTAssertTrue(screen.contains(element.frame), "\(element.identifier) \(element.frame) leaves \(screen)",
                      file: file, line: line)
    }

    /// Taps `identifier` once it exists, is enabled and hittable.
    private func tapWhenReady(_ app: XCUIApplication, _ identifier: String, timeout: TimeInterval = 20,
                              file: StaticString = #filePath, line: UInt = #line) {
        let target = element(app, identifier).firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: timeout), "no \(identifier)", file: file, line: line)
        XCTAssertTrue(waitUntil(timeout: timeout) { target.isEnabled && target.isHittable }, "\(identifier) is off",
                      file: file, line: line)
        target.tap()
    }

    /// The deck page's summary reads `prefix…containing`, inside the screen.
    private func assertSummary(_ app: XCUIApplication, _ prefix: String, containing: String = "",
                               file: StaticString = #filePath, line: UInt = #line) {
        let summary = element(app, "deck-summary").firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 20), "no deck-summary", file: file, line: line)
        XCTAssertTrue(waitUntil(timeout: 20) { summary.label.hasPrefix(prefix) && (containing.isEmpty || summary.label.contains(containing)) },
                      "deck-summary: \(summary.label)", file: file, line: line)
        XCTAssertTrue(screen.contains(summary.frame), "\(summary.frame) leaves \(screen)", file: file, line: line)
    }

    /// Decks → New Deck… (a medium sheet) → Create: the deck's page in the Decks tab. "Add cards" under the sentence → `+` on
    /// Calm Rune → back: the page's summary counts `1 card`; the file has the card.
    func testNewDeckAndAddCards() throws {
        let app = launch()
        XCTAssertTrue(tab(app, "Decks").waitForExistence(timeout: 20), "no Decks tab")
        tab(app, "Decks").tap()
        XCTAssertTrue(element(app, "decks-screen").waitForExistence(timeout: 10), "no deck list")
        tapWhenReady(app, "sidebar-new-deck")
        let sheet = element(app, "new-deck-sheet")
        XCTAssertTrue(sheet.waitForExistence(timeout: 10), "no New Deck sheet")
        XCTAssertEqual(element(app, "new-deck-name").value as? String, "Deck")
        // `.medium`: the sheet's content starts about halfway down the screen.
        XCTAssertGreaterThan(sheet.frame.minY, screen.height * 0.35, "the New Deck sheet is not medium: \(sheet.frame)")
        shot("decks-00-new-deck-sheet")
        tapWhenReady(app, "new-deck-create")
        XCTAssertTrue(waitUntil(timeout: 10) { !sheet.exists }, "the New Deck sheet stayed")

        XCTAssertTrue(element(app, "deck-screen").waitForExistence(timeout: 10), "no deck page")
        XCTAssertTrue(tab(app, "Decks").isSelected, "the deck page is not in the Decks tab")
        assertSummary(app, "0 cards, 56 to go")
        tapWhenReady(app, "deck-more")
        for item in ["deck-paste", "deck-rename", "deck-active", "deck-move-up", "deck-move-down", "deck-delete"] {
            XCTAssertTrue(app.buttons[item].firstMatch.waitForExistence(timeout: 5)
                          || element(app, item).exists, "no \(item) in the … menu")
        }
        app.buttons["deck-paste"].firstMatch.tap()
        tapWhenReady(app, "paste-cancel")
        XCTAssertFalse(app.buttons["deck-undo"].firstMatch.isEnabled, "Undo would take the new deck away")
        tapWhenReady(app, "deck-empty-add-cards")
        XCTAssertTrue(element(app, "deck-add-screen").waitForExistence(timeout: 10), "no deck search")
        let key = "calm rune"
        tapWhenReady(app, "deck-add-plus-\(key)", timeout: 30)
        XCTAssertTrue(waitUntil(timeout: 10) { app.buttons["deck-add-plus-\(key)"].firstMatch.value as? String == "1 in the deck" })
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedDeckCards(game: "riftbound").first?.hasSuffix("|\(key)|runes|1") == true },
                      "\(storedDeckCards(game: "riftbound"))")
        app.navigationBars.buttons["Deck"].firstMatch.tap()
        XCTAssertTrue(element(app, "deck-cell-\(key)-runes").waitForExistence(timeout: 10), "no cell after back")
        assertSummary(app, "1 card, 55 to go", containing: "Runes 1 of 12")
        XCTAssertTrue(element(app, "deck-heading-runes").firstMatch.exists, "a deck opens as a list")
        XCTAssertTrue(text(element(app, "deck-summary-warning").firstMatch).contains("Legend: "))
        shot("decks-01-page")
        choose(app, "deck-view-gallery", in: "deck-tools-view")
        XCTAssertTrue(element(app, "deck-section-runes").firstMatch.waitForExistence(timeout: 5), "no gallery")
        XCTAssertTrue(element(app, "deck-cell-\(key)-runes").exists, "no card in the gallery")
        XCTAssertFalse(app.buttons["deck-cell-plus-\(key)-runes"].exists, "steppers under the cards")
    }

    /// The deck list: the active deck missing 2 copies says so; the long name truncates inside the screen; the unreadable
    /// line; a row's tap opens its page.
    func testADeckListShowsMissing() throws {
        let app = launch(extra: ["-screen", "decks"],
                         prepare: { root in try self.writeUserFile(Self.missingFile, game: "riftbound", root: root) })
        XCTAssertTrue(element(app, "decks-screen").waitForExistence(timeout: 20), "no deck list")
        let missing = element(app, "sidebar-deck-missing-rb1")
        XCTAssertTrue(missing.waitForExistence(timeout: 30), "no missing count on Wind")
        XCTAssertEqual(text(missing), "2 missing")
        XCTAssertFalse(element(app, "sidebar-deck-missing-rb2").exists, "a deck that is not active shows a count")
        XCTAssertEqual(text(element(app, "sidebar-deck-inactive-rb2")), "not active")
        let long = element(app, "sidebar-deck-rb2")
        XCTAssertTrue(long.exists, "no long deck row")
        assertOnScreen(long)
        let unreadable = element(app, "sidebar-decks-unreadable")
        XCTAssertTrue(unreadable.exists, "no unreadable line")
        XCTAssertEqual(text(unreadable), "1 deck cannot be read.")
        assertOnScreen(element(app, "sidebar-new-deck"))
        shot("decks-02-list")

        element(app, "sidebar-deck-rb1").tap()
        XCTAssertTrue(element(app, "deck-screen").waitForExistence(timeout: 10), "no deck page")
        assertSummary(app, "2 cards, ", containing: ", 2 missing")
        tapWhenReady(app, "deck-list-back")
        XCTAssertTrue(element(app, "sidebar-deck-rb1").waitForExistence(timeout: 10), "no deck list after Decks")
    }

    /// D11 on the iPhone: `-pasteDeck <file>`: the paste sheet (large) → Read → Create deck: the deck's page in the Decks
    /// tab with its sections; the file has the deck.
    func testPasteADeckOnTheIPhone() throws {
        let file = Self.fixturesDirectory.appending(path: "deck-yugioh.txt").path
        let app = launch(game: "yu-gi-oh", extra: ["-screen", "collection", "-pasteDeck", file])
        let sheet = element(app, "paste-sheet")
        XCTAssertTrue(sheet.waitForExistence(timeout: 20), "no paste sheet")
        XCTAssertLessThan(sheet.frame.minY, screen.height * 0.2, "the paste sheet is not large: \(sheet.frame)")
        tapWhenReady(app, "paste-read", timeout: 30)
        XCTAssertTrue(element(app, "paste-summary").waitForExistence(timeout: 10), "no table")
        XCTAssertEqual(text(element(app, "paste-summary")), "6 cards on 3 lines")
        shot("decks-03-paste")
        tapWhenReady(app, "paste-apply")
        XCTAssertTrue(waitUntil(timeout: 10) { !sheet.exists }, "the paste sheet stayed")
        XCTAssertTrue(element(app, "deck-screen").waitForExistence(timeout: 10), "no deck page")
        XCTAssertTrue(waitUntil(timeout: 10) { self.tab(app, "Decks").isSelected }, "the new deck is not in the Decks tab")
        XCTAssertTrue(waitUntil(timeout: 20) { app.buttons["deck-heading-main|Monsters"].firstMatch.exists }, "no heading")
        assertSummary(app, "3 of 40–60, 37 to go", containing: "6 missing")
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedDeckCards(game: "yu-gi-oh").count == 3 },
                      "\(storedDeckCards(game: "yu-gi-oh"))")
        shot("decks-04-pasted-deck")
    }

    /// E7 on the iPhone: Wanted's "…" menu → Decisions (1)… → the sharing sheet (large) → Share all → Done: the file's
    /// `sharing` says the card is shared, and the card leaves Wanted.
    func testTheSharingSheetOnTheIPhone() throws {
        let app = launch(extra: ["-screen", "wanted"],
                         prepare: { root in try self.writeUserFile(Self.twoDecksOneKaisa, game: "riftbound", root: root) })
        let key = "kai sa rebel"
        XCTAssertTrue(app.buttons["wanted-cell-\(key)"].firstMatch.waitForExistence(timeout: 30), "no pending card")
        tapWhenReady(app, "wanted-more")
        let decisions = app.buttons["wanted-decisions"].firstMatch
        XCTAssertTrue(decisions.waitForExistence(timeout: 10), "no Decisions… in the menu")
        decisions.tap()
        let sheet = element(app, "sharing-sheet")
        XCTAssertTrue(sheet.waitForExistence(timeout: 10), "no sharing sheet")
        XCTAssertLessThan(sheet.frame.minY, screen.height * 0.2, "the sharing sheet is not large: \(sheet.frame)")
        XCTAssertTrue(element(app, "sharing-row-\(key)").exists, "no row")
        assertOnScreen(element(app, "sharing-choice-\(key)"))
        tapWhenReady(app, "sharing-share-all")
        shot("decks-05-sharing")
        tapWhenReady(app, "sharing-done")
        XCTAssertTrue(waitUntil(timeout: 10) { !sheet.exists }, "the sharing sheet stayed")
        XCTAssertTrue(waitUntil(timeout: 10) {
            ((try? self.storedUserFile(game: "riftbound"))?["sharing"] as? [[String: Any]])?
                .contains { $0["cardKey"] as? String == key && $0["shared"] as? Bool == true } == true
        }, "\(String(describing: try? storedUserFile(game: "riftbound")))")
        XCTAssertTrue(waitUntil(timeout: 10) { !app.buttons["wanted-cell-\(key)"].firstMatch.exists },
                      "the shared card stayed on Wanted")
    }
    // MARK: The list view (phase 6A feedback 1, A57, A58)

    /// Kai'Sa ×2 (none owned: 2 missing) and Dockside Lock-Up ×1 (priced in the fixture) in deck rb1.
    private static let listDeck = """
        {"version": 1, "collection": [],
         "decks": [{"id": "rb1", "name": "Wind", "format": "standard", "active": true,
                    "cards": [{"cardKey": "kai sa rebel", "name": "Kai'Sa, Rebel", "section": "main", "count": 2},
                              {"cardKey": "dockside lock up", "name": "Dockside Lock-Up", "section": "main", "count": 1}]}]}
        """

    /// The deck list's row `rb1` → the deck's page, its first card shown.
    private func openListDeck(_ app: XCUIApplication, firstCell: String) {
        XCTAssertTrue(element(app, "sidebar-deck-rb1").waitForExistence(timeout: 20), "no deck row")
        element(app, "sidebar-deck-rb1").tap()
        XCTAssertTrue(element(app, "deck-screen").waitForExistence(timeout: 10), "no deck page")
        XCTAssertTrue(element(app, firstCell).waitForExistence(timeout: 30), "no \(firstCell)")
    }

    /// A press on a tool of the deck page, then on one of its items.
    private func choose(_ app: XCUIApplication, _ item: String, in tool: String, file: StaticString = #filePath, line: UInt = #line) {
        tapWhenReady(app, tool, file: file, line: line)
        let button = app.buttons[item].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "no \(item) in \(tool)", file: file, line: line)
        button.tap()
        XCTAssertTrue(waitUntil(timeout: 5) { !button.exists }, "the menu stayed open", file: file, line: line)
    }

    /// A80 on the iPhone: "…" → Export…: the deck as text, Copy and Done; Done closes it. Copy is not tapped.
    func testExportADeckOnTheIPhone() throws {
        let app = launch(extra: ["-screen", "decks"],
                         prepare: { root in try self.writeUserFile(Self.listDeck, game: "riftbound", root: root) })
        openListDeck(app, firstCell: "deck-cell-kai sa rebel-main")
        tapWhenReady(app, "deck-more")
        let export = app.buttons["deck-export"].firstMatch
        XCTAssertTrue(export.waitForExistence(timeout: 5), "no Export… in the … menu")
        export.tap()
        let sheet = element(app, "deck-export-sheet")
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        XCTAssertEqual(text(element(app, "deck-export-text")).trimmingCharacters(in: .newlines),
                       "Main Deck:\n1 Dockside Lock-Up\n2 Kai'Sa, Rebel")
        XCTAssertTrue(element(app, "deck-export-copy").exists)
        shot("decks-export-phone")
        // The same deck as a picture.
        app.segmentedControls.buttons["Image"].firstMatch.tap()
        let share = app.buttons["image-export-share"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 5), "no Share…")
        XCTAssertTrue(waitUntil(timeout: 30) { share.isEnabled }, "the image is not made")
        XCTAssertFalse(element(app, "deck-export-copy").exists)
        shot("decks-export-image")
        element(app, "deck-export-done").tap()
        XCTAssertTrue(waitUntil(timeout: 5) { !sheet.exists }, "Done left the sheet open")
    }

    /// A79 on the iPhone: a long press on a deck cell of 2 copies → "Move one to" → Sideboard: one copy moves, one stays.
    func testMoveOneCopyToTheSideboardOnTheIPhone() throws { try moveOneCopy(in: "list") }

    func testMoveOneCopyInTheGallery() throws { try moveOneCopy(in: "gallery") }

    private func moveOneCopy(in view: String) throws {
        let app = launch(extra: ["-screen", "decks"],
                         prepare: { root in try self.writeUserFile(Self.listDeck, game: "riftbound", root: root) })
        let kaisaID = "deck-cell-kai sa rebel-main"
        openListDeck(app, firstCell: kaisaID)
        if view == "gallery" { choose(app, "deck-view-gallery", in: "deck-tools-view") }
        element(app, kaisaID).press(forDuration: 1.2)
        let moveOne = app.buttons["Move one to"].firstMatch
        XCTAssertTrue(moveOne.waitForExistence(timeout: 5), "no Move one to in the context menu")
        XCTAssertTrue(app.buttons["Add one to"].firstMatch.exists, "no Add one to in the context menu")
        shot("decks-phone-move-one-menu-\(view)")
        moveOne.tap()
        let sideboard = app.buttons["Sideboard"].firstMatch
        XCTAssertTrue(sideboard.waitForExistence(timeout: 5), "no Sideboard in the submenu")
        sideboard.tap()
        XCTAssertTrue(waitUntil(timeout: 10) {
            self.storedDeckCards(game: "riftbound")
                == ["rb1|kai sa rebel|main|1", "rb1|dockside lock up|main|1", "rb1|kai sa rebel|sideboard|1"]
        }, "\(storedDeckCards(game: "riftbound"))")
    }

    private static let threeCards = """
        {"version": 1, "collection": [],
         "decks": [{"id": "rb1", "name": "Wind", "format": "standard", "active": true,
                    "cards": [{"cardKey": "kai sa rebel", "name": "Kai'Sa, Rebel", "section": "main", "count": 2},
                              {"cardKey": "dockside lock up", "name": "Dockside Lock-Up", "section": "main", "count": 1},
                              {"cardKey": "calm rune", "name": "Calm Rune", "section": "runes", "count": 1}]}]}
        """
    private static let kaisa = "deck-cell-kai sa rebel-main", dockside = "deck-cell-dockside lock up-main"

    private func launchThreeCards(extra: [String] = []) -> XCUIApplication {
        let app = launch(extra: ["-screen", "deck:rb1"] + extra, prepare: { root in
            try self.writeUserFile(Self.threeCards, game: "riftbound", root: root)
            try self.writeDeckPrices(in: root)
        })
        XCTAssertTrue(app.buttons[Self.kaisa].firstMatch.waitForExistence(timeout: 30), "no rows")
        return app
    }

    /// The gallery of a game without piles: a tap on a tile opens its card's sheet, and the tile stands above it.
    func testATileOfTheGrid() {
        let app = launchThreeCards()
        choose(app, "deck-view-gallery", in: "deck-tools-view")
        XCTAssertTrue(element(app, "deck-section-main|Units").firstMatch.waitForExistence(timeout: 10), "no gallery")
        let tile = app.buttons["deck-cell-calm rune-runes"].firstMatch
        for _ in 0..<4 where !(tile.exists && tile.isHittable) { element(app, "deck-screen").swipeUp(velocity: .slow) }
        XCTAssertTrue(tile.isHittable, "no tile")
        tile.tap()
        let sheet = element(app, "card-panel"), title = element(app, "card-panel-title")
        XCTAssertTrue(sheet.waitForExistence(timeout: 10), "a tap on a tile opens no sheet")
        XCTAssertTrue(text(title).contains("Calm Rune"), text(title))
        XCTAssertTrue(waitUntil(timeout: 5) { tile.frame.height > 60 && tile.frame.maxY <= sheet.frame.minY + 0.5 },
                      "the tile is under the sheet: \(tile.frame) \(sheet.frame)")
        shot("deck-grid-sheet")
    }

    /// The header's facts; a tap on "3 missing" presses it (that the other cards fade is seen only in the pictures), a second
    /// one ends that, and so does the last missing copy.
    func testTheHeadersFactsAndItsMissingButton() throws {
        let app = launchThreeCards()
        XCTAssertEqual(text(app.staticTexts["deck-header-name"].firstMatch), "Wind")
        assertSummary(app, "4 cards, ", containing: "3 missing")
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'deck-focus-'")).count, 0, "buttons per type")
        XCTAssertFalse(app.searchFields.firstMatch.exists, "Find in deck")
        let missing = app.buttons["deck-header-missing"].firstMatch
        XCTAssertTrue(waitUntil(timeout: 20) { missing.exists && missing.label.hasPrefix("3 missing") })
        XCTAssertGreaterThanOrEqual(missing.frame.height, 43.5, "no touch target: \(missing.frame)")
        assertOnScreen(missing)
        shot("deck-page-01")
        missing.tap()
        XCTAssertTrue(waitUntil(timeout: 5) { missing.isSelected })
        shot("deck-page-02-missing")
        missing.tap()
        XCTAssertTrue(waitUntil(timeout: 5) { !missing.isSelected })
        missing.tap()
        for (row, copies) in [(Self.kaisa, 2), (Self.dockside, 1)] {
            for _ in 0..<copies { chooseInMenu(app, of: row, "Remove one copy") }
        }
        XCTAssertTrue(waitUntil(timeout: 10) { !missing.exists }, "nothing is missing any more")
        tapWhenReady(app, "deck-undo")
        XCTAssertTrue(waitUntil(timeout: 10) { missing.exists && !missing.isSelected }, "the page stayed faded")
    }

    private func chooseInMenu(_ app: XCUIApplication, of row: String, _ title: String, file: StaticString = #filePath, line: UInt = #line) {
        let cell = app.buttons[row].firstMatch
        XCTAssertTrue(waitUntil(timeout: 10) { cell.isHittable }, "\(row) is out of reach", file: file, line: line)
        cell.press(forDuration: 1.2)
        let item = app.buttons[title].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "no \(title) in the menu", file: file, line: line)
        item.tap()
        XCTAssertTrue(waitUntil(timeout: 5) { !item.exists }, "the menu stayed", file: file, line: line)
    }

    /// Headings fold and open; a card added under a folded one opens it. Group None lists the sections, Sort Price the dearest
    /// first; both hold after a relaunch.
    func testHeadingsFoldAndTheToolsArrangeTheCards() throws {
        let app = launchThreeCards()
        let units = app.buttons["deck-heading-main|Units"].firstMatch, row = app.buttons[Self.kaisa].firstMatch
        XCTAssertTrue(units.label.hasPrefix("Units, 2 cards"), units.label)
        XCTAssertGreaterThanOrEqual(units.frame.height, 43.5, "no touch target")
        XCTAssertGreaterThanOrEqual(row.frame.height, 43.5, "no touch target")
        units.tap()
        XCTAssertTrue(waitUntil(timeout: 5) { !row.exists }, "the heading did not fold")
        XCTAssertEqual(units.value as? String, "folded")
        units.tap()
        XCTAssertTrue(waitUntil(timeout: 5) { row.exists }, "the heading did not open")
        chooseInMenu(app, of: Self.kaisa, "Add one copy")
        XCTAssertTrue(waitUntil(timeout: 10) { row.label.hasPrefix("Kai'Sa, Rebel, ×3 · 3 missing") }, row.label)
        units.tap()
        XCTAssertTrue(waitUntil(timeout: 5) { !row.exists })
        app.buttons["deck-undo"].firstMatch.tap()
        XCTAssertFalse(row.waitForExistence(timeout: 1), "a copy less opened the heading")
        app.buttons["deck-add-cards"].firstMatch.tap()
        tapWhenReady(app, "deck-add-plus-kai sa rebel", timeout: 30)
        XCTAssertTrue(waitUntil(timeout: 10) { app.buttons["deck-add-plus-kai sa rebel"].firstMatch.value as? String == "3 in the deck" })
        app.navigationBars.buttons["Wind"].firstMatch.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 10), "a card added under a folded heading stays hidden")

        choose(app, "deck-group-none", in: "deck-tools-group")
        let main = app.buttons["deck-heading-main"].firstMatch
        XCTAssertTrue(waitUntil(timeout: 5) { main.exists && !units.exists }, "Group None lists no sections")
        let dockside = app.buttons[Self.dockside].firstMatch
        XCTAssertTrue(waitUntil(timeout: 5) { dockside.frame.maxY <= row.frame.minY + 1 }, "not by name: \(dockside.frame) \(row.frame)")
        choose(app, "deck-sort-price", in: "deck-tools-sort")
        XCTAssertEqual(app.buttons["deck-tools-sort"].firstMatch.value as? String, "Price")
        XCTAssertTrue(row.label.contains("$8.00") && dockside.label.contains("$2.00"), "\(row.label) \(dockside.label)")
        XCTAssertTrue(waitUntil(timeout: 5) { row.frame.maxY <= dockside.frame.minY + 1 }, "not by price: \(row.frame) \(dockside.frame)")
        shot("deck-page-03-sections-by-price")

        // The same root again.
        app.terminate()
        app.launch()
        XCTAssertTrue(main.waitForExistence(timeout: 30), "Group was forgotten")
        XCTAssertEqual(app.buttons["deck-tools-group"].firstMatch.value as? String, "None")
        XCTAssertEqual(app.buttons["deck-tools-sort"].firstMatch.value as? String, "Price")
        XCTAssertEqual(app.buttons["deck-tools-view"].firstMatch.value as? String, "List")
    }

    /// Forty rows: the last one stands above the tab bar at the end of the page.
    func testTheLastRowOfALongDeckIsReachable() throws {
        let cards = (10..<50).map { "{\"cardKey\": \"made up \($0)\", \"name\": \"Made up \($0)\", \"section\": \"main\", \"count\": 1}" }.joined(separator: ",")
        let app = launch(extra: ["-screen", "deck:rb1"], prepare: { root in
            try self.writeUserFile("""
                {"version": 1, "collection": [], "decks": [{"id": "rb1", "name": "Wind", "format": "standard", "active": false, "cards": [\(cards)]}]}
                """, game: "riftbound", root: root)
        })
        XCTAssertTrue(element(app, "deck-cell-made up 10-main").waitForExistence(timeout: 30), "no rows")
        let last = element(app, "deck-cell-made up 49-main")
        for _ in 0..<8 { element(app, "deck-screen").swipeUp(velocity: .fast) }
        XCTAssertTrue(waitUntil(timeout: 10) { last.exists && last.frame.height > 0 && last.frame.maxY <= app.tabBars.firstMatch.frame.minY + 0.5 },
                      "the last row is under the tab bar")
    }

    /// The header scrolls away and the bar takes the deck's name; the gallery is one tool away.
    func testTheBarTakesTheNameAndTheGalleryIsATool() throws {
        let app = launchThreeCards(extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let bar = app.staticTexts["deck-bar-name"].firstMatch
        XCTAssertFalse(bar.exists, "the name stands twice")
        shot("deck-page-04-largest")
        for control in ["deck-add-cards", "deck-tools-view", "deck-tools-group", "deck-tools-sort"] {
            assertOnScreen(app.buttons[control].firstMatch)
        }
        let row = app.buttons[Self.kaisa].firstMatch
        XCTAssertLessThanOrEqual(row.frame.maxX, screen.maxX, "\(row.frame)")
        element(app, "deck-screen").swipeUp()
        XCTAssertTrue(waitUntil(timeout: 5) { bar.exists }, "no name in the bar")
        XCTAssertEqual(text(bar), "Wind")
        shot("deck-page-05-largest-scrolled")
        element(app, "deck-screen").swipeDown()
        element(app, "deck-screen").swipeDown()
        XCTAssertTrue(waitUntil(timeout: 5) { !bar.exists }, "the name stayed in the bar")
        choose(app, "deck-view-gallery", in: "deck-tools-view")
        XCTAssertTrue(element(app, "deck-section-main|Units").firstMatch.waitForExistence(timeout: 5), "no gallery")
        shot("deck-page-06-gallery")
    }

    /// Review Focus 3 on the iPhone: a 60-character card name (a card the catalog does not have) is cut in a row as high as the
    /// others. A long name of a card with a price keeps "missing" and the price.
    func testALongNameInThePhoneDeckList() throws {
        let long = "Vanished Cards of the Extraordinarily Long Riftbound Archive"
        XCTAssertEqual(long.count, 60)
        let app = launch(extra: ["-screen", "decks"], prepare: { root in
            try self.writeUserFile("""
                {"version": 1, "collection": [],
                 "decks": [{"id": "rb1", "name": "\(long)", "format": "standard", "active": false,
                            "cards": [{"cardKey": "dockside lock up", "name": "Dockside Lock-Up", "section": "main", "count": 1},
                                      {"cardKey": "vanished long", "name": "\(long)", "section": "main", "count": 1}]}]}
                """, game: "riftbound", root: root)
        })
        let priced = element(app, "deck-cell-dockside lock up-main"), row = element(app, "deck-cell-vanished long-main")
        openListDeck(app, firstCell: "deck-cell-dockside lock up-main")
        XCTAssertTrue(waitUntil(timeout: 30) { priced.label.hasPrefix("Dockside Lock-Up, ×1 · 1 missing, $") }, priced.label)
        XCTAssertTrue(waitUntil(timeout: 10) { row.label == "\(long), ×1, no price" }, row.label)
        for element in [priced, row] { assertOnScreen(element) }
        XCTAssertEqual(row.frame.maxX, priced.frame.maxX, accuracy: 1, "the long name widens its row")
        XCTAssertEqual(row.frame.height, priced.frame.height, accuracy: 1, "the long name wraps")
        XCTAssertLessThan(element(app, "deck-header-name").firstMatch.frame.height, 80, "more than two lines")
        assertOnScreen(app.buttons["deck-header-missing"].firstMatch)
        shot("decks-list-phone-02-long-name")
    }

    /// Magic's piles: a covered card shows 44 pt, and takes the tap and the long press there. The last card is reachable.
    func testACoveredCardOfAPile() throws {
        let creatures = ["Bloodline Recollector", "Stingcaster Mage"], walkers = ["Ajani Resolute", "Chandra, Chill of Compliance"]
        let cards = (creatures + walkers).map { name in
            "{\"cardKey\": \"\(name.lowercased().replacingOccurrences(of: ",", with: ""))\", \"name\": \"\(name)\", \"section\": \"deck\", \"count\": 1}"
        }.joined(separator: ",")
        let app = launch(game: "magic-the-gathering", extra: ["-screen", "deck:m1"], prepare: { root in
            try self.writeUserFile("""
                {"version": 1, "collection": [], "decks": [{"id": "m1", "name": "Piles", "format": "commander", "active": true, "cards": [\(cards)]}]}
                """, game: "magic-the-gathering", root: root)
        })
        let covered = app.buttons["deck-cell-bloodline recollector-deck"].firstMatch
        XCTAssertTrue(covered.waitForExistence(timeout: 30), "no rows")
        choose(app, "deck-view-gallery", in: "deck-tools-view")
        let whole = app.buttons["deck-cell-stingcaster mage-deck"].firstMatch
        XCTAssertTrue(whole.waitForExistence(timeout: 10))
        XCTAssertTrue(waitUntil(timeout: 5) { whole.frame.height > 200 }, "no pile: \(whole.frame)")
        XCTAssertEqual(covered.frame.height, 44, accuracy: 1)
        XCTAssertEqual(covered.frame.maxY, whole.frame.minY, accuracy: 1)
        shot("deck-gallery-01-piles")
        // The strip's lower end, which lies over no other card.
        covered.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).tap()
        let title = app.staticTexts["card-panel-title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10), "no card sheet")
        XCTAssertEqual(text(title), "Bloodline Recollector")
        XCTAssertTrue(waitUntil(timeout: 10) { covered.frame.maxY <= title.frame.minY && covered.frame.minY >= 0 }, "\(covered.frame)")
        shot("deck-gallery-02-sheet")
        app.buttons["card-panel-close"].firstMatch.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !title.exists })
        covered.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).press(forDuration: 1.2)
        let remove = app.buttons["Remove one copy"].firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 5), "no menu")
        shot("deck-gallery-03-menu")
        remove.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !covered.exists }, "the menu was another card's")
        XCTAssertTrue(whole.exists)
        for _ in 0..<3 { element(app, "deck-screen").swipeUp() }
        let last = app.buttons["deck-cell-chandra chill of compliance-deck"].firstMatch
        XCTAssertTrue(waitUntil(timeout: 5) { last.isHittable && last.frame.maxY <= app.tabBars.firstMatch.frame.minY + 0.5 },
                      "the last card is under the tab bar: \(last.frame)")
    }
}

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
        XCTAssertTrue(waitUntil(timeout: 10) { self.text(self.element(app, "deck-add-value-\(key)")) == "1" })
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedDeckCards(game: "riftbound").first?.hasSuffix("|\(key)|runes|1") == true },
                      "\(storedDeckCards(game: "riftbound"))")
        app.navigationBars.buttons["Deck"].firstMatch.tap()
        XCTAssertTrue(element(app, "deck-cell-\(key)-runes").waitForExistence(timeout: 10), "no cell after back")
        assertSummary(app, "1 card, 55 to go", containing: "Runes 1 of 12")
        shot("decks-01-page")
        // Phase 6A task 6 (the carried concern): at the end of the page the last cell's control is above the tab bar.
        let plus = app.buttons["deck-cell-plus-\(key)-runes"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 10), "no cell control")
        for _ in 0..<4 { element(app, "deck-screen").swipeUp(); RunLoop.current.run(until: Date().addingTimeInterval(0.5)) }
        XCTAssertTrue(waitUntil(timeout: 5) { plus.isHittable }, "the cell's control is not on screen")
        XCTAssertLessThanOrEqual(plus.frame.maxY, app.tabBars.firstMatch.frame.minY + 0.5,
                                 "the last cell's control \(plus.frame) is under the tab bar")
        shot("decks-01b-page-end")
    }

    /// The deck list: the active deck missing 2 copies says `2`; the long name truncates inside the screen; the unreadable
    /// line; a row's tap opens its page.
    func testADeckListShowsMissing() throws {
        let app = launch(extra: ["-screen", "decks"],
                         prepare: { root in try self.writeUserFile(Self.missingFile, game: "riftbound", root: root) })
        XCTAssertTrue(element(app, "decks-screen").waitForExistence(timeout: 20), "no deck list")
        let missing = element(app, "sidebar-deck-missing-rb1")
        XCTAssertTrue(missing.waitForExistence(timeout: 30), "no missing count on Wind")
        XCTAssertEqual(text(missing), "2")
        XCTAssertFalse(element(app, "sidebar-deck-missing-rb2").exists, "a deck that is not active shows a count")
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
        XCTAssertTrue(waitUntil(timeout: 20) { self.text(self.element(app, "deck-section-main")) == "Main Deck · 3" })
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

    /// The "…" menu's "View" picker → List. Asserts that `deck-view-list` is found inside `deck-more`.
    private func chooseList(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        tapWhenReady(app, "deck-more", file: file, line: line)
        let list = app.buttons["deck-view-list"].firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 5), "no deck-view-list in the … menu", file: file, line: line)
        XCTAssertTrue(app.buttons["deck-view-gallery"].firstMatch.exists, "no deck-view-gallery in the … menu",
                      file: file, line: line)
        list.tap()
        XCTAssertTrue(waitUntil(timeout: 5) { !list.exists }, "the … menu stayed open", file: file, line: line)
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
        element(app, "deck-export-done").tap()
        XCTAssertTrue(waitUntil(timeout: 5) { !sheet.exists }, "Done left the sheet open")
    }

    /// A79 on the iPhone: a long press on a deck cell of 2 copies → "Move one to" → Sideboard: one copy moves, one stays.
    func testMoveOneCopyToTheSideboardOnTheIPhone() throws {
        let app = launch(extra: ["-screen", "decks"],
                         prepare: { root in try self.writeUserFile(Self.listDeck, game: "riftbound", root: root) })
        let kaisaID = "deck-cell-kai sa rebel-main"
        openListDeck(app, firstCell: kaisaID)
        element(app, kaisaID).press(forDuration: 1.2)
        let moveOne = app.buttons["Move one to"].firstMatch
        XCTAssertTrue(moveOne.waitForExistence(timeout: 5), "no Move one to in the context menu")
        XCTAssertTrue(app.buttons["Add one to"].firstMatch.exists, "no Add one to in the context menu")
        shot("decks-phone-move-one-menu")
        moveOne.tap()
        let sideboard = app.buttons["Sideboard"].firstMatch
        XCTAssertTrue(sideboard.waitForExistence(timeout: 5), "no Sideboard in the submenu")
        sideboard.tap()
        XCTAssertTrue(waitUntil(timeout: 10) {
            self.storedDeckCards(game: "riftbound")
                == ["rb1|kai sa rebel|main|1", "rb1|dockside lock up|main|1", "rb1|kai sa rebel|sideboard|1"]
        }, "\(storedDeckCards(game: "riftbound"))")
    }

    /// A57, A58 on the iPhone: "…" → View → List: each card one two-line row with the gallery's label; the row's `+` is a
    /// 44 pt touch target inside the screen; `+` → the file's count + 1.
    func testTheDeckListOnTheIPhone() throws {
        let app = launch(extra: ["-screen", "decks"],
                         prepare: { root in try self.writeUserFile(Self.listDeck, game: "riftbound", root: root) })
        let kaisaID = "deck-cell-kai sa rebel-main", docksideID = "deck-cell-dockside lock up-main"
        openListDeck(app, firstCell: kaisaID)
        let kaisa = element(app, kaisaID), dockside = element(app, docksideID)
        // Under the summary and two empty sections the second group is below the screen's edge.
        element(app, "deck-screen").swipeUp(velocity: .slow)
        XCTAssertTrue(waitUntil(timeout: 30) { kaisa.label.hasPrefix("Kai'Sa, Rebel, ×2 · 2 missing, ") }, kaisa.label)
        XCTAssertTrue(waitUntil(timeout: 30) { dockside.label.hasPrefix("Dockside Lock-Up, ×1 · 1 missing, $") }, dockside.label)
        let kaisaLabel = kaisa.label, docksideLabel = dockside.label
        let galleryHeight = kaisa.frame.height
        XCTAssertGreaterThan(galleryHeight, 150, "the first time is not the gallery: \(kaisa.frame)")

        chooseList(app)
        XCTAssertTrue(waitUntil(timeout: 10) { kaisa.frame.height < 100 && kaisa.frame.height > 0 },
                      "Kai'Sa is no list row: \(kaisa.frame)")
        XCTAssertEqual(kaisa.label, kaisaLabel)
        XCTAssertEqual(dockside.label, docksideLabel)
        assertOnScreen(kaisa)
        assertOnScreen(dockside)
        let plus = app.buttons["deck-cell-plus-kai sa rebel-main"].firstMatch
        XCTAssertTrue(plus.exists, "no row control")
        assertOnScreen(plus)
        assertOnScreen(app.buttons["deck-cell-minus-kai sa rebel-main"].firstMatch)
        // Half a point of room: a frame can read 43.99999999999994.
        XCTAssertGreaterThanOrEqual(plus.frame.height, 43.5, "the row's + is no touch target: \(plus.frame)")
        // The control is on the row's second line, right of the count; the row's first line is above it.
        XCTAssertLessThan(kaisa.frame.minY, plus.frame.minY, "the control is not on the second line")
        shot("decks-list-phone-01")

        plus.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { self.text(self.element(app, "deck-cell-value-kai sa rebel-main")) == "3" })
        XCTAssertTrue(waitUntil(timeout: 10) {
            self.storedDeckCards(game: "riftbound") == ["rb1|kai sa rebel|main|3", "rb1|dockside lock up|main|1"]
        }, "\(storedDeckCards(game: "riftbound"))")
        XCTAssertTrue(waitUntil(timeout: 10) { kaisa.label.hasPrefix("Kai'Sa, Rebel, ×3 · 3 missing, ") }, kaisa.label)

        // A row's tap opens the card's sheet, and that the card page.
        openPage(kaisa)
        XCTAssertTrue(element(app, "card-page").waitForExistence(timeout: 10), "a list row opens no card page")
    }

    /// Review Focus 3 on the iPhone: a 60-character card name (a card the catalog does not have: its saved name) truncates
    /// in its row; the rows, the priced row's price and every control stay inside the 402 pt screen, and the long row is
    /// no wider than the priced one.
    func testALongNameInThePhoneDeckList() throws {
        let long = "Vanished Cards of the Extraordinarily Long Riftbound Archive"
        XCTAssertEqual(long.count, 60)
        let app = launch(extra: ["-screen", "decks"], prepare: { root in
            try self.writeUserFile("""
                {"version": 1, "collection": [],
                 "decks": [{"id": "rb1", "name": "Long", "format": "standard", "active": false,
                            "cards": [{"cardKey": "dockside lock up", "name": "Dockside Lock-Up", "section": "main", "count": 1},
                                      {"cardKey": "vanished long", "name": "\(long)", "section": "main", "count": 1}]}]}
                """, game: "riftbound", root: root)
        })
        let priced = element(app, "deck-cell-dockside lock up-main"), row = element(app, "deck-cell-vanished long-main")
        openListDeck(app, firstCell: "deck-cell-dockside lock up-main")
        XCTAssertTrue(waitUntil(timeout: 30) { priced.label.hasPrefix("Dockside Lock-Up, ×1 · 1 missing, $") }, priced.label)
        chooseList(app)
        XCTAssertTrue(waitUntil(timeout: 10) { row.frame.height < 100 && row.frame.height > 0 }, "no list row: \(row.frame)")
        XCTAssertTrue(waitUntil(timeout: 10) { row.label == "\(long), ×1, no price" }, row.label)
        for element in [priced, row] { assertOnScreen(element) }
        for key in ["dockside lock up-main", "vanished long-main"] {
            assertOnScreen(app.buttons["deck-cell-plus-\(key)"].firstMatch)
            assertOnScreen(app.buttons["deck-cell-minus-\(key)"].firstMatch)
        }
        XCTAssertEqual(row.frame.maxX, priced.frame.maxX, accuracy: 1, "the long name widens its row")
        XCTAssertEqual(row.frame.height, priced.frame.height, accuracy: 1, "the long name wraps")
        shot("decks-list-phone-02-long-name")
    }
}

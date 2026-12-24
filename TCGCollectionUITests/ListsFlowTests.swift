import AppKit
import PDFKit
import XCTest

/// The click paths of the lists of phase 2C (For Sale, Wanted), on the fixture catalog. The fixture prices give Dockside
/// Lock-Up (721334) Normal $5.12 and Foil ~$9.50; Calm Rune (R02a) (722282) has none; Yu-Gi-Oh! has none (the pin test
/// writes its own).
final class ListsFlowTests: UITestCase {
    /// On a card page, "For sale" of Normal twice: its `+` is then off at the owned count 2. For Sale has one cell with
    /// its count control and "Sold"; the subtitle sums the copies' prices; the file has `forSale` 2.
    func testMarkForSaleOnTheCardPageShowsOnForSale() throws {
        let app = try launch(game: "riftbound", extra: ["-screen", "collection"]) { root in
            try self.writeCollection([StoredRow(productID: 721334, finish: "Normal", count: 2, name: "Dockside Lock-Up"),
                                      StoredRow(productID: 721334, finish: "Foil", count: 1, name: "Dockside Lock-Up")],
                                     game: "riftbound", in: root)
        }
        XCTAssertTrue(waitUntilSynced(app))                     // the prices are in
        let cell = app.buttons["collection-cell-721334-Normal"]
        XCTAssertTrue(cell.waitForExistence(timeout: 20), "the cell is not a link")
        openPage(cell)
        let plus = element(app, "sale-plus-Normal")
        XCTAssertTrue(plus.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Owned"].exists && app.staticTexts["For sale"].exists, "no column titles")
        XCTAssertEqual(text(element(app, "sale-value-Normal")), "0")
        XCTAssertEqual(text(element(app, "sale-value-Foil")), "0")
        XCTAssertFalse(element(app, "sale-minus-Normal").isEnabled, "− is on at 0")
        XCTAssertTrue(element(app, "sale-plus-Foil").isEnabled)
        shot("lists-01-card-page-for-sale-column")
        plus.click()
        plus.click()
        XCTAssertTrue(waitUntil { self.text(self.element(app, "sale-value-Normal")) == "2" }, text(element(app, "sale-value-Normal")))
        XCTAssertFalse(plus.isEnabled, "+ is on at the owned count")
        XCTAssertTrue(element(app, "sale-minus-Normal").isEnabled)
        XCTAssertEqual(text(element(app, "count-value-Normal")), "2")    // the owned count is not touched
        shot("lists-02-card-page-two-for-sale")

        element(app, "sidebar-for-sale").click()
        let saleCell = app.buttons["for-sale-cell-721334-Normal"]
        XCTAssertTrue(saleCell.waitForExistence(timeout: 10))
        XCTAssertEqual(identifiers(forSaleCells(app)), ["for-sale-cell-721334-Normal"])
        XCTAssertEqual(saleCell.label, "Dockside Lock-Up, ×2, Normal, Radiance, $5.12")
        XCTAssertTrue(waitUntil { app.windows.firstMatch.title.hasSuffix("2 copies · 1 printing · $10.24") }, app.windows.firstMatch.title)
        XCTAssertEqual(text(element(app, "for-sale-value-721334-Normal")), "2")
        XCTAssertFalse(element(app, "for-sale-plus-721334-Normal").isEnabled, "+ is on at the owned count")
        XCTAssertTrue(element(app, "for-sale-minus-721334-Normal").isEnabled)
        XCTAssertTrue(element(app, "for-sale-sold-721334-Normal").isEnabled)
        XCTAssertTrue(element(app, "for-sale-sort").exists)
        assertSelectedFill(app, row: "sidebar-for-sale")
        shot("lists-03-for-sale-one-cell")
        XCTAssertTrue(waitUntil { (try? self.storedForSale(game: "riftbound"))
                == [StoredSale(productID: 721334, finish: "Normal", count: 2, name: "Dockside Lock-Up")] },
                      "\(String(describing: try? storedForSale(game: "riftbound")))")
    }

    /// C7: "Sold" asks once; Cancel changes nothing (the file's bytes stay). "Sold all 2" takes both copies out of the
    /// collection and the list, and writes one sold record with today's day and the printing's price. For Sale is then
    /// empty, with its one action; the Collection keeps ×1. "Sold" is off while its dialog is open, so the copies are sold
    /// once (Review Focus 3).
    func testSoldTakesTheCopiesOutOnce() throws {
        let app = try launch(game: "riftbound", extra: ["-screen", "for-sale"]) { _ in
            try self.writeUserFile(game: "riftbound", json: Self.saleFile(owned: 3, forSale: 2))
        }
        let sold = element(app, "for-sale-sold-721334-Normal")
        XCTAssertTrue(sold.waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntilSynced(app))
        XCTAssertTrue(waitUntil { self.element(app, "for-sale-cell-721334-Normal").label == "Dockside Lock-Up, ×2, Normal, Radiance, $5.12" },
                      element(app, "for-sale-cell-721334-Normal").label)
        XCTAssertTrue(app.windows.firstMatch.title.hasSuffix("2 copies · 1 printing · $10.24"), app.windows.firstMatch.title)
        shot("lists-04-for-sale-before-sold")
        let file = try XCTUnwrap(root).appending(path: "user/riftbound.json")
        let before = try Data(contentsOf: file)
        sold.click()
        let cancel = app.sheets.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 5), app.sheets.firstMatch.debugDescription)
        cancel.click()
        XCTAssertTrue(waitUntil { !app.sheets.firstMatch.exists }, "Cancel did not close the dialog")
        XCTAssertTrue(waitUntil { sold.isEnabled }, "Sold stayed off after Cancel")
        XCTAssertEqual(text(element(app, "for-sale-value-721334-Normal")), "2")
        XCTAssertEqual(try Data(contentsOf: file), before, "Cancel changed the file")
        sold.click()
        let all = app.sheets.buttons["Sold all 2"].firstMatch
        XCTAssertTrue(all.waitForExistence(timeout: 5), app.sheets.firstMatch.debugDescription)
        XCTAssertTrue(app.sheets.buttons["Sold 1"].firstMatch.exists)
        XCTAssertTrue(app.sheets.buttons["Cancel"].firstMatch.exists)
        XCTAssertTrue(app.sheets.staticTexts.matching(Self.showing("Sold 2 of Dockside Lock-Up?")).firstMatch.exists,
                      app.sheets.firstMatch.debugDescription)
        XCTAssertFalse(sold.isEnabled, "Sold is on while its dialog is open")
        shot("lists-05-sold-dialog")
        all.click()

        let screen = element(app, "for-sale-screen")
        XCTAssertTrue(screen.descendants(matching: .staticText).matching(Self.showing("Nothing for sale.")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(forSaleCells(app).count, 0)
        XCTAssertFalse(sold.exists)
        let open = element(app, "for-sale-open-collection")
        XCTAssertTrue(open.exists && open.isHittable)
        shot("lists-06-for-sale-empty")
        XCTAssertTrue(waitUntil { (try? self.storedCollection(game: "riftbound"))
                == [StoredRow(productID: 721334, finish: "Normal", count: 1, name: "Dockside Lock-Up")] },
                      "\(String(describing: try? storedCollection(game: "riftbound")))")
        XCTAssertEqual(try storedForSale(game: "riftbound"), [])
        XCTAssertEqual(try storedSold(game: "riftbound"),
                       [StoredSold(productID: 721334, finish: "Normal", count: 2, name: "Dockside Lock-Up", day: Self.today(),
                                   price: 5.12, priceIsLow: false)])

        open.click()                                             // "Open the collection"
        let owned = element(app, "collection-cell-721334-Normal")
        XCTAssertTrue(owned.waitForExistence(timeout: 10))
        XCTAssertTrue(owned.label.hasPrefix("Dockside Lock-Up, ×1, Normal"), owned.label)
        assertSelectedFill(app, row: "sidebar-collection")
        shot("lists-07-collection-after-sold")
    }

    /// One owned, one for sale: the dialog offers "Sold 1" only. After it the printing is gone from the Collection.
    func testSoldOneOfOne() throws {
        let app = try launch(game: "riftbound", extra: ["-screen", "for-sale"]) { _ in
            try self.writeUserFile(game: "riftbound", json: Self.saleFile(owned: 1, forSale: 1, calmRune: true))
        }
        let sold = element(app, "for-sale-sold-721334-Normal")
        XCTAssertTrue(sold.waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntilSynced(app))
        sold.click()
        let one = app.sheets.buttons["Sold 1"].firstMatch
        XCTAssertTrue(one.waitForExistence(timeout: 5), app.sheets.firstMatch.debugDescription)
        let soldAll = NSPredicate(format: "label BEGINSWITH %@", "Sold all")
        XCTAssertEqual(app.sheets.buttons.matching(soldAll).count, 0, "Sold all is offered for one copy")
        XCTAssertTrue(app.sheets.staticTexts.matching(Self.showing("Sold 1 of Dockside Lock-Up?")).firstMatch.exists)
        shot("lists-08-sold-one-dialog")
        one.click()
        XCTAssertTrue(waitUntil { self.forSaleCells(app).count == 0 })
        XCTAssertTrue(waitUntil { (try? self.storedCollection(game: "riftbound"))
                == [StoredRow(productID: 722282, finish: "Normal", count: 1, name: "Calm Rune (R02a)")] },
                      "\(String(describing: try? storedCollection(game: "riftbound")))")
        XCTAssertEqual(try storedSold(game: "riftbound").map(\.count), [1])

        element(app, "sidebar-collection").click()
        XCTAssertTrue(waitUntil { self.identifiers(self.collectionCells(app)) == ["collection-cell-722282-Normal"] },
                      "\(identifiers(collectionCells(app)))")
        shot("lists-09-collection-without-the-sold-printing")
    }

    /// Phase 3B task 7 (E9, spec 5.6): an active deck "Wind" uses 3 Dockside Lock-Up, all 3 owned, 1 for sale. "Sold" opens
    /// the dialog with the message "You use this card in Wind. If you sell it the deck will miss a copy." under its title
    /// (a static text of the sheet); it adds no step: "Sold 1" sells at once. Wanted then lists the card `×1 · 1 for decks`.
    func testSoldWarnsAboutADeck() throws {
        let app = try launch(game: "riftbound", extra: ["-screen", "for-sale"]) { _ in
            try self.writeUserFile(game: "riftbound", json: """
            {"version": 1,
             "collection": [{"productID": 721334, "finish": "Normal", "count": 3, "condition": "", "name": "Dockside Lock-Up"}],
             "forSale": [{"productID": 721334, "finish": "Normal", "count": 1, "name": "Dockside Lock-Up"}],
             "decks": [{"id": "rb1", "name": "Wind", "format": "standard", "active": true,
                        "cards": [{"cardKey": "dockside lock up", "name": "Dockside Lock-Up", "section": "main", "count": 3}]}]}
            """)
        }
        let sold = element(app, "for-sale-sold-721334-Normal")
        XCTAssertTrue(sold.waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntilSynced(app))
        // The join has read the printing (its set and price are in the label): the card key and owned copies are known.
        XCTAssertTrue(waitUntil { self.element(app, "for-sale-cell-721334-Normal").label == "Dockside Lock-Up, ×1, Normal, Radiance, $5.12" },
                      element(app, "for-sale-cell-721334-Normal").label)
        sold.click()
        let one = app.sheets.buttons["Sold 1"].firstMatch
        XCTAssertTrue(one.waitForExistence(timeout: 5), app.sheets.firstMatch.debugDescription)
        let message = "You use this card in Wind. If you sell it the deck will miss a copy."
        XCTAssertTrue(app.sheets.staticTexts.matching(Self.showing(message)).firstMatch.exists, app.sheets.firstMatch.debugDescription)
        XCTAssertTrue(app.sheets.staticTexts.matching(Self.showing("Sold 1 of Dockside Lock-Up?")).firstMatch.exists)
        shot("lists-05c-sold-dialog-names-a-deck", of: app.sheets.firstMatch)
        one.click()
        XCTAssertTrue(waitUntil { !app.sheets.firstMatch.exists }, "Sold 1 did not close the dialog")
        XCTAssertTrue(waitUntil { (try? self.storedSold(game: "riftbound"))?.map(\.count) == [1] },
                      "\(String(describing: try? storedSold(game: "riftbound")))")
        XCTAssertTrue(waitUntil { (try? self.storedCollection(game: "riftbound"))
                == [StoredRow(productID: 721334, finish: "Normal", count: 2, name: "Dockside Lock-Up")] },
                      "\(String(describing: try? storedCollection(game: "riftbound")))")

        element(app, "sidebar-wanted").click()
        let cell = app.buttons["wanted-cell-dockside lock up"]
        XCTAssertTrue(cell.waitForExistence(timeout: 10), "the deck's card is not on Wanted")
        XCTAssertTrue(waitUntil { cell.label == "Dockside Lock-Up, ×1, 1 for decks, $5.12" }, cell.label)
        shot("lists-05d-wanted-after-sold-for-a-deck")
    }

    /// Fix round 1, D4: a double click on "Sold 1" sells one copy once: one record, one copy less owned and for sale.
    /// Final fix C2: Return on the dialog is "Sold 1" (the default button), not "Sold all": it sells exactly one copy.
    func testADoubleClickOnSoldOneSellsOne() throws {
        let app = try launch(game: "riftbound", extra: ["-screen", "for-sale"]) { _ in
            try self.writeUserFile(game: "riftbound", json: Self.saleFile(owned: 4, forSale: 3))
        }
        let sold = element(app, "for-sale-sold-721334-Normal")
        XCTAssertTrue(sold.waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntilSynced(app))
        sold.click()
        let one = app.sheets.buttons["Sold 1"].firstMatch
        XCTAssertTrue(one.waitForExistence(timeout: 5), app.sheets.firstMatch.debugDescription)
        one.doubleClick()
        XCTAssertTrue(waitUntil { self.text(self.element(app, "for-sale-value-721334-Normal")) == "2" },
                      text(element(app, "for-sale-value-721334-Normal")))
        XCTAssertTrue(waitUntil { (try? self.storedSold(game: "riftbound"))?.map(\.count) == [1] },
                      "\(String(describing: try? storedSold(game: "riftbound")))")
        XCTAssertEqual(try storedCollection(game: "riftbound"), [StoredRow(productID: 721334, finish: "Normal", count: 3, name: "Dockside Lock-Up")])
        XCTAssertEqual(try storedForSale(game: "riftbound"), [StoredSale(productID: 721334, finish: "Normal", count: 2, name: "Dockside Lock-Up")])
        XCTAssertFalse(app.sheets.firstMatch.exists)

        // Return: the dialog offers "Sold 1" and "Sold all 2"; the default button sells one copy.
        XCTAssertTrue(waitUntil { sold.isEnabled }, "Sold stayed off after the double click")
        sold.click()
        XCTAssertTrue(app.sheets.buttons["Sold all 2"].firstMatch.waitForExistence(timeout: 5), app.sheets.firstMatch.debugDescription)
        XCTAssertTrue(app.sheets.buttons["Sold 1"].firstMatch.exists)
        shot("lists-05b-sold-dialog-before-return")
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(waitUntil { !app.sheets.firstMatch.exists }, "Return did not close the dialog")
        XCTAssertTrue(waitUntil { (try? self.storedSold(game: "riftbound"))?.map(\.count) == [1, 1] },
                      "\(String(describing: try? storedSold(game: "riftbound")))")
        XCTAssertEqual(text(element(app, "for-sale-value-721334-Normal")), "1")
        XCTAssertEqual(try storedCollection(game: "riftbound"), [StoredRow(productID: 721334, finish: "Normal", count: 2, name: "Dockside Lock-Up")])
        XCTAssertEqual(try storedForSale(game: "riftbound"), [StoredSale(productID: 721334, finish: "Normal", count: 1, name: "Dockside Lock-Up")])
    }

    /// Fix round 1, item B: the dialog follows the live for-sale count. Another device lowers it from 2 to 1 while the
    /// dialog is open (a coordinated write the app reads again): the title says 1 and "Sold all" goes. When nothing is for
    /// sale any more, the dialog closes and nothing was sold.
    func testTheSoldDialogFollowsTheLiveCount() throws {
        let app = try launch(game: "riftbound", extra: ["-screen", "for-sale"]) { _ in
            try self.writeUserFile(game: "riftbound", json: Self.saleFile(owned: 2, forSale: 2))
        }
        let sold = element(app, "for-sale-sold-721334-Normal")
        XCTAssertTrue(sold.waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntilSynced(app))
        sold.click()
        XCTAssertTrue(app.sheets.buttons["Sold all 2"].firstMatch.waitForExistence(timeout: 5), app.sheets.firstMatch.debugDescription)
        XCTAssertTrue(app.sheets.staticTexts.matching(Self.showing("Sold 2 of Dockside Lock-Up?")).firstMatch.exists)
        shot("lists-13-sold-dialog-two-for-sale")

        try changeUserFile(game: "riftbound", json: Self.saleFile(owned: 2, forSale: 1))
        XCTAssertTrue(waitUntil { self.text(self.element(app, "for-sale-value-721334-Normal")) == "1" },
                      "the reload did not reach the app: \(text(element(app, "for-sale-value-721334-Normal")))")
        XCTAssertTrue(app.sheets.staticTexts.matching(Self.showing("Sold 1 of Dockside Lock-Up?")).firstMatch.waitForExistence(timeout: 10),
                      app.sheets.firstMatch.debugDescription)
        let soldAll = NSPredicate(format: "label BEGINSWITH %@", "Sold all")
        XCTAssertTrue(waitUntil { app.sheets.buttons.matching(soldAll).count == 0 }, app.sheets.firstMatch.debugDescription)
        XCTAssertTrue(app.sheets.buttons["Sold 1"].firstMatch.exists)
        shot("lists-14-sold-dialog-after-a-reload")

        try changeUserFile(game: "riftbound", json: Self.saleFile(owned: 2, forSale: 0))
        XCTAssertTrue(waitUntil { !app.sheets.firstMatch.exists }, "the dialog stayed open with nothing for sale")
        let screen = element(app, "for-sale-screen")
        XCTAssertTrue(screen.descendants(matching: .staticText).matching(Self.showing("Nothing for sale.")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(try storedSold(game: "riftbound"), [])
        shot("lists-15-dialog-closed-nothing-for-sale")
    }

    /// Fix round 1, D5: two printings for sale, one without a price. The search narrows the cells and the subtitle (the
    /// Collection's "x of y" form, the sum of the shown printings); `−` at 1 takes a printing off the list.
    func testSearchAndMinusToZeroOnForSale() throws {
        let app = try launch(game: "riftbound", extra: ["-screen", "for-sale"]) { _ in
            try self.writeUserFile(game: "riftbound", json: """
            {"version": 1,
             "collection": [{"productID": 721334, "finish": "Normal", "count": 1, "condition": "", "name": "Dockside Lock-Up"},
                            {"productID": 722282, "finish": "Normal", "count": 1, "condition": "", "name": "Calm Rune (R02a)"}],
             "forSale": [{"productID": 721334, "finish": "Normal", "count": 1, "name": "Dockside Lock-Up"},
                         {"productID": 722282, "finish": "Normal", "count": 1, "name": "Calm Rune (R02a)"}]}
            """)
        }
        let cells = forSaleCells(app)
        XCTAssertTrue(waitUntil(timeout: 20) { cells.count == 2 }, "\(identifiers(cells))")
        XCTAssertTrue(waitUntilSynced(app))
        let title = { app.windows.firstMatch.title }
        XCTAssertTrue(waitUntil { title().hasSuffix("2 copies · 2 printings · $5.12 + 1 without a price") }, title())
        let search = searchField(app)
        search.click()
        search.typeText("rune")
        XCTAssertTrue(waitUntil { self.identifiers(cells) == ["for-sale-cell-722282-Normal"] }, "\(identifiers(cells))")
        XCTAssertTrue(waitUntil { title().hasSuffix("1 of 2 copies · 1 of 2 printings · 1 without a price") }, title())
        shot("lists-16-for-sale-search")
        search.typeKey("a", modifierFlags: .command)
        search.typeKey(.delete, modifierFlags: [])
        XCTAssertTrue(waitUntil { cells.count == 2 }, "\(identifiers(cells))")

        element(app, "for-sale-minus-721334-Normal").click()
        XCTAssertTrue(waitUntil { self.identifiers(cells) == ["for-sale-cell-722282-Normal"] }, "\(identifiers(cells))")
        XCTAssertTrue(waitUntil { title().hasSuffix("1 copy · 1 printing · 1 without a price") }, title())
        XCTAssertTrue(waitUntil { (try? self.storedForSale(game: "riftbound"))
                == [StoredSale(productID: 722282, finish: "Normal", count: 1, name: "Calm Rune (R02a)")] },
                      "\(String(describing: try? storedForSale(game: "riftbound")))")
        XCTAssertEqual(try storedCollection(game: "riftbound").map(\.count), [1, 1], "the owned counts changed")
        shot("lists-17-for-sale-minus-to-zero")
    }

    /// C8: 3 owned, 3 for sale; `−` of the owned count on the card page takes the for-sale count down with it, and the
    /// status line says so once.
    func testOwnedBelowForSaleFollows() throws {
        let app = try launch(game: "riftbound", extra: ["-screen", "for-sale"]) { _ in
            try self.writeUserFile(game: "riftbound", json: Self.saleFile(owned: 3, forSale: 3))
        }
        XCTAssertTrue(waitUntilSynced(app))                     // a later status line would replace the notice
        let cell = app.buttons["for-sale-cell-721334-Normal"]
        XCTAssertTrue(cell.waitForExistence(timeout: 20), "the cell is not a link")
        openPage(cell)
        let minus = element(app, "count-minus-Normal")
        XCTAssertTrue(minus.waitForExistence(timeout: 10))
        XCTAssertEqual(text(element(app, "count-value-Normal")), "3")
        XCTAssertEqual(text(element(app, "sale-value-Normal")), "3")
        XCTAssertFalse(element(app, "sale-plus-Normal").isEnabled)
        minus.click()
        XCTAssertTrue(waitUntil { self.text(self.element(app, "sale-value-Normal")) == "2" }, text(element(app, "sale-value-Normal")))
        XCTAssertEqual(text(element(app, "count-value-Normal")), "2")
        let status = app.staticTexts["status-line"]
        XCTAssertTrue(waitUntil(timeout: 5) { self.text(status) == "1 copy is no longer for sale." }, text(status))
        shot("lists-10-owned-below-for-sale")
        XCTAssertTrue(waitUntil { (try? self.storedForSale(game: "riftbound"))
                == [StoredSale(productID: 721334, finish: "Normal", count: 2, name: "Dockside Lock-Up")] },
                      "\(String(describing: try? storedForSale(game: "riftbound")))")
        XCTAssertEqual(try storedCollection(game: "riftbound"), [StoredRow(productID: 721334, finish: "Normal", count: 2, name: "Dockside Lock-Up")])

        goBack(app)
        XCTAssertTrue(waitUntil { self.element(app, "for-sale-cell-721334-Normal").label == "Dockside Lock-Up, ×2, Normal, Radiance, $5.12" },
                      element(app, "for-sale-cell-721334-Normal").label)
        XCTAssertTrue(waitUntil { app.windows.firstMatch.title.hasSuffix("2 copies · 1 printing · $10.24") }, app.windows.firstMatch.title)
    }

    /// A game file this app must not rewrite (here: a newer version) is read-only for the run. For Sale lists nothing (the
    /// file's lists cannot be read, so no cell carries a control) and is not "Nothing for sale.": its problem line says
    /// why. On a card page the for-sale controls are off with the owned ones and show no number.
    func testARefusedFileTurnsTheSaleControlsOff() throws {
        let newer = Self.saleFile(owned: 2, forSale: 1, version: 9)
        let app = try launch(game: "riftbound", extra: ["-screen", "for-sale"]) { _ in
            try self.writeUserFile(game: "riftbound", json: newer)
        }
        let problem = app.staticTexts["collection-problem"]
        XCTAssertTrue(problem.waitForExistence(timeout: 20))
        XCTAssertEqual(text(problem), "riftbound.json was written by a newer version of the app.")
        XCTAssertTrue(element(app, "for-sale-screen").exists)
        XCTAssertEqual(forSaleCells(app).count, 0)
        XCTAssertFalse(app.staticTexts.matching(Self.showing("Nothing for sale.")).firstMatch.exists,
                       "a refused file is not an empty list")
        shot("lists-11-for-sale-refused-file")

        element(app, "sidebar-all-cards").click()
        let card = element(app, "card-cell-dockside lock up")
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntilSynced(app))
        openPage(card)
        let plus = element(app, "sale-plus-Normal")
        XCTAssertTrue(plus.waitForExistence(timeout: 10))
        for control in ["sale-plus-Normal", "sale-minus-Normal", "sale-plus-Foil", "sale-minus-Foil", "count-plus-Normal",
                        "wanted-plus", "wanted-minus"] {
            XCTAssertFalse(element(app, control).isEnabled, "\(control) is on for a refused file")
        }
        XCTAssertEqual(text(element(app, "sale-value-Normal")), "—")
        XCTAssertEqual(text(element(app, "sale-value-Foil")), "—")
        XCTAssertEqual(text(element(app, "wanted-value")), "—")         // the wanted count is not known either
        XCTAssertFalse(element(app, "wanted-pin").exists)
        XCTAssertEqual(text(element(app, "card-counts-locked")),
                       "The counts cannot change: riftbound.json was written by a newer version of the app.")
        shot("lists-12-card-page-refused-file")
        let file = try XCTUnwrap(root).appending(path: "user/riftbound.json")
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), newer, "the refused file was rewritten")
    }

    // MARK: Wanted (phase 2C task 4)

    /// All cards → Dockside Lock-Up → `wanted-plus` twice: the pin is offered from 1 (not at 0), the owned count is not
    /// touched (C5). Wanted has one cell, `×2` with the card's cheapest price ($5.12, its Normal market price; its Foil is
    /// ~$9.50), and the count control under it; the file has one wanted entry, count 2, no pin.
    func testAddToWantedFromTheCardPage() throws {
        let app = launch(game: "riftbound")
        let card = element(app, "card-cell-dockside lock up")
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntilSynced(app))                     // the prices are in
        openPage(card)
        let plus = element(app, "wanted-plus")
        XCTAssertTrue(plus.waitForExistence(timeout: 10))
        XCTAssertEqual(text(element(app, "wanted-value")), "0")
        XCTAssertFalse(element(app, "wanted-minus").isEnabled, "− is on at 0")
        XCTAssertFalse(element(app, "wanted-pin").exists, "the pin is offered at 0")
        XCTAssertEqual(plus.label, "Want one more")                     // fix round 1: what VoiceOver reads
        XCTAssertEqual(element(app, "wanted-minus").label, "Want one fewer")
        shot("lists-18-card-page-wanted-zero")
        plus.click()
        plus.click()
        XCTAssertTrue(waitUntil { self.text(self.element(app, "wanted-value")) == "2" }, text(element(app, "wanted-value")))
        XCTAssertTrue(element(app, "wanted-minus").isEnabled)
        let pin = element(app, "wanted-pin")
        XCTAssertTrue(pin.exists && pin.label == "Want this printing", pin.label)
        XCTAssertEqual(text(element(app, "count-value-Normal")), "0")    // owning and wanting are apart (C5)
        XCTAssertEqual(text(element(app, "card-owned")), "In your collection: 0")
        shot("lists-19-card-page-wanted-two")

        element(app, "sidebar-wanted").click()
        let cell = app.buttons["wanted-cell-dockside lock up"]
        XCTAssertTrue(cell.waitForExistence(timeout: 10), "the cell is not a link")
        XCTAssertEqual(identifiers(wantedCells(app)), ["wanted-cell-dockside lock up"])
        XCTAssertEqual(cell.label, "Dockside Lock-Up, ×2, $5.12")
        XCTAssertEqual(text(element(app, "wanted-cell-value-dockside lock up")), "2")
        XCTAssertTrue(element(app, "wanted-cell-minus-dockside lock up").isEnabled)
        XCTAssertTrue(waitUntil { app.windows.firstMatch.title.hasSuffix("2 copies · 1 card · $10.24") }, app.windows.firstMatch.title)
        XCTAssertTrue(element(app, "wanted-sort").exists)
        assertSelectedFill(app, row: "sidebar-wanted")
        shot("lists-20-wanted-one-card")
        XCTAssertTrue(waitUntil { (try? self.storedWanted(game: "riftbound"))
                == [StoredWanted(cardKey: "dockside lock up", name: "Dockside Lock-Up", count: 2)] },
                      "\(String(describing: try? storedWanted(game: "riftbound")))")
        XCTAssertEqual(try storedCollection(game: "riftbound"), [])
    }

    /// C2, C12: a pin is the printing on screen and its first finish line. Yu-Gi-Oh!'s Swiftwind Panther Warrior has two
    /// printings; its page opens on 719835 (Starlight Rare, the newest: one set, the higher id). "Other printings" →
    /// 719834 (Super Rare), `wanted-plus`, "Want this printing": the entry saves the card's name (not "(Starlight Rare)")
    /// and pins 719834 1st Edition. Wanted shows that printing's set and that finish's price ($14.50: not its cheapest
    /// finish, $9.00, nor the card's cheapest, $3.10). Fix rounds 1 and 2: on another printing's page the pin is named
    /// ("Pinned to Beyond the Brave · BETB-EN001 · Super Rare") with both choices; "Want this printing" moves it there,
    /// "Any printing" on that pinned page clears it in the file (then it is pinned again), and from the first printing's
    /// page "Any printing" clears it; the cell then shows the cheapest again. The prices are this test's own
    /// (`writePinPrices`).
    func testPinAPrinting() throws {
        let app = try launch(game: "yu-gi-oh") { root in try self.writePinPrices(in: root) }
        let card = element(app, "card-cell-swiftwind panther warrior")
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntilSynced(app))
        XCTAssertTrue(card.label.hasSuffix("$3.10"), "the fixture prices replaced the test's own: \(card.label)")
        openPage(card)
        let facts = app.staticTexts["card-facts-line"]
        XCTAssertTrue(facts.waitForExistence(timeout: 10))
        XCTAssertTrue(text(facts).contains("Starlight Rare"), text(facts))
        let row = element(app, "printing-row-719834")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        // The printing rows are below the test window's edge: scroll down, then click on the row's text (see
        // CatalogFlowTests.testPrintingSwitchByRowText).
        let page = element(app, "card-page")
        page.scroll(byDeltaX: 0, deltaY: -2000)
        XCTAssertTrue(waitUntil { row.isHittable }, "the printing row is not on screen")
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.5)).click()
        XCTAssertTrue(waitUntil { self.text(facts).contains("Super Rare") }, text(facts))
        page.scroll(byDeltaX: 0, deltaY: 2000)
        let plus = element(app, "wanted-plus")
        XCTAssertTrue(waitUntil { plus.isHittable }, "the Wanted line is not on screen")
        plus.click()
        let pin = element(app, "wanted-pin")
        XCTAssertTrue(pin.waitForExistence(timeout: 5))
        XCTAssertEqual(pin.label, "Want this printing")
        pin.click()
        XCTAssertTrue(waitUntil { pin.label == "Any printing" }, pin.label)
        XCTAssertEqual(text(element(app, "wanted-value")), "1")
        // Fix round 1: at 900 pt every finish name of the line reads whole on one line, and the controls fit the window.
        assertFinishLines(app, ["1st Edition", "Unlimited"])
        shot("lists-21-card-page-pinned")
        XCTAssertTrue(waitUntil { (try? self.storedWanted(game: "yu-gi-oh"))
                == [StoredWanted(cardKey: "swiftwind panther warrior", name: "Swiftwind Panther Warrior", count: 1,
                                 pinProductID: 719834, pinFinish: "1st Edition")] },
                      "\(String(describing: try? storedWanted(game: "yu-gi-oh")))")

        element(app, "sidebar-wanted").click()
        let cell = app.buttons["wanted-cell-swiftwind panther warrior"]
        XCTAssertTrue(cell.waitForExistence(timeout: 10), "the cell is not a link")
        XCTAssertTrue(waitUntil { cell.label == "Swiftwind Panther Warrior, ×1, Beyond the Brave, $14.50" }, cell.label)
        XCTAssertTrue(waitUntil { app.windows.firstMatch.title.hasSuffix("1 copy · 1 card · $14.50") }, app.windows.firstMatch.title)
        shot("lists-22-wanted-pinned")

        openPage(cell)                                             // the page opens on the pinned printing
        XCTAssertTrue(waitUntil { self.text(facts).contains("Super Rare") }, text(facts))
        XCTAssertTrue(waitUntil { pin.exists && pin.label == "Any printing" }, pin.label)
        let pinned = element(app, "wanted-pinned"), unpin = element(app, "wanted-unpin")
        XCTAssertFalse(pinned.exists || unpin.exists, "the pinned printing's page names another pin")

        // The pin seen and moved from the other printing's page: 719835.
        showPrinting(app, 719835, facts: facts, rarity: "Starlight Rare")
        XCTAssertTrue(pinned.waitForExistence(timeout: 5))
        // Fix round 2: the line names the printing (one set holds both), not only its set.
        XCTAssertEqual(text(pinned), "Pinned to Beyond the Brave · BETB-EN001 · Super Rare")
        XCTAssertGreaterThan(pinned.frame.height, 20, "the pin line is cut on one line: \(pinned.frame)")   // it wraps
        XCTAssertEqual(pin.label, "Want this printing")
        XCTAssertEqual(unpin.label, "Any printing")
        shot("lists-33-card-page-pinned-elsewhere")
        pin.click()
        XCTAssertTrue(waitUntil { pin.label == "Any printing" && !pinned.exists && !unpin.exists }, pin.label)
        let pinnedTo719835 = [StoredWanted(cardKey: "swiftwind panther warrior", name: "Swiftwind Panther Warrior", count: 1,
                                           pinProductID: 719835, pinFinish: "1st Edition")]
        XCTAssertTrue(waitUntil { (try? self.storedWanted(game: "yu-gi-oh")) == pinnedTo719835 },
                      "\(String(describing: try? storedWanted(game: "yu-gi-oh")))")

        // Fix round 2: "Any printing" on the pinned printing's own page clears the pin in the file; then pinned again.
        pin.click()
        XCTAssertTrue(waitUntil { pin.label == "Want this printing" }, pin.label)
        XCTAssertTrue(waitUntil { (try? self.storedWanted(game: "yu-gi-oh"))
                == [StoredWanted(cardKey: "swiftwind panther warrior", name: "Swiftwind Panther Warrior", count: 1)] },
                      "\(String(describing: try? storedWanted(game: "yu-gi-oh")))")
        pin.click()
        XCTAssertTrue(waitUntil { (try? self.storedWanted(game: "yu-gi-oh")) == pinnedTo719835 },
                      "\(String(describing: try? storedWanted(game: "yu-gi-oh")))")

        // And cleared from the page of 719834, which is not the pinned printing now.
        showPrinting(app, 719834, facts: facts, rarity: "Super Rare")
        XCTAssertTrue(pinned.waitForExistence(timeout: 5))
        XCTAssertEqual(text(pinned), "Pinned to Beyond the Brave · BETB-EN001 · Starlight Rare")
        unpin.click()
        XCTAssertTrue(waitUntil { pin.label == "Want this printing" && !pinned.exists && !unpin.exists }, pin.label)
        goBack(app)
        XCTAssertTrue(waitUntil { cell.label == "Swiftwind Panther Warrior, ×1, $3.10" }, cell.label)
        XCTAssertTrue(app.windows.firstMatch.title.hasSuffix("1 copy · 1 card · $3.10"), app.windows.firstMatch.title)
        shot("lists-23-wanted-any-printing")
        XCTAssertTrue(waitUntil { (try? self.storedWanted(game: "yu-gi-oh"))
                == [StoredWanted(cardKey: "swiftwind panther warrior", name: "Swiftwind Panther Warrior", count: 1)] },
                      "\(String(describing: try? storedWanted(game: "yu-gi-oh")))")
        // No pin key is left behind (not even null).
        let entry = try XCTUnwrap((try storedUserFile(game: "yu-gi-oh")?["wanted"] as? [[String: Any]])?.first)
        XCTAssertEqual(Set(entry.keys), ["cardKey", "name", "count"])
    }

    /// C6: change and remove on the row. Two wanted cards; `+` then `−` twice on Dockside Lock-Up: at 0 its cell goes,
    /// Calm Rune stays; the file and the subtitle agree.
    func testChangeAndRemoveOnTheRow() throws {
        let app = try launch(game: "riftbound", extra: ["-screen", "wanted"]) { _ in
            try self.writeUserFile(game: "riftbound", json: """
            {"version": 1, "collection": [],
             "wanted": [{"cardKey": "dockside lock up", "name": "Dockside Lock-Up", "count": 1},
                        {"cardKey": "calm rune", "name": "Calm Rune", "count": 2}]}
            """)
        }
        let cells = wantedCells(app)
        XCTAssertTrue(waitUntil(timeout: 20) { cells.count == 2 }, "\(identifiers(cells))")
        XCTAssertTrue(waitUntilSynced(app))
        let title = { app.windows.firstMatch.title }
        XCTAssertTrue(waitUntil { title().hasSuffix("3 copies · 2 cards · $5.12 + 1 without a price") }, title())
        XCTAssertEqual(element(app, "wanted-cell-calm rune").label, "Calm Rune, ×2, no price")
        shot("lists-24-wanted-two-cards")
        let value = element(app, "wanted-cell-value-dockside lock up")
        element(app, "wanted-cell-plus-dockside lock up").click()
        XCTAssertTrue(waitUntil { self.text(value) == "2" }, text(value))
        XCTAssertTrue(waitUntil { title().hasSuffix("4 copies · 2 cards · $10.24 + 1 without a price") }, title())
        let minus = element(app, "wanted-cell-minus-dockside lock up")
        minus.click()
        XCTAssertTrue(waitUntil { self.text(value) == "1" }, text(value))
        minus.click()
        XCTAssertTrue(waitUntil { self.identifiers(cells) == ["wanted-cell-calm rune"] }, "\(identifiers(cells))")
        XCTAssertTrue(waitUntil { title().hasSuffix("2 copies · 1 card · 1 without a price") }, title())
        XCTAssertEqual(text(element(app, "wanted-cell-value-calm rune")), "2")
        shot("lists-25-wanted-minus-to-zero")
        XCTAssertTrue(waitUntil { (try? self.storedWanted(game: "riftbound"))
                == [StoredWanted(cardKey: "calm rune", name: "Calm Rune", count: 2)] },
                      "\(String(describing: try? storedWanted(game: "riftbound")))")
    }

    /// Review Focus 4: a wanted card whose key the catalog does not have stays on the list with its saved name, no picture
    /// and no price. Once the catalog is settled, its cell opens a small page that says so and has its count; `−` on the
    /// cell takes it off the list, and Wanted is empty with its one action. Fix round 1: `+` on that page changes it. "Search a card" opens All cards, where a new
    /// entry saves the card's name, not the printing's bracketed product name ("Calm Rune (R02a)").
    func testAWantedCardThatLeftTheCatalogStays() throws {
        let app = try launch(game: "riftbound", extra: ["-screen", "wanted"]) { _ in
            try self.writeUserFile(game: "riftbound", json: """
            {"version": 1, "collection": [], "wanted": [{"cardKey": "gone card", "name": "Gone Card", "count": 1}]}
            """)
        }
        XCTAssertTrue(waitUntilSynced(app))
        let cell = app.buttons["wanted-cell-gone card"]
        XCTAssertTrue(cell.waitForExistence(timeout: 10), "the cell of a card that left a settled catalog is not a link")
        XCTAssertEqual(cell.label, "Gone Card, ×1, no price")
        XCTAssertTrue(app.windows.firstMatch.title.hasSuffix("1 copy · 1 card · 1 without a price"), app.windows.firstMatch.title)
        XCTAssertFalse(element(app, "wanted-catalog-note").exists, "a settled catalog has nothing to say")
        shot("lists-26-wanted-card-not-in-catalog")

        openPage(cell)
        let sentence = app.staticTexts.matching(Self.showing("This card is not in the catalog any more.")).firstMatch
        XCTAssertTrue(sentence.waitForExistence(timeout: 10))
        XCTAssertEqual(text(app.staticTexts["card-title"]), "Gone Card")
        XCTAssertEqual(text(element(app, "wanted-value")), "1")
        XCTAssertFalse(element(app, "wanted-pin").exists, "a card without a printing has nothing to pin")
        XCTAssertFalse(element(app, "wanted-unpin").exists || element(app, "wanted-pinned").exists, "no pin to name")
        // Fix round 1: it can be changed there too.
        element(app, "wanted-plus").click()
        XCTAssertTrue(waitUntil { self.text(self.element(app, "wanted-value")) == "2" }, text(element(app, "wanted-value")))
        XCTAssertTrue(waitUntil { (try? self.storedWanted(game: "riftbound"))
                == [StoredWanted(cardKey: "gone card", name: "Gone Card", count: 2)] },
                      "\(String(describing: try? storedWanted(game: "riftbound")))")
        shot("lists-27-unknown-card-page")
        goBack(app)
        XCTAssertTrue(waitUntil { cell.label == "Gone Card, ×2, no price" }, cell.label)

        let minus = element(app, "wanted-cell-minus-gone card")
        XCTAssertTrue(minus.waitForExistence(timeout: 10))
        minus.click()
        XCTAssertTrue(waitUntil { self.text(self.element(app, "wanted-cell-value-gone card")) == "1" })
        minus.click()
        let screen = element(app, "wanted-screen")
        XCTAssertTrue(screen.descendants(matching: .staticText).matching(Self.showing("Nothing on your wanted list.")).firstMatch
            .waitForExistence(timeout: 10))
        XCTAssertEqual(wantedCells(app).count, 0)
        XCTAssertTrue(element(app, "wanted-search-catalog").isHittable)
        shot("lists-28-wanted-empty")
        XCTAssertTrue(waitUntil { (try? self.storedWanted(game: "riftbound")) == [] },
                      "\(String(describing: try? storedWanted(game: "riftbound")))")

        element(app, "wanted-search-catalog").click()           // "Search a card"
        let rune = element(app, "card-cell-calm rune")
        XCTAssertTrue(rune.waitForExistence(timeout: 10))
        assertSelectedFill(app, row: "sidebar-all-cards")
        openPage(rune)
        let plus = element(app, "wanted-plus")
        XCTAssertTrue(plus.waitForExistence(timeout: 10))
        plus.click()
        XCTAssertTrue(waitUntil { (try? self.storedWanted(game: "riftbound"))
                == [StoredWanted(cardKey: "calm rune", name: "Calm Rune", count: 1)] },
                      "\(String(describing: try? storedWanted(game: "riftbound")))")
    }

    // MARK: The PDF

    /// C10, C11: `-exportPDF` writes For Sale's PDF once the screen's list is read on a settled catalog with prices: one
    /// page with the title, the printing with its for-sale count and its price, the total, and the printing's picture in
    /// the first cell (not the grey block); the test keeps it, and a picture of its page. Then "Make PDF…" (left of Sort)
    /// makes the PDF again and the system's save panel opens; it is cancelled, so nothing is saved (the panel itself is not
    /// driven further).
    func testMakeAPDFOfForSale() throws {
        let app = try launch(game: "riftbound", extra: { ["-screen", "for-sale", "-exportPDF", $0.appending(path: "out.pdf").path] }) { _ in
            try self.writeUserFile(game: "riftbound", json: Self.saleFile(owned: 3, forSale: 2))
        }
        let out = try XCTUnwrap(root).appending(path: "out.pdf")
        XCTAssertTrue(waitUntil(timeout: 20) { FileManager.default.fileExists(atPath: out.path) }, "no PDF at \(out.path)")
        let data = try Data(contentsOf: out)
        XCTAssertEqual(data.prefix(4), Data("%PDF".utf8))
        let pdf = try XCTUnwrap(PDFDocument(data: data))
        XCTAssertEqual(pdf.pageCount, 1)
        let page = try XCTUnwrap(pdf.page(at: 0))
        let pageText = page.string ?? ""
        for shown in ["Riftbound — For Sale — ", "Dockside Lock-Up", "×2", "$5.12", "2 copies · $10.24", "1 / 1"] {
            XCTAssertTrue(pageText.contains(shown), "\(shown) is not on the page: \(pageText)")
        }
        keep(data, name: "pdf-01-for-sale", page: page)
        try assertPictureInFirstCell(of: data)

        let button = element(app, "for-sale-pdf")
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        XCTAssertTrue(waitUntil { button.isEnabled }, "Make PDF… is off on a read list")
        XCTAssertTrue(element(app, "for-sale-sort").exists)
        XCTAssertLessThan(button.frame.minX, element(app, "for-sale-sort").frame.minX, "Make PDF… is not left of Sort")
        shot("pdf-02-for-sale-make-pdf-button")
        button.click()
        // The system's panel (identifiers of AppKit's save panel): "Export As:" with the suggested name, "Export", "Cancel".
        let cancel = app.sheets.buttons["CancelButton"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 10), "no save panel: \(app.sheets.firstMatch.debugDescription)")
        XCTAssertTrue(app.sheets.buttons["OKButton"].firstMatch.exists, app.sheets.firstMatch.debugDescription)
        let name = app.sheets.textFields["saveAsNameTextField"].firstMatch.value as? String ?? ""
        XCTAssertTrue(name.hasPrefix("riftbound-for-sale-\(Self.today())"), name)
        XCTAssertFalse(name.hasSuffix(".pdf.pdf"), name)
        shot("pdf-03-for-sale-save-panel")
        cancel.click()
        XCTAssertTrue(waitUntil { !app.sheets.firstMatch.exists }, "the save panel stayed open")
        XCTAssertTrue(waitUntil { button.isEnabled }, "Make PDF… stayed off after the panel")
        XCTAssertFalse(text(app.staticTexts["status-line"]).hasPrefix("The PDF could not be saved"), "a cancel was said as a failure")
    }

    /// `-exportPDF` on Wanted: one page with the title, the cards with their totals, the priced card's price (its
    /// cheapest printing's, $5.12) first, the total, and that card's picture in the first cell. Phase 3B task 5: an active
    /// deck misses 2 Dockside Lock-Up (hand-added 3: ×5) and 2 Kai'Sa, Rebel (only from the deck: ×2); the total line sums
    /// the totals.
    func testMakeAPDFOfWanted() throws {
        let app = try launch(game: "riftbound", extra: { ["-screen", "wanted", "-exportPDF", $0.appending(path: "pdf/wanted.pdf").path] }) { root in
            try FileManager.default.createDirectory(at: root.appending(path: "pdf"), withIntermediateDirectories: true)
            try self.writeUserFile(game: "riftbound", json: """
            {"version": 1, "collection": [],
             "wanted": [{"cardKey": "dockside lock up", "name": "Dockside Lock-Up", "count": 3},
                        {"cardKey": "calm rune", "name": "Calm Rune", "count": 2}],
             "decks": [{"id": "rb1", "name": "Wind", "format": "standard", "active": true,
                        "cards": [{"cardKey": "dockside lock up", "name": "Dockside Lock-Up", "section": "main", "count": 2},
                                  {"cardKey": "kai sa rebel", "name": "Kai'Sa, Rebel", "section": "main", "count": 2}]}]}
            """)
        }
        let out = try XCTUnwrap(root).appending(path: "pdf/wanted.pdf")
        XCTAssertTrue(waitUntil(timeout: 20) { FileManager.default.fileExists(atPath: out.path) }, "no PDF at \(out.path)")
        let data = try Data(contentsOf: out)
        let pdf = try XCTUnwrap(PDFDocument(data: data))
        XCTAssertEqual(pdf.pageCount, 1)
        let page = try XCTUnwrap(pdf.page(at: 0))
        let pageText = page.string ?? ""
        for shown in ["Riftbound — Wanted — ", "Dockside Lock-Up", "×5", "$5.12", "Calm Rune", "×2", "Rebel",
                      "9 copies · $25.60 + 2 without a price"] {
            XCTAssertTrue(pageText.contains(shown), "\(shown) is not on the page: \(pageText)")
        }
        let dockside = try XCTUnwrap(pageText.range(of: "Dockside Lock-Up")), calm = try XCTUnwrap(pageText.range(of: "Calm Rune"))
        XCTAssertLessThan(dockside.lowerBound, calm.lowerBound, "the priced card is not first")
        keep(data, name: "pdf-07-wanted", page: page)
        try assertPictureInFirstCell(of: data)
        XCTAssertTrue(element(app, "wanted-pdf").waitForExistence(timeout: 10))
    }

    /// Phase 3B task 5 (E5, A17, A24): an active deck misses 2 Dockside Lock-Up (none owned, none hand-added). Wanted lists
    /// it `×2 · 2 for decks` and the subtitle counts it; its control shows the hand-added 0 with `−` off. `+` on the cell:
    /// `×3 · 2 for decks`, and the file's `wanted` has that card ×1 (nothing of the decks' part). The deck set not active:
    /// only the hand-added part stays (`×1`); active again: `×3 · 2 for decks`. The card page says "+ 2 for decks" beside
    /// its Wanted control; owning 2 there makes the cell `×1`.
    func testADecksMissingCardIsOnWanted() throws {
        let app = try launch(game: "riftbound", extra: ["-screen", "wanted"]) { _ in
            try self.writeUserFile(game: "riftbound", json: """
            {"version": 1, "collection": [],
             "decks": [{"id": "rb1", "name": "Wind", "format": "standard", "active": true,
                        "cards": [{"cardKey": "dockside lock up", "name": "Dockside Lock-Up", "section": "main", "count": 2}]}]}
            """)
        }
        let cell = app.buttons["wanted-cell-dockside lock up"]
        XCTAssertTrue(cell.waitForExistence(timeout: 20), "the decks' card is not a link on Wanted")
        XCTAssertTrue(waitUntilSynced(app))
        let title = { app.windows.firstMatch.title }
        XCTAssertTrue(waitUntil { cell.label == "Dockside Lock-Up, ×2, 2 for decks, $5.12" }, cell.label)
        XCTAssertTrue(waitUntil { title().hasSuffix("2 copies · 1 card · $10.24") }, title())
        let value = element(app, "wanted-cell-value-dockside lock up")
        XCTAssertEqual(text(value), "0")
        XCTAssertFalse(element(app, "wanted-cell-minus-dockside lock up").isEnabled, "− is on at a hand-added 0")
        XCTAssertEqual(try storedWanted(game: "riftbound"), [])
        shot("lists-40-wanted-from-a-deck")

        element(app, "wanted-cell-plus-dockside lock up").click()
        XCTAssertTrue(waitUntil { self.text(value) == "1" }, text(value))
        XCTAssertTrue(waitUntil { cell.label == "Dockside Lock-Up, ×3, 2 for decks, $5.12" }, cell.label)
        XCTAssertTrue(waitUntil { title().hasSuffix("3 copies · 1 card · $15.36") }, title())
        XCTAssertTrue(waitUntil { (try? self.storedWanted(game: "riftbound"))
                == [StoredWanted(cardKey: "dockside lock up", name: "Dockside Lock-Up", count: 1)] },
                      "\(String(describing: try? storedWanted(game: "riftbound")))")
        shot("lists-41-wanted-hand-and-deck")

        // The deck set not active: only the hand-added part stays; active again: the decks' part is back.
        toggleActive(app)
        XCTAssertTrue(waitUntil { cell.label == "Dockside Lock-Up, ×1, $5.12" }, cell.label)
        XCTAssertTrue(waitUntil { title().hasSuffix("1 copy · 1 card · $5.12") }, title())
        toggleActive(app)
        XCTAssertTrue(waitUntil { cell.label == "Dockside Lock-Up, ×3, 2 for decks, $5.12" }, cell.label)

        // The card page: the control is the hand-added 1, "+ 2 for decks" beside it; owning 2 takes the decks' part away.
        openPage(cell)
        let forDecks = element(app, "wanted-for-decks")
        XCTAssertTrue(forDecks.waitForExistence(timeout: 10))
        XCTAssertEqual(text(forDecks), "+ 2 for decks")
        XCTAssertEqual(text(element(app, "wanted-value")), "1")
        // The pin button stays whole: it goes under the count row when "+ 2 for decks" takes the room; the window stays
        // 900 pt and the button inside it.
        let pin = element(app, "wanted-pin"), window = app.windows.firstMatch.frame
        XCTAssertEqual(pin.label, "Want this printing")
        XCTAssertEqual(window.width, 900, accuracy: 1, "the Wanted line widened the window")
        XCTAssertLessThanOrEqual(pin.frame.maxX, window.maxX, "the pin button leaves the window: \(pin.frame)")
        XCTAssertGreaterThanOrEqual(pin.frame.width, 100, "the pin button is cut: \(pin.frame)")
        shot("lists-42-card-page-for-decks")
        let ownPlus = element(app, "count-plus-Normal")
        ownPlus.click()
        XCTAssertTrue(waitUntil { self.text(forDecks) == "+ 1 for decks" }, text(forDecks))
        ownPlus.click()
        XCTAssertTrue(waitUntil { !forDecks.exists }, "the decks' part stayed after owning enough")
        XCTAssertEqual(text(element(app, "wanted-value")), "1")
        goBack(app)
        XCTAssertTrue(waitUntil { cell.label == "Dockside Lock-Up, ×1, $5.12" }, cell.label)
        XCTAssertTrue(waitUntil { title().hasSuffix("1 copy · 1 card · $5.12") }, title())
        shot("lists-43-wanted-owned-enough")
        XCTAssertEqual(try storedWanted(game: "riftbound"), [StoredWanted(cardKey: "dockside lock up", name: "Dockside Lock-Up", count: 1)])
    }

    /// Opens the deck rb1 and flips Deck ▸ Active, then shows Wanted again.
    private func toggleActive(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        element(app, "sidebar-deck-rb1").click()
        XCTAssertTrue(element(app, "deck-cell-dockside lock up-main").waitForExistence(timeout: 10), "the deck page did not open",
                      file: file, line: line)
        element(app, "deck-menu").click()
        let active = app.menuItems["Active"].firstMatch
        XCTAssertTrue(active.waitForExistence(timeout: 5), "no Active item", file: file, line: line)
        active.click()
        element(app, "sidebar-wanted").click()
    }

    /// A23: Swiftwind Panther Warrior has two printings; its page opens on the newest, 719835 ($3.10, the card's cheapest).
    /// An active deck misses 1 copy and its line holds 719834: the Wanted cell shows that printing and its own cheapest
    /// finish price (Unlimited $9.00), and opens that printing's page. The prices are this test's own (`writePinPrices`).
    func testTheDecksPrintingShowsOnWanted() throws {
        let app = try launch(game: "yu-gi-oh", extra: ["-screen", "wanted"]) { root in
            try self.writePinPrices(in: root)
            try self.writeUserFile(game: "yu-gi-oh", json: """
            {"version": 1, "collection": [],
             "decks": [{"id": "yg1", "name": "Wind", "format": "standard", "active": true,
                        "cards": [{"cardKey": "swiftwind panther warrior", "name": "Swiftwind Panther Warrior", "section": "main",
                                   "count": 1, "productID": 719834}]}]}
            """)
        }
        let cell = app.buttons["wanted-cell-swiftwind panther warrior"]
        XCTAssertTrue(cell.waitForExistence(timeout: 20), "the decks' card is not a link on Wanted")
        XCTAssertTrue(waitUntilSynced(app))
        XCTAssertTrue(waitUntil { cell.label == "Swiftwind Panther Warrior, ×1, 1 for decks, $9.00" }, cell.label)
        XCTAssertTrue(waitUntil { app.windows.firstMatch.title.hasSuffix("1 copy · 1 card · $9.00") }, app.windows.firstMatch.title)
        shot("lists-44-wanted-decks-printing")
        openPage(cell)
        let facts = app.staticTexts["card-facts-line"]
        XCTAssertTrue(facts.waitForExistence(timeout: 10))
        XCTAssertTrue(waitUntil { self.text(facts).contains("Super Rare") }, text(facts))
        XCTAssertEqual(text(element(app, "wanted-for-decks")), "+ 1 for decks")
        XCTAssertEqual(try storedWanted(game: "yu-gi-oh"), [])
    }

    /// C11: an export goes on while a card page is open on the list's stack, and ends in the save panel when the list is on
    /// show again; leaving the screen (the sidebar) cancels one: when the screen is back, there is no panel and the button
    /// is idle.
    /// `-pictureDelay 6000` keeps each export waiting for its picture (a cell's download of the same picture is joined).
    func testAnExportGoesOnUnderACardPageAndStopsOnAnotherScreen() throws {
        let app = try launch(game: "riftbound", extra: ["-screen", "for-sale", "-pictureDelay", "6000"]) { _ in
            try self.writeUserFile(game: "riftbound", json: """
            {"version": 1,
             "collection": [{"productID": 721334, "finish": "Normal", "count": 2, "condition": "", "name": "Dockside Lock-Up"}],
             "forSale": [{"productID": 721334, "finish": "Normal", "count": 1, "name": "Dockside Lock-Up"}],
             "wanted": [{"cardKey": "calm rune", "name": "Calm Rune", "count": 1}]}
            """)
        }
        let cell = app.buttons["for-sale-cell-721334-Normal"]
        XCTAssertTrue(cell.waitForExistence(timeout: 20), "the cell is not a link")
        let button = element(app, "for-sale-pdf")
        XCTAssertTrue(waitUntil { button.isEnabled })
        button.click()
        XCTAssertTrue(waitUntil(timeout: 3) { button.label.hasPrefix("Making PDF…") }, button.label)
        shot("pdf-04-for-sale-making-pdf")
        openPage(cell)                                             // a card page on For Sale's own stack
        XCTAssertTrue(element(app, "card-page").waitForExistence(timeout: 5))
        RunLoop.current.run(until: Date().addingTimeInterval(8))   // the export's picture arrives meanwhile
        XCTAssertTrue(element(app, "card-page").exists)
        goBack(app)
        // The export went on under the page: its PDF is made, and the save panel opens once the list is on show again
        // (macOS 27 does not present it over a pushed page).
        let cancel = app.sheets.buttons["CancelButton"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 10), "the export stopped when a card page was opened")
        shot("pdf-05-save-panel-after-a-card-page")
        cancel.click()
        XCTAssertTrue(waitUntil { !app.sheets.firstMatch.exists })

        element(app, "sidebar-wanted").click()
        XCTAssertTrue(app.buttons["wanted-cell-calm rune"].waitForExistence(timeout: 10))
        let wanted = element(app, "wanted-pdf")
        XCTAssertTrue(waitUntil { wanted.isEnabled })
        wanted.click()
        XCTAssertTrue(waitUntil(timeout: 3) { wanted.label.hasPrefix("Making PDF…") }, wanted.label)
        element(app, "sidebar-collection").click()               // Wanted's stack goes away: its export is cancelled
        XCTAssertTrue(element(app, "collection-screen").waitForExistence(timeout: 5))
        RunLoop.current.run(until: Date().addingTimeInterval(8))   // longer than the picture's delay
        element(app, "sidebar-wanted").click()
        XCTAssertTrue(wanted.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntil { wanted.isEnabled && !wanted.label.hasPrefix("Making PDF…") }, wanted.label)
        XCTAssertFalse(app.sheets.firstMatch.exists, "a cancelled export opened the save panel")
        shot("pdf-06-wanted-after-a-cancelled-export")
    }

    // MARK: Pages kept per screen (phase 2C task 4, fix round 1)

    /// An open card page survives a visit to another screen, on all four screens: open a page, switch the sidebar to the
    /// next screen and back, and the same page is there; Back then shows the screen's own gallery. (Before this fix a
    /// stack that left the window emptied its path.)
    func testAnOpenCardPageSurvivesASwitchOfScreen() throws {
        let app = try launch(game: "riftbound", extra: ["-screen", "all-cards"]) { _ in
            try self.writeUserFile(game: "riftbound", json: """
            {"version": 1,
             "collection": [{"productID": 721334, "finish": "Normal", "count": 2, "condition": "", "name": "Dockside Lock-Up"}],
             "wanted": [{"cardKey": "calm rune", "name": "Calm Rune", "count": 1}],
             "forSale": [{"productID": 721334, "finish": "Normal", "count": 1, "name": "Dockside Lock-Up"}]}
            """)
        }
        XCTAssertTrue(waitUntilSynced(app))                     // every cell is a link
        // Each screen's cell is on its root only: it marks the screen's own gallery.
        let screens: [(sidebar: String, cell: String, title: String)] = [
            ("sidebar-all-cards", "card-cell-dockside lock up", "Dockside Lock-Up"),
            ("sidebar-collection", "collection-cell-721334-Normal", "Dockside Lock-Up"),
            ("sidebar-wanted", "wanted-cell-calm rune", "Calm Rune"),
            ("sidebar-for-sale", "for-sale-cell-721334-Normal", "Dockside Lock-Up"),
        ]
        let page = element(app, "card-page")
        for (index, screen) in screens.enumerated() {
            element(app, screen.sidebar).click()
            let cell = app.buttons[screen.cell]
            XCTAssertTrue(cell.waitForExistence(timeout: 10), "\(screen.cell) is not a link")
            openPage(cell)
            XCTAssertTrue(page.waitForExistence(timeout: 10), "no page from \(screen.cell)")
            XCTAssertTrue(waitUntil { self.text(app.staticTexts["card-title"]) == screen.title }, text(app.staticTexts["card-title"]))

            let next = screens[(index + 1) % screens.count]
            element(app, next.sidebar).click()
            XCTAssertTrue(app.buttons[next.cell].waitForExistence(timeout: 10), "\(next.sidebar) did not show its gallery")
            XCTAssertFalse(page.exists)
            element(app, screen.sidebar).click()
            XCTAssertTrue(page.waitForExistence(timeout: 10), "the page of \(screen.sidebar) was lost on a visit to \(next.sidebar)")
            XCTAssertTrue(waitUntil { self.text(app.staticTexts["card-title"]) == screen.title }, text(app.staticTexts["card-title"]))
            XCTAssertFalse(cell.exists)
            if screen.sidebar == "sidebar-collection" { shot("lists-29-page-kept-after-a-switch") }
            goBack(app)
            XCTAssertTrue(cell.waitForExistence(timeout: 10), "Back did not show the gallery of \(screen.sidebar)")
            XCTAssertFalse(page.exists)
        }

        // A game switch still starts afresh: For Sale's open page is gone after Cyberpunk and back.
        let saleCell = app.buttons["for-sale-cell-721334-Normal"]
        openPage(saleCell)
        XCTAssertTrue(page.waitForExistence(timeout: 10))
        for name in ["Cyberpunk TCG", "Riftbound"] {
            element(app, "game-picker").click()
            XCTAssertTrue(app.menuItems[name].firstMatch.waitForExistence(timeout: 5))
            app.menuItems[name].firstMatch.click()
            XCTAssertTrue(waitUntil { self.element(app, "game-picker").value as? String == name },
                          "\(String(describing: element(app, "game-picker").value))")
        }
        XCTAssertTrue(saleCell.waitForExistence(timeout: 10), "For Sale did not start afresh after a game switch")
        XCTAssertFalse(page.exists)

        // Fix round 2: also the screens not on show. A Collection page open → All cards → Cyberpunk and back → the
        // Collection shows its gallery.
        element(app, "sidebar-collection").click()
        let ownedCell = app.buttons["collection-cell-721334-Normal"]
        XCTAssertTrue(ownedCell.waitForExistence(timeout: 10))
        openPage(ownedCell)
        XCTAssertTrue(page.waitForExistence(timeout: 10))
        element(app, "sidebar-all-cards").click()
        XCTAssertTrue(app.buttons["card-cell-dockside lock up"].waitForExistence(timeout: 10))
        for name in ["Cyberpunk TCG", "Riftbound"] {
            element(app, "game-picker").click()
            XCTAssertTrue(app.menuItems[name].firstMatch.waitForExistence(timeout: 5))
            app.menuItems[name].firstMatch.click()
            XCTAssertTrue(waitUntil { self.element(app, "game-picker").value as? String == name },
                          "\(String(describing: element(app, "game-picker").value))")
        }
        element(app, "sidebar-collection").click()
        XCTAssertTrue(ownedCell.waitForExistence(timeout: 10), "the Collection kept a page of the old game")
        XCTAssertFalse(page.exists)
    }

    // MARK: Switches made by code (phase 2C task 4, fix round 2)

    /// A switch made by code shows the target screen's root, not a page kept there: All cards → a card page → the sidebar
    /// to Wanted (empty) → "Search a card" shows All cards' gallery and search field. A sidebar return to Wanted and back
    /// shows All cards as it was last seen (the gallery).
    func testSearchACardShowsAllCardsAtItsRoot() throws {
        let app = launch(game: "riftbound")
        let card = element(app, "card-cell-dockside lock up")
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        openPage(card)
        let page = element(app, "card-page")
        XCTAssertTrue(page.waitForExistence(timeout: 10))
        element(app, "sidebar-wanted").click()
        let search = element(app, "wanted-search-catalog")
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.click()
        XCTAssertTrue(card.waitForExistence(timeout: 10), "All cards did not open on its gallery")
        XCTAssertFalse(page.exists, "All cards showed the page it kept")
        XCTAssertTrue(searchField(app).exists)
        assertSelectedFill(app, row: "sidebar-all-cards")
        shot("lists-35-search-a-card-shows-the-gallery")
        element(app, "sidebar-wanted").click()
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        element(app, "sidebar-all-cards").click()
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        XCTAssertFalse(page.exists)
        openPage(card)                                             // a page opened there is kept as before
        XCTAssertTrue(page.waitForExistence(timeout: 10))
        element(app, "sidebar-wanted").click()
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        element(app, "sidebar-all-cards").click()
        XCTAssertTrue(page.waitForExistence(timeout: 10), "a page opened after the switch was not kept")
    }

    /// The import's switch shows the Collection's root: a Collection page open → All cards → the import sheet
    /// (`-importCSVDelay`, as Cmd+I would open it; the system panel is not driven) → Import shows the imported list, not
    /// the old page.
    func testAnImportShowsTheCollectionAtItsRoot() throws {
        let csv = Self.fixturesDirectory.appending(path: "collection-riftbound.csv").path
        let app = try launch(game: "riftbound", extra: ["-screen", "collection", "-importCSV", csv, "-importCSVDelay", "12000"]) { root in
            try self.writeCollection([StoredRow(productID: 721334, finish: "Normal", count: 1, name: "Dockside Lock-Up")],
                                     game: "riftbound", in: root)
        }
        let cell = app.buttons["collection-cell-721334-Normal"]
        XCTAssertTrue(cell.waitForExistence(timeout: 20), "the cell is not a link")
        openPage(cell)
        let page = element(app, "card-page")
        XCTAssertTrue(page.waitForExistence(timeout: 10))
        element(app, "sidebar-all-cards").click()
        XCTAssertTrue(element(app, "card-cell-dockside lock up").waitForExistence(timeout: 10))
        XCTAssertFalse(app.sheets.firstMatch.exists, "the import sheet came before the page was left: raise -importCSVDelay")
        let apply = element(app, "import-apply")
        XCTAssertTrue(apply.waitForExistence(timeout: 25), "no import sheet")
        XCTAssertTrue(waitUntil(timeout: 15) { apply.isEnabled }, "Import stayed off")
        apply.click()
        XCTAssertTrue(app.buttons["collection-cell-721334-Foil"].waitForExistence(timeout: 10), "the Collection did not show its list")
        XCTAssertFalse(page.exists, "the Collection showed the page it kept")
        assertSelectedFill(app, row: "sidebar-collection")
        shot("lists-36-import-shows-the-collection")
    }

    /// The finish column at 900 pt with a long made-up finish ("1st Edition Holofoil", no price): its name may take two
    /// lines, the other names stay whole on one line, the window keeps its width, and every control of the row is inside
    /// the window and hittable.
    func testALongFinishNameKeepsTheRowInTheWindow() throws {
        let app = try launch(game: "yu-gi-oh") { root in try self.writePinPrices(in: root, longFinish: true) }
        let card = element(app, "card-cell-swiftwind panther warrior")
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntilSynced(app))
        openPage(card)
        let facts = app.staticTexts["card-facts-line"]
        XCTAssertTrue(facts.waitForExistence(timeout: 10))
        showPrinting(app, 719834, facts: facts, rarity: "Super Rare")
        let long = "1st Edition Holofoil"
        XCTAssertTrue(element(app, "card-finish-\(long)").waitForExistence(timeout: 5))
        assertFinishLines(app, ["1st Edition", "Unlimited"])
        let name = element(app, "card-finish-\(long)"), window = app.windows.firstMatch.frame
        // A row wider than the column does not stay inside it: SwiftUI widens the window to the content (seen: 937 pt).
        XCTAssertEqual(window.width, 900, accuracy: 1, "the row widened the window")
        XCTAssertLessThan(name.frame.height, 40, "more than two lines: \(name.frame)")
        XCTAssertLessThanOrEqual(name.frame.maxX, element(app, "count-minus-\(long)").frame.minX)
        for control in ["count-minus-", "count-plus-", "sale-minus-", "sale-plus-"].map({ $0 + long }) {
            let element = element(app, control)
            XCTAssertTrue(element.isHittable, "\(control) is not hittable")
            XCTAssertLessThanOrEqual(element.frame.maxX, window.maxX, "\(control) leaves the window: \(element.frame)")
        }
        shot("lists-34-card-page-long-finish")
    }

    // MARK: Helpers

    /// Shows the printing `productID` on the open card page through "Other printings" (the rows are below the test
    /// window's edge: scroll down, click on the row's text), waits until the facts line has `rarity`, and scrolls back up
    /// to the Wanted line.
    private func showPrinting(_ app: XCUIApplication, _ productID: Int, facts: XCUIElement, rarity: String,
                              file: StaticString = #filePath, line: UInt = #line) {
        let page = element(app, "card-page"), row = element(app, "printing-row-\(productID)")
        page.scroll(byDeltaX: 0, deltaY: -2000)
        XCTAssertTrue(waitUntil { row.isHittable }, "the printing row is not on screen", file: file, line: line)
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.5)).click()
        XCTAssertTrue(waitUntil { self.text(facts).contains(rarity) }, text(facts), file: file, line: line)
        page.scroll(byDeltaX: 0, deltaY: 2000)
        XCTAssertTrue(waitUntil { self.element(app, "wanted-plus").isHittable }, "the Wanted line is not on screen",
                      file: file, line: line)
    }

    /// Each finish name of the card page (`card-finish-<finish>`) is on one line and as wide as its whole text at 13 pt
    /// (not cut to "Unlimit…"), its price is right of it, and its "For sale" control ends inside the window.
    private func assertFinishLines(_ app: XCUIApplication, _ finishes: [String], file: StaticString = #filePath,
                                   line: UInt = #line) {
        let window = app.windows.firstMatch.frame
        for finish in finishes {
            let name = element(app, "card-finish-\(finish)")
            XCTAssertTrue(name.waitForExistence(timeout: 5), "no finish line \(finish)", file: file, line: line)
            let whole = (finish as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 13)]).width
            XCTAssertLessThan(name.frame.height, 22, "\(finish) is on more than one line: \(name.frame)", file: file, line: line)
            XCTAssertGreaterThanOrEqual(name.frame.width + 1, whole, "\(finish) is cut: \(name.frame)", file: file, line: line)
            XCTAssertLessThanOrEqual(name.frame.maxX, element(app, "count-minus-\(finish)").frame.minX, file: file, line: line)
            XCTAssertLessThanOrEqual(element(app, "sale-plus-\(finish)").frame.maxX, window.maxX, "\(finish): the controls leave the window",
                                     file: file, line: line)
        }
    }

    /// One entry of a stored `wanted` list.
    struct StoredWanted: Equatable {
        var cardKey: String
        var name: String
        var count: Int
        var pinProductID: Int?
        var pinFinish: String?
    }

    /// The `wanted` list of the stored file; [] with no file or no list.
    private func storedWanted(game: String) throws -> [StoredWanted] {
        let list = try storedUserFile(game: game)?["wanted"] as? [[String: Any]] ?? []
        return try list.map { entry in
            StoredWanted(cardKey: try XCTUnwrap(entry["cardKey"] as? String), name: entry["name"] as? String ?? "",
                         count: try XCTUnwrap(entry["count"] as? Int), pinProductID: entry["pinProductID"] as? Int,
                         pinFinish: entry["pinFinish"] as? String)
        }
    }

    /// One entry of a stored `forSale` list.
    struct StoredSale: Equatable {
        var productID: Int
        var finish: String
        var count: Int
        var name: String
    }

    /// One stored `sold` record.
    struct StoredSold: Equatable {
        var productID: Int
        var finish: String
        var count: Int
        var name: String
        var day: String
        var price: Double?
        var priceIsLow: Bool
    }

    /// A Riftbound game file: Dockside Lock-Up Normal, `owned` copies and `forSale` of them for sale; with `calmRune`, also
    /// one Calm Rune (R02a).
    private static func saleFile(owned: Int, forSale: Int, calmRune: Bool = false, version: Int = 1) -> String {
        let calm = calmRune ? #", {"productID": 722282, "finish": "Normal", "count": 1, "condition": "", "name": "Calm Rune (R02a)"}"# : ""
        return """
        {"version": \(version),
         "collection": [{"productID": 721334, "finish": "Normal", "count": \(owned), "condition": "", "name": "Dockside Lock-Up"}\(calm)],
         "forSale": [{"productID": 721334, "finish": "Normal", "count": \(forSale), "name": "Dockside Lock-Up"}]}
        """
    }

    /// The `forSale` list of the stored file; [] with no file or no list.
    private func storedForSale(game: String) throws -> [StoredSale] {
        let list = try storedUserFile(game: game)?["forSale"] as? [[String: Any]] ?? []
        return try list.map { entry in
            StoredSale(productID: try XCTUnwrap(entry["productID"] as? Int), finish: try XCTUnwrap(entry["finish"] as? String),
                       count: try XCTUnwrap(entry["count"] as? Int), name: entry["name"] as? String ?? "")
        }
    }

    /// The `sold` records of the stored file; [] with no file or no log.
    private func storedSold(game: String) throws -> [StoredSold] {
        let list = try storedUserFile(game: game)?["sold"] as? [[String: Any]] ?? []
        return try list.map { record in
            StoredSold(productID: try XCTUnwrap(record["productID"] as? Int), finish: try XCTUnwrap(record["finish"] as? String),
                       count: try XCTUnwrap(record["count"] as? Int), name: record["name"] as? String ?? "",
                       day: try XCTUnwrap(record["day"] as? String), price: record["price"] as? Double,
                       priceIsLow: try XCTUnwrap(record["priceIsLow"] as? Bool))
        }
    }

    /// Keeps a PDF the app made in the result bundle (`<name>.pdf`), and a picture of its first page (`<name>-pdf-page-1`).
    private func keep(_ data: Data, name: String, page: PDFPage) {
        let file = XCTAttachment(data: data, uniformTypeIdentifier: "com.adobe.pdf")
        file.name = "\(name).pdf"
        file.lifetime = .keepAlways
        add(file)
        let picture = XCTAttachment(image: page.thumbnail(of: NSSize(width: 1190, height: 1684), for: .mediaBox))
        picture.name = "\(name)-pdf-page-1"
        picture.lifetime = .keepAlways
        add(picture)
    }

    /// Fails unless the first cell of page 1 shows a picture: its middle is a colour (the fixture picture is a flat
    /// #525B7A), not a grey such as the missing-picture block #E6E6E6. The first cell's picture is 36–157.75 × 82–252 pt
    /// from the page's top left (`ListPDF.pictureRect(slot: 0, firstPage: true)`). The page is drawn on white in sRGB at
    /// 2 pixels per point.
    private func assertPictureInFirstCell(of data: Data, file: StaticString = #filePath, line: UInt = #line) throws {
        let provider = try XCTUnwrap(CGDataProvider(data: data as CFData))
        let page = try XCTUnwrap(CGPDFDocument(provider)?.page(at: 1))
        let box = page.getBoxRect(.mediaBox)
        let width = Int(box.width * 2), height = Int(box.height * 2)
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: 2, y: 2)
        context.drawPDFPage(page)
        let bytes = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        let offset = Int(167 * 2) * width * 4 + Int(97 * 2) * 4                 // the middle of the first cell's picture
        let (r, g, b) = (Int(bytes[offset]), Int(bytes[offset + 1]), Int(bytes[offset + 2]))
        XCTAssertFalse(r == 0xE6 && g == 0xE6 && b == 0xE6, "the first cell is the missing-picture block", file: file, line: line)
        XCTAssertGreaterThan(max(r, g, b) - min(r, g, b), 20, "the first cell shows no picture: (\(r), \(g), \(b))",
                             file: file, line: line)
    }

    /// A static text that shows `text` (macOS keeps it in `value` or `label`).
    private static func showing(_ text: String) -> NSPredicate {
        NSPredicate(format: "label == %@ OR value == %@", text, text)
    }

    /// The back button of a page pushed on a list screen.
    private func goBack(_ app: XCUIApplication) {
        let back = app.toolbars.buttons["Back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5), "no Back button: \(app.toolbars.firstMatch.debugDescription)")
        back.click()
    }
}

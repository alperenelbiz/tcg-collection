import XCTest

/// Phase 6A task 3: the list tabs on the iPhone (A50, A51): Collection and For Sale behind one switch, Sold as an action
/// sheet, each list's facts and tools, its "…" menu, the PDF through the system's share sheet. The fixture prices give Dockside Lock-Up
/// (721334) Normal $5.12; Calm Rune (R02a) (722282) has none.
final class ListsPhoneTests: PhoneUITestCase {
    /// Two printings owned (Dockside Lock-Up ×2, Calm Rune ×1), one copy of Dockside Lock-Up for sale.
    private static let saleFile = """
        {"version": 1,
         "collection": [{"productID": 721334, "finish": "Normal", "count": 2, "condition": "", "name": "Dockside Lock-Up"},
                        {"productID": 722282, "finish": "Normal", "count": 1, "condition": "", "name": "Calm Rune (R02a)"}],
         "forSale": [{"productID": 721334, "finish": "Normal", "count": 1, "name": "Dockside Lock-Up"}]}
        """

    /// Two cards wanted: Dockside Lock-Up (priced) and Calm Rune (no price): by name Calm Rune is first.
    private static let wantedFile = """
        {"version": 1, "collection": [],
         "wanted": [{"cardKey": "dockside lock up", "name": "Dockside Lock-Up", "count": 3},
                    {"cardKey": "calm rune", "name": "Calm Rune", "count": 2}]}
        """

    /// Two active decks want the one owned copy: a card that waits for an answer.
    private static let waitingFile = """
        {"version": 1,
         "collection": [{"productID": 721334, "finish": "Normal", "count": 1, "condition": "", "name": "Dockside Lock-Up"}],
         "decks": [{"id": "rb1", "name": "Wind", "format": "standard", "active": true,
                    "cards": [{"cardKey": "dockside lock up", "name": "Dockside Lock-Up", "section": "main", "count": 1}]},
                   {"id": "rb2", "name": "Cheap", "format": "standard", "active": true,
                    "cards": [{"cardKey": "dockside lock up", "name": "Dockside Lock-Up", "section": "main", "count": 1}]}]}
        """

    private func writeUserFile(_ json: String, game: String, root: URL) throws {
        let folder = root.appending(path: "user", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(json.utf8).write(to: folder.appending(path: "\(game).json"))
    }

    /// The JSON object of `<root>/user/<game>.json` as the app last wrote it; nil with no file.
    private func storedUserFile(game: String) throws -> [String: Any]? {
        let file = try XCTUnwrap(root).appending(path: "user").appending(path: "\(game).json")
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        return try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
    }

    /// The cells whose identifier starts with `prefix`, in reading order: top to bottom, then left to right, from one snapshot.
    private func cells(_ app: XCUIApplication, _ prefix: String) -> [String] {
        guard let snapshot = try? app.snapshot() else { return [] }
        var found: [(String, CGRect)] = []
        func walk(_ element: any XCUIElementSnapshot) {
            let id = element.identifier
            if id.hasPrefix(prefix), element.elementType == .button {
                found.append((id, element.frame))
            }
            element.children.forEach(walk)
        }
        walk(snapshot)
        var seen = Set<String>()
        return found
            .sorted { abs($0.1.minY - $1.1.minY) > 8 ? $0.1.minY < $1.1.minY : $0.1.minX < $1.1.minX }
            .map(\.0)
            .filter { seen.insert($0).inserted }
    }

    private func collectionCells(_ app: XCUIApplication) -> [String] { cells(app, "collection-cell-") }

    private func forSaleCells(_ app: XCUIApplication) -> [String] {
        cells(app, "for-sale-cell-")
    }

    private func wantedCells(_ app: XCUIApplication) -> [String] {
        cells(app, "wanted-cell-")
    }

    /// The facts line `<screen>-totals` is hittable, wholly inside the screen, and says `expected`.
    private func assertTotals(_ app: XCUIApplication, _ identifier: String, _ expected: String,
                              file: StaticString = #filePath, line: UInt = #line) {
        let totals = app.staticTexts[identifier].firstMatch
        XCTAssertTrue(totals.waitForExistence(timeout: 20), "no \(identifier)", file: file, line: line)
        XCTAssertTrue(waitUntil(timeout: 20) { self.text(totals) == expected }, "\(identifier): \(text(totals))",
                      file: file, line: line)
        XCTAssertTrue(totals.isHittable, "\(identifier) is not hittable", file: file, line: line)
        let screen = app.windows.firstMatch.frame
        XCTAssertTrue(screen.contains(totals.frame), "\(identifier) \(totals.frame) is not inside \(screen)",
                      file: file, line: line)
    }

    /// Opens a list screen's "…" menu.
    private func openMore(_ app: XCUIApplication, _ screen: String) {
        let more = element(app, "\(screen)-more")
        XCTAssertTrue(more.waitForExistence(timeout: 20), "no \(screen)-more")
        XCTAssertTrue(waitUntil(timeout: 10) { more.isHittable }, "\(screen)-more is not hittable")
        more.tap()
    }

    /// A50: the Collection tab's switch shows For Sale with its one cell and the Collection with two. Each root has
    /// the game menu, the "…" menu and the profile's picture.
    func testCollectionAndForSaleShareOneTab() throws {
        let app = launch(prepare: { root in try self.writeUserFile(Self.saleFile, game: "riftbound", root: root) })
        let switcher = element(app, "collection-switch")
        XCTAssertTrue(switcher.waitForExistence(timeout: 20), "no Collection / For Sale switch")
        XCTAssertTrue(waitUntil(timeout: 30) { self.collectionCells(app).count == 2 }, "\(collectionCells(app))")
        XCTAssertEqual(Set(collectionCells(app)), ["collection-cell-721334-Normal", "collection-cell-722282-Normal"])
        for word in ["Collection", "For sale"] {
            XCTAssertGreaterThanOrEqual(switcher.buttons[word].frame.height, 43.5, "\(word) is no touch target")
        }
        // The switch says the screen; a title beside the bar's buttons was cut.
        XCTAssertTrue(switcher.buttons["Collection"].isSelected, "the switch does not say Collection")
        XCTAssertFalse(app.navigationBars.staticTexts["Collection"].firstMatch.exists, "a title that would be cut")
        XCTAssertTrue(element(app, "game-menu").exists, "no game menu")
        XCTAssertTrue(element(app, "collection-more").exists, "no … menu")
        XCTAssertTrue(element(app, "profile-button").exists, "no profile")
        assertTotals(app, "collection-totals", "3 cards · 2 printings")
        shot("lists-01-collection")

        switcher.buttons["For sale"].tap()
        XCTAssertTrue(waitUntil(timeout: 20) { self.forSaleCells(app) == ["for-sale-cell-721334-Normal"] }, "\(forSaleCells(app))")
        let soldButton = element(app, "for-sale-sold-721334-Normal")
        XCTAssertTrue(soldButton.exists, "no Sold")
        // "Sold" is one line, a touch target, and inside its cell.
        XCTAssertGreaterThanOrEqual(soldButton.frame.height, 43.5, "Sold is no touch target: \(soldButton.frame)")
        XCTAssertGreaterThanOrEqual(soldButton.frame.width, 50, "Sold is squeezed: \(soldButton.frame)")
        let saleCell = element(app, "for-sale-cell-721334-Normal").frame
        XCTAssertLessThanOrEqual(soldButton.frame.maxX, saleCell.maxX + 1, "Sold \(soldButton.frame) leaves its cell \(saleCell)")
        XCTAssertTrue(element(app, "collection-switch").buttons["For sale"].isSelected, "the switch does not say For Sale")
        XCTAssertTrue(element(app, "for-sale-more").exists, "no … menu")
        XCTAssertFalse(app.buttons["for-sale-plus-721334-Normal"].exists, "a stepper under the picture")
        assertTotals(app, "for-sale-totals", "1 card · $5.12")
        XCTAssertTrue(app.tabBars.buttons["Collection"].firstMatch.isSelected, "For Sale is not in the Collection tab")
        shot("lists-02-for-sale")

        element(app, "collection-switch").buttons["Collection"].tap()
        XCTAssertTrue(waitUntil(timeout: 10) { self.collectionCells(app).count == 2 }, "\(collectionCells(app))")
    }

    /// C7 on the iPhone: For Sale → "Sold" → the action sheet's "Sold 1": the file has one sold record.
    func testSoldOnTheIPhone() throws {
        let app = launch(extra: ["-screen", "for-sale"],
                         prepare: { root in try self.writeUserFile(Self.saleFile, game: "riftbound", root: root) })
        let sold = element(app, "for-sale-sold-721334-Normal")
        XCTAssertTrue(sold.waitForExistence(timeout: 30), "no Sold")
        XCTAssertTrue(waitUntil(timeout: 20) { sold.isHittable }, "Sold is not hittable")
        sold.tap()
        let one = app.buttons["Sold 1"].firstMatch
        XCTAssertTrue(one.waitForExistence(timeout: 10), "no Sold 1")
        shot("lists-05-sold-dialog")
        one.tap()
        XCTAssertTrue(waitUntil(timeout: 20) {
            ((try? self.storedUserFile(game: "riftbound"))?["sold"] as? [[String: Any]])?.count == 1
        }, "\(String(describing: try? storedUserFile(game: "riftbound")))")
        let record = try XCTUnwrap((try storedUserFile(game: "riftbound"))?["sold"] as? [[String: Any]]).first
        XCTAssertEqual(record?["productID"] as? Int, 721334)
        XCTAssertEqual(record?["count"] as? Int, 1)
        XCTAssertTrue(waitUntil(timeout: 10) { self.forSaleCells(app).isEmpty }, "\(forSaleCells(app))")
    }

    /// Wanted's Sort → "Price high to low" puts the priced card first (by name it is second). A long press changes a count.
    func testWantedAndItsMenu() throws {
        let app = launch(extra: ["-screen", "wanted"],
                         prepare: { root in try self.writeUserFile(Self.wantedFile, game: "riftbound", root: root) })
        let dockside = app.buttons["wanted-cell-dockside lock up"].firstMatch
        XCTAssertTrue(dockside.waitForExistence(timeout: 30), "no Wanted cell")
        XCTAssertTrue(waitUntil(timeout: 30) { dockside.label.contains("$5.12") }, dockside.label)
        XCTAssertEqual(wantedCells(app), ["wanted-cell-calm rune", "wanted-cell-dockside lock up"])
        XCTAssertTrue(app.navigationBars.staticTexts["Wanted"].firstMatch.waitForExistence(timeout: 10), "no title Wanted")
        assertTotals(app, "wanted-totals", "5 cards · $15.36")
        let sort = app.buttons["wanted-sort"].firstMatch
        XCTAssertTrue(sort.waitForExistence(timeout: 5), "no Sort in the page")
        XCTAssertGreaterThanOrEqual(sort.frame.height, 43.5)
        sort.tap()
        let high = app.buttons["Price high to low"].firstMatch
        XCTAssertTrue(high.waitForExistence(timeout: 5), "no Price high to low")
        high.tap()
        XCTAssertTrue(waitUntil(timeout: 10) {
            self.wantedCells(app) == ["wanted-cell-dockside lock up", "wanted-cell-calm rune"]
        }, "\(wantedCells(app))")
        XCTAssertEqual(sort.value as? String, "Highest price")
        shot("lists-03-wanted")

        XCTAssertFalse(app.buttons["wanted-cell-plus-dockside lock up"].exists, "a stepper under the picture")
        dockside.press(forDuration: 1.2)
        let more = app.buttons["Want One More"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5), "a long press has no Want One More")
        shot("lists-06-long-press")
        more.tap()
        assertTotals(app, "wanted-totals", "6 cards · $20.48")
        XCTAssertTrue(waitUntil(timeout: 10) {
            ((try? self.storedUserFile(game: "riftbound"))?["wanted"] as? [[String: Any]])?
                .contains { $0["cardKey"] as? String == "dockside lock up" && $0["count"] as? Int == 4 } == true
        })
    }

    /// A waiting card's two answers stay under its own picture, each a touch target, and an answer takes them away.
    func testAWaitingCardsAnswersFitItsCell() throws {
        let app = launch(extra: ["-screen", "wanted"],
                         prepare: { root in try self.writeUserFile(Self.waitingFile, game: "riftbound", root: root) })
        let key = "dockside lock up"
        let share = app.buttons["wanted-share-\(key)"].firstMatch, buy = app.buttons["wanted-buy-\(key)"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 30) && buy.exists, "no answers")
        let cell = app.buttons["wanted-cell-\(key)"].firstMatch.frame
        for frame in [share.frame, buy.frame] {
            XCTAssertGreaterThanOrEqual(frame.height, 43.5)
            XCTAssertTrue(frame.minX >= cell.minX - 1 && frame.maxX <= cell.maxX + 1, "\(frame) leaves its cell \(cell)")
        }
        XCTAssertFalse(share.frame.intersects(buy.frame))
        shot("lists-10-waiting")
        buy.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !share.exists && !buy.exists }, "the answers stay")
        XCTAssertEqual(((try storedUserFile(game: "riftbound"))?["sharing"] as? [[String: Any]])?.first?["shared"] as? Bool, false)
    }

    /// While the catalog downloads a card has no sheet yet: the long press is the way to its count. No product is in for the
    /// first minute.
    func testAPendingWantedCardChangesItsCount() throws {
        try pendingCount("wanted-cell-dockside lock up", screen: "wanted", file: Self.wantedFile, item: "Want One More",
                         list: "wanted", becomes: 4)
    }

    func testAPendingCardForSaleChangesItsCount() throws {
        try pendingCount("for-sale-cell-721334-Normal", screen: "for-sale", file: Self.saleFile, item: "Mark One More for Sale",
                         list: "forSale", becomes: 2)
    }

    private func pendingCount(_ identifier: String, screen: String, file: String, item: String, list: String, becomes count: Int) throws {
        let app = launch(extra: ["-screen", screen, "-fixtureDelay", "60000"],
                         prepare: { root in try self.writeUserFile(file, game: "riftbound", root: root) })
        let cell = element(app, identifier).firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 30), "no \(identifier)")
        XCTAssertFalse(app.buttons[identifier].exists, "the cell is not pending")
        cell.press(forDuration: 1.2)
        let more = app.buttons[item].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5), "a long press has no \(item)")
        more.tap()
        XCTAssertTrue(waitUntil(timeout: 10) {
            ((try? self.storedUserFile(game: "riftbound"))?[list] as? [[String: Any]])?.contains { $0["count"] as? Int == count } == true
        }, "\(String(describing: try? storedUserFile(game: "riftbound")))")
    }

    /// 375 pt wide, with a filter on and the longest Sort: every tool is whole, inside the screen, and none lies on another.
    func testTheToolsOnANarrowIPhone() throws {
        let app = launch(extra: ["-phoneWidth", "375"], prepare: { root in try self.writeUserFile(Self.saleFile, game: "riftbound", root: root) })
        XCTAssertTrue(waitUntil(timeout: 30) { self.collectionCells(app).count == 2 }, "\(collectionCells(app))")
        for path in [["collection-filter", "Price", "$5.00 or more"], ["collection-sort", "Price high to low"]] {
            for step in path {
                let button = app.buttons[step].firstMatch
                XCTAssertTrue(button.waitForExistence(timeout: 5), "no \(step)")
                button.tap()
            }
        }
        XCTAssertTrue(waitUntil(timeout: 10) { app.buttons["collection-sort"].firstMatch.value as? String == "Highest price" })
        let frames = ["collection-filter", "collection-clear-filters", "collection-view", "collection-sort"].map { app.buttons[$0].firstMatch.frame }
        let left = (app.windows.firstMatch.frame.width - 375) / 2
        for (index, frame) in frames.enumerated() {
            XCTAssertTrue(frame.minX >= left + 15.5 && frame.maxX <= left + 375 - 15.5, "\(frames)")
            XCTAssertTrue(frames.dropFirst(index + 1).allSatisfy { !$0.intersects(frame) }, "\(frames)")
        }
        shot("lists-11-tools-375")
    }

    /// Filter and Sort stand in the page. While the card sheet or the keyboard is up only the facts stay.
    func testTheCollectionsTools() throws {
        let app = launch(prepare: { root in try self.writeUserFile(Self.saleFile, game: "riftbound", root: root) })
        XCTAssertTrue(waitUntil(timeout: 30) { self.collectionCells(app).count == 2 }, "\(collectionCells(app))")
        let filter = app.buttons["collection-filter"].firstMatch, sort = app.buttons["collection-sort"].firstMatch
        let words = element(app, "collection-switch"), totals = app.staticTexts["collection-totals"].firstMatch
        let clear = app.buttons["collection-clear-filters"].firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 5) && sort.exists, "no Filter or Sort in the page")
        XCTAssertEqual(filter.value as? String, "None")
        XCTAssertEqual(sort.value as? String, "Name")
        XCTAssertFalse(clear.exists, "Clear without a filter")
        XCTAssertLessThanOrEqual(sort.frame.maxY - words.frame.minY, 116.5, "the header is too tall")

        filter.tap()
        let price = app.buttons["Price"].firstMatch
        XCTAssertTrue(price.waitForExistence(timeout: 5), "no Price in Filter")
        price.tap()
        let from5 = app.buttons["$5.00 or more"].firstMatch
        XCTAssertTrue(from5.waitForExistence(timeout: 5), "no $5.00 or more")
        from5.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { self.collectionCells(app) == ["collection-cell-721334-Normal"] }, "\(collectionCells(app))")
        assertTotals(app, "collection-totals", "2 cards · 1 printing · found")
        XCTAssertEqual(filter.value as? String, "1")
        XCTAssertGreaterThanOrEqual(clear.frame.height, 43.5)
        shot("lists-07-filter")
        clear.tap()
        assertTotals(app, "collection-totals", "3 cards · 2 printings")
        XCTAssertFalse(clear.exists, "Clear stays")

        app.buttons["collection-cell-721334-Normal"].firstMatch.tap()
        XCTAssertTrue(app.buttons["card-panel-close"].firstMatch.waitForExistence(timeout: 10), "no card sheet")
        XCTAssertTrue(waitUntil(timeout: 5) { !filter.exists && !words.exists }, "the tools stay beside the card sheet")
        XCTAssertTrue(totals.exists, "no facts beside the card sheet")
        shot("lists-08-sheet")
        app.buttons["card-panel-close"].firstMatch.tap()
        XCTAssertTrue(filter.waitForExistence(timeout: 5) && words.exists, "the tools did not come back")
        // The list stays where the sheet had it, and there the bar's field is put away.
        element(app, "collection-screen").swipeDown()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no search field")
        field.tap()
        XCTAssertTrue(waitUntil(timeout: 5) { !filter.exists }, "the tools stay over the keyboard")
        field.typeText("dock")
        assertTotals(app, "collection-totals", "2 cards · 1 printing · found")
        shot("lists-09-keyboard")
    }

    /// "Export Image…": the cards are picked, "Export Image…" shows the picture, Share… opens the share sheet; Done ends it.
    func testExportPickedCardsAsAnImage() throws {
        let app = launch(extra: ["-screen", "wanted"],
                         prepare: { root in try self.writeUserFile(Self.wantedFile, game: "riftbound", root: root) })
        let cell = app.buttons["wanted-cell-dockside lock up"].firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 30), "no Wanted cell")
        XCTAssertTrue(waitUntil(timeout: 30) { cell.label.contains("$5.12") }, cell.label)
        openMore(app, "wanted")
        let image = app.buttons["wanted-image"].firstMatch
        XCTAssertTrue(image.waitForExistence(timeout: 5), "no Export Image… in the menu")
        shot("export-01-menu")
        image.tap()
        let pick = app.buttons["wanted-pick-dockside lock up"].firstMatch, export = app.buttons["image-pick-export"].firstMatch
        XCTAssertTrue(pick.waitForExistence(timeout: 5), "nothing to pick")
        XCTAssertFalse(export.isEnabled, "an image of no card")
        XCTAssertFalse(app.tabBars.firstMatch.exists, "the tabs stay")
        XCTAssertFalse(app.buttons["profile-button"].exists, "the profile stays")
        pick.tap()
        XCTAssertTrue(waitUntil(timeout: 5) { export.isEnabled })
        assertTotals(app, "wanted-totals", "1 selected")
        shot("export-02-picked")
        export.tap()
        let share = app.buttons["image-export-share"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 5), "no sheet with the image")
        XCTAssertTrue(waitUntil(timeout: 30) { share.isEnabled }, "the image is not made")
        shot("export-03-sheet")
        share.tap()
        let sheet = app.otherElements["ActivityListView"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 30), "no share sheet")
        let close = app.buttons["Close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 10), "no Close on the share sheet")
        // The system's sheet, in a process of its own: a tap on its X soon after it came once did nothing (2026-12-28).
        for _ in 0..<3 where sheet.exists {
            if close.exists { close.tap() }
            _ = waitUntil(timeout: 4) { !sheet.exists }
        }
        XCTAssertFalse(sheet.exists, "the share sheet did not close")
        app.buttons["image-export-close"].firstMatch.tap()
        XCTAssertTrue(pick.waitForExistence(timeout: 5), "a cancelled share ended the picking")
        app.buttons["image-pick-cancel"].firstMatch.tap()
        XCTAssertTrue(cell.waitForExistence(timeout: 5), "Cancel did not end the picking")
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 5), "the tabs did not come back")
    }

    /// C10 on the iPhone: "Export PDF…" in Wanted's "…" menu makes the PDF, then the system's share sheet opens with it.
    func testMakeAPDFOpensTheShareSheet() throws {
        let app = launch(extra: ["-screen", "wanted"],
                         prepare: { root in try self.writeUserFile(Self.wantedFile, game: "riftbound", root: root) })
        let dockside = app.buttons["wanted-cell-dockside lock up"].firstMatch
        XCTAssertTrue(dockside.waitForExistence(timeout: 30), "no Wanted cell")
        XCTAssertTrue(waitUntil(timeout: 30) { dockside.label.contains("$5.12") }, dockside.label)
        openMore(app, "wanted")
        let pdf = app.buttons["wanted-pdf"].firstMatch
        XCTAssertTrue(pdf.waitForExistence(timeout: 5), "no Export PDF… in the menu")
        XCTAssertTrue(waitUntil(timeout: 10) { pdf.isEnabled }, "Export PDF… is off")
        pdf.tap()
        // The system's share sheet on iOS 27: UIActivityViewController's view, `ActivityListView`.
        let share = app.otherElements["ActivityListView"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 30), "no share sheet: \(app.debugDescription)")
        shot("lists-04-share")
        // The sheet's own close button (an "×", label "Close").
        let close = app.buttons["Close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 10), "no Close on the share sheet")
        close.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !share.exists }, "the share sheet did not close")
        XCTAssertTrue(element(app, "wanted-more").waitForExistence(timeout: 5))
    }
}

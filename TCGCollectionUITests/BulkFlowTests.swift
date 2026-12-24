import XCTest

/// Efficiency step 4 on the Mac: several selected cards, the bulk actions, and the Collection's table.
final class BulkFlowTests: UITestCase {
    private static let foil = "721334-Foil", normal = "721334-Normal", kaisa = "721337-Normal", rune = "722282-Normal"
    private static let deck = #"{"id": "wind", "name": "Wind", "format": "standard", "active": false, "cards": []}"#

    /// By name: Calm Rune ×3, Dockside Lock-Up Foil ×1 (for sale) and Normal ×2, Kai'Sa ×1.
    private func launchCollection(inspector: String = "YES") throws -> XCUIApplication {
        let app = try launch(game: "riftbound", extra: ["-screen", "collection", "-inspector", inspector]) { _ in
            try self.writeUserFile(game: "riftbound", json: """
            {"version": 1, "collection": [
              {"productID": 722282, "finish": "Normal", "count": 3, "condition": "", "name": "Calm Rune (R02a)"},
              {"productID": 721334, "finish": "Foil", "count": 1, "condition": "", "name": "Dockside Lock-Up"},
              {"productID": 721334, "finish": "Normal", "count": 2, "condition": "", "name": "Dockside Lock-Up"},
              {"productID": 721337, "finish": "Normal", "count": 1, "condition": "", "name": "Kai'Sa, Rebel"}],
             "forSale": [{"productID": 721334, "finish": "Foil", "count": 1, "name": "Dockside Lock-Up"}],
             "decks": [\(Self.deck)]}
            """)
        }
        XCTAssertTrue(cell(app, Self.foil).waitForExistence(timeout: 30))
        XCTAssertTrue(waitUntilSynced(app))
        return app
    }

    private func cell(_ app: XCUIApplication, _ key: String) -> XCUIElement { app.buttons["collection-cell-\(key)"] }
    private func row(_ app: XCUIApplication, _ key: String) -> XCUIElement { element(app, "collection-row-\(key)") }

    private func click(_ element: XCUIElement, holding keys: XCUIElement.KeyModifierFlags) {
        // A lazy grid drops and makes its lower cells again for a moment after a click.
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        XCUIElement.perform(withKeyModifiers: keys) { element.click() }
    }

    private func waitForCount(_ app: XCUIApplication, _ expected: String, file: StaticString = #filePath, line: UInt = #line) {
        let title = element(app, "several-count")
        XCTAssertTrue(waitUntil { title.exists && self.text(title) == expected },
                      "\(title.exists ? text(title) : "no panel"), not \(expected)", file: file, line: line)
    }

    private func waitForRows(_ expected: [String: Int], file: StaticString = #filePath, line: UInt = #line) {
        func stored() -> [String: Int] {
            let rows = (try? storedCollection(game: "riftbound")) ?? []
            return Dictionary(rows.map { ("\($0.productID)-\($0.finish)", $0.count) }, uniquingKeysWith: +)
        }
        XCTAssertTrue(waitUntil { stored() == expected }, "\(stored())", file: file, line: line)
    }

    private func reveal(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        let target = element(app, identifier), window = app.windows.firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 5), "no \(identifier)")
        _ = waitUntil(timeout: 10) {
            if target.frame.maxY <= window.frame.maxY - 4 { return true }
            self.element(app, "several-panel").scroll(byDeltaX: 0, deltaY: -60)
            return false
        }
        return target
    }

    private func showTable(_ app: XCUIApplication) {
        app.radioButtons["collection-view-table"].click()
        XCTAssertTrue(row(app, Self.foil).waitForExistence(timeout: 5), "no table")
    }

    func testCmdAndShiftClicksAndTheBulkActions() throws {
        let app = try launchCollection()
        cell(app, Self.rune).click()
        click(cell(app, Self.foil), holding: .command)
        waitForCount(app, "2 cards")
        XCTAssertTrue(cell(app, Self.rune).isSelected && cell(app, Self.foil).isSelected)
        shot("bulk-01-two-selected")
        reveal(app, "several-plus").click()
        waitForRows([Self.rune: 4, Self.foil: 2, Self.normal: 2, Self.kaisa: 1])
        XCTAssertTrue(waitUntil { self.text(self.element(app, "change-message")).contains("Added one each of 2 cards") })
        // The panel's click left the keys where they were: Cmd-Z is the app's.
        app.typeKey("z", modifierFlags: .command)
        waitForRows([Self.rune: 3, Self.foil: 1, Self.normal: 2, Self.kaisa: 1])

        cell(app, Self.rune).click()
        XCTAssertTrue(element(app, "card-panel").waitForExistence(timeout: 5), "a click did not select one card")
        click(cell(app, Self.normal), holding: .shift)
        waitForCount(app, "3 cards")
        reveal(app, "several-sale").click()
        XCTAssertTrue(waitUntil { self.text(self.element(app, "change-message")).contains("Marked 2 of 3 cards for sale") })
        reveal(app, "several-deck").click()
        let wind = app.menuItems["Wind"].firstMatch
        XCTAssertTrue(wind.waitForExistence(timeout: 5))
        wind.click()
        XCTAssertTrue(waitUntil { self.text(self.element(app, "change-message")).contains("Added 3 cards to Wind") })
        reveal(app, "several-remove").click()
        waitForRows([Self.kaisa: 1])
        XCTAssertTrue(waitUntil { self.text(self.element(app, "change-message")).contains("Removed 3 cards") })
        shot("bulk-02-removed")
        app.menuBars.menuBarItems["Edit"].click()
        let undo = app.menuItems["Undo Remove 3 Cards"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        undo.click()
        waitForRows([Self.rune: 3, Self.foil: 1, Self.normal: 2, Self.kaisa: 1])
    }

    /// A card that a filter hides is not acted on, and the panel counts what is acted on.
    func testAHiddenCardIsLeftAlone() throws {
        let app = try launchCollection()
        cell(app, Self.rune).click()
        click(cell(app, Self.kaisa), holding: .shift)
        waitForCount(app, "4 cards")
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.click()
        search.typeText("dockside")
        waitForCount(app, "2 cards")
        reveal(app, "several-remove").click()
        waitForRows([Self.rune: 3, Self.kaisa: 1])
    }

    func testTheContextMenuAndTheMenuBar() throws {
        let app = try launchCollection(inspector: "NO")
        cell(app, Self.kaisa).rightClick()
        let one = app.menuItems["Add One Copy"].firstMatch
        XCTAssertTrue(one.waitForExistence(timeout: 5))
        one.click()
        waitForRows([Self.rune: 3, Self.foil: 1, Self.normal: 2, Self.kaisa: 2])

        cell(app, Self.rune).click()
        click(cell(app, Self.normal), holding: .command)
        cell(app, Self.normal).rightClick()
        let each = app.menuItems["Remove One of Each"].firstMatch
        XCTAssertTrue(each.waitForExistence(timeout: 5), "not for all selected cards")
        each.click()
        waitForRows([Self.rune: 2, Self.foil: 1, Self.normal: 1, Self.kaisa: 2])

        app.menuBars.menuBarItems["Cards"].click()
        let menu = app.menuBars.menuItems["Add One of Each"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        XCTAssertTrue(menu.isEnabled)
        shot("bulk-03-menu")
        menu.click()
        waitForRows([Self.rune: 3, Self.foil: 1, Self.normal: 2, Self.kaisa: 2])
    }

    func testTheTable() throws {
        let app = try launchCollection()
        showTable(app)
        XCTAssertEqual(app.windows.firstMatch.frame.size, CGSize(width: 900, height: 450), "the table made the window grow")
        XCTAssertFalse(element(app, "collection-sort").exists, "the headings sort")
        for item in ["collection-view-gallery", "collection-import", "collection-filter", "inspector-toggle"] {
            XCTAssertTrue(element(app, item).isHittable, "\(item) is not in the toolbar")
        }
        shot("table-01")
        row(app, Self.foil).click()
        XCTAssertTrue(waitUntil { self.element(app, "card-panel-title").exists })
        app.typeText("+")
        waitForRows([Self.rune: 3, Self.foil: 2, Self.normal: 2, Self.kaisa: 1])
        click(row(app, Self.kaisa), holding: .shift)
        waitForCount(app, "3 cards")
        app.typeText("-")
        waitForRows([Self.rune: 3, Self.foil: 1, Self.normal: 1])
        shot("table-02-several")

        openPage(row(app, Self.normal))
        XCTAssertTrue(element(app, "card-page").waitForExistence(timeout: 5), "a double-click opened no page")
        app.toolbars.buttons["Back"].firstMatch.click()
        XCTAssertTrue(row(app, Self.normal).waitForExistence(timeout: 5))
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(element(app, "card-page").waitForExistence(timeout: 5), "Return opened no page")
    }

    /// Without the panel: beside it the last columns need a scroll at 900 pt.
    func testTheTablesHeadings() throws {
        let app = try launchCollection(inspector: "NO")
        showTable(app)
        let owned = app.windows.firstMatch.buttons["Owned"].firstMatch
        XCTAssertTrue(owned.waitForExistence(timeout: 5), "no heading")
        // Sorted by the number owned, high to low, then changed: the rows stay where they are.
        owned.click()
        XCTAssertTrue(waitUntil { self.row(app, Self.rune).frame.minY > self.row(app, Self.foil).frame.minY })
        owned.click()
        XCTAssertTrue(waitUntil { self.row(app, Self.rune).frame.minY < self.row(app, Self.foil).frame.minY })
        shot("table-03-by-owned")
        let place = row(app, Self.rune).frame.minY
        row(app, Self.rune).click()
        for _ in 0..<2 { app.typeText("-") }
        waitForRows([Self.rune: 1, Self.foil: 1, Self.normal: 2, Self.kaisa: 1])
        XCTAssertEqual(row(app, Self.rune).frame.minY, place, accuracy: 1, "the row moved")
        app.typeText("-")
        waitForRows([Self.foil: 1, Self.normal: 2, Self.kaisa: 1])
        app.typeText("+")
        waitForRows([Self.rune: 1, Self.foil: 1, Self.normal: 2, Self.kaisa: 1])
    }

    /// The view is kept on the device, not in the user folder; a selection made in the table is the gallery's too.
    func testTheViewIsKept() throws {
        let app = try launchCollection()
        let file = try XCTUnwrap(root).appending(path: "user/riftbound.json"), before = try Data(contentsOf: file)
        showTable(app)
        row(app, Self.normal).click()
        app.radioButtons["collection-view-gallery"].click()
        XCTAssertTrue(cell(app, Self.normal).waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntil { self.cell(app, Self.normal).isSelected })
        showTable(app)
        quit(app)
        app.launch()
        XCTAssertTrue(row(app, Self.foil).waitForExistence(timeout: 30), "the gallery after a relaunch")
        XCTAssertEqual(try Data(contentsOf: file), before)
    }
}

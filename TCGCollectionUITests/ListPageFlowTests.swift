import XCTest

/// The Mac's list pages (dark redesign, step 2): the field above each list, the controls under the pointer, and what "…"
/// holds. A set's page: `SetsFlowTests`.
final class ListPageFlowTests: UITestCase {
    /// Two printings owned, wanted and for sale; both decks want the one Kai'Sa owned, which waits for an answer.
    private static let file = """
        {"version": 1,
         "collection": [{"productID": 721334, "finish": "Normal", "count": 2, "condition": "", "name": "Dockside Lock-Up"},
                        {"productID": 722282, "finish": "Normal", "count": 2, "condition": "", "name": "Calm Rune (R02a)"},
                        {"productID": 721337, "finish": "Normal", "count": 1, "condition": "", "name": "Kai'Sa, Rebel"}],
         "wanted": [{"cardKey": "dockside lock up", "name": "Dockside Lock-Up", "count": 1},
                    {"cardKey": "calm rune", "name": "Calm Rune", "count": 1}],
         "forSale": [{"productID": 721334, "finish": "Normal", "count": 1, "name": "Dockside Lock-Up"},
                     {"productID": 722282, "finish": "Normal", "count": 1, "name": "Calm Rune (R02a)"}],
         "decks": [{"id": "rb1", "name": "Wind", "format": "standard", "active": true,
                    "cards": [{"cardKey": "kai sa rebel", "name": "Kai'Sa, Rebel", "section": "main", "count": 1}]},
                   {"id": "rb2", "name": "Cheap", "format": "standard", "active": true,
                    "cards": [{"cardKey": "kai sa rebel", "name": "Kai'Sa, Rebel", "section": "main", "count": 1}]}]}
        """

    private func launchList(_ screen: String, panel: Bool = false) throws -> XCUIApplication {
        try launch(game: "riftbound", extra: ["-screen", screen, "-inspector", panel ? "YES" : "NO"]) { _ in
            try self.writeUserFile(game: "riftbound", json: Self.file)
        }
    }

    private func field(_ app: XCUIApplication, _ list: String) -> XCUIElement { app.textFields["\(list)-field"].firstMatch }

    /// Command-F gives the list's field the keys, the header says "found", and Escape empties it.
    func testCommandFAndEscapeInEveryList() throws {
        let app = try launchList("collection")
        XCTAssertTrue(app.buttons["collection-cell-721334-Normal"].waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntilSynced(app))
        // `all-cards`: its field is the catalog's.
        for (screen, list, typed) in [("collection", "collection", "calm"), ("wanted", "wanted", "calm"), ("for-sale", "for-sale", "calm"),
                                      ("sets", "sets", "radiance"), ("all-cards", "catalog", "calm")] {
            element(app, "sidebar-\(screen)").click()
            XCTAssertTrue(field(app, list).waitForExistence(timeout: 10), "no field on \(screen)")
            let facts = element(app, "list-header-facts")
            XCTAssertTrue(waitUntil { facts.exists }, "no facts on \(screen)")
            XCTAssertFalse(text(facts).hasSuffix("found"), "\(screen): \(text(facts))")
            app.typeKey("f", modifierFlags: .command)
            app.typeText(typed)
            XCTAssertTrue(waitUntil { self.field(app, list).value as? String == typed }, "\(screen): \(field(app, list).value ?? "")")
            XCTAssertTrue(waitUntil { self.text(facts).hasSuffix("found") }, "\(screen): \(text(facts))")
            shot("list-page-01-\(screen)-found")
            app.typeKey(.escape, modifierFlags: [])
            XCTAssertTrue(waitUntil { (self.field(app, list).value as? String ?? "").isEmpty }, "Escape left the text on \(screen)")
            XCTAssertTrue(waitUntil { !self.text(facts).hasSuffix("found") }, "\(screen): \(text(facts))")
        }
    }

    /// The control stands at the cell's foot with the pointer on it; a press on it selects no card.
    func testPlusAndSoldUnderThePointer() throws {
        let app = try launchList("wanted")
        let wanted = app.buttons["wanted-cell-calm rune"]
        XCTAssertTrue(wanted.waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntilSynced(app))
        wanted.hover()
        shot("list-page-02-wanted-pointer")
        pressInCell(element(app, "wanted-cell-plus-calm rune"))
        XCTAssertTrue(waitUntil { wanted.label.hasPrefix("Calm Rune, ×2") }, wanted.label)

        element(app, "sidebar-for-sale").click()
        let sale = app.buttons["for-sale-cell-721334-Normal"]
        XCTAssertTrue(sale.waitForExistence(timeout: 10))
        sale.hover()
        shot("list-page-03-for-sale-pointer")
        let plus = element(app, "for-sale-plus-721334-Normal")
        pressInCell(plus)
        XCTAssertTrue(waitUntil { sale.label.hasPrefix("Dockside Lock-Up, ×2") }, sale.label)
        XCTAssertFalse(plus.isEnabled, "+ is on at the owned count")
        pressInCell(element(app, "for-sale-sold-721334-Normal"))
        let cancel = app.sheets.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 5), "Sold asked nothing")
        cancel.click()
        XCTAssertTrue(waitUntil { !app.sheets.firstMatch.exists })
        XCTAssertFalse(element(app, "card-panel").exists, "a press on the control selected the card")
    }

    /// Every item of every "…", in the wide page and beside the panel, where "…" holds the menus without room too.
    func testEveryItemOfEveryMoreMenu() throws {
        let items = ["collection": ["quick-add-open", "collection-import"], "wanted": ["wanted-decisions", "wanted-image", "wanted-pdf"],
                     "for-sale": ["for-sale-image", "for-sale-pdf"]]
        // Wanted's and For Sale's Sort has room beside the panel.
        let narrow = ["collection": ["collection-view", "collection-sort"]]
        for panel in [false, true] {
            let app = try launchList("collection", panel: panel)
            XCTAssertTrue(app.buttons["collection-cell-721334-Normal"].waitForExistence(timeout: 20))
            XCTAssertTrue(waitUntilSynced(app))
            for list in ["collection", "wanted", "for-sale"] {
                element(app, "sidebar-\(list)").click()
                XCTAssertTrue(field(app, list).waitForExistence(timeout: 10))
                XCTAssertTrue(waitUntil { self.element(app, "list-header-facts").exists }, "\(list) is not read")
                element(app, "\(list)-more").click()
                for item in (items[list] ?? []) + (panel ? narrow[list] ?? [] : []) {
                    let found = app.menuItems.matching(identifier: item).firstMatch
                    XCTAssertTrue(found.waitForExistence(timeout: 5), "no \(item), panel \(panel)")
                    XCTAssertTrue(found.isEnabled, "\(item) is off")
                }
                shot("list-page-04-\(list)-more-\(panel ? "panel" : "wide")")
                app.typeKey(.escape, modifierFlags: [])
                XCTAssertTrue(waitUntil { !app.menuItems.matching(identifier: items[list]?.first ?? "").firstMatch.exists })
                if !panel { for tool in narrow[list] ?? [] { XCTAssertTrue(element(app, tool).isHittable, "\(tool) is not in the tools") } }
            }
            element(app, "sidebar-all-cards").click()
            let menu = element(app, "catalog-menu")
            XCTAssertTrue(menu.waitForExistence(timeout: 10))
            XCTAssertTrue(waitUntil { menu.isEnabled })
            menu.click()
            for title in ["Refresh", "Rebuild catalog…", "Download Price History…"] {
                XCTAssertTrue(app.menuItems[title].firstMatch.waitForExistence(timeout: 5), "no \(title), panel \(panel)")
            }
            app.typeKey(.escape, modifierFlags: [])
            quit(app)
        }
    }
}

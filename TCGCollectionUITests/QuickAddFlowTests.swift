import XCTest

/// Quick Add on the Mac (efficiency step 3): cards added in a row by their numbers and Enter.
final class QuickAddFlowTests: UITestCase {
    private func open(_ game: String = "riftbound", rows: [StoredRow] = []) throws -> XCUIApplication {
        let app = try launch(game: game, extra: ["-screen", "collection"]) { root in
            try self.writeCollection(rows, game: game, in: root)
        }
        XCTAssertTrue(waitUntilSynced(app))
        return app
    }

    private func waitForText(_ app: XCUIApplication, _ identifier: String, _ expected: String,
                             file: StaticString = #filePath, line: UInt = #line) {
        let target = element(app, identifier)
        XCTAssertTrue(waitUntil { target.exists && self.text(target) == expected },
                      "\(identifier): \(target.exists ? text(target) : "not there"), not \(expected)", file: file, line: line)
    }

    /// Chooses the set with the keys alone; the field then has them.
    private func chooseSet(_ app: XCUIApplication, _ name: String) {
        app.buttons["quick-add-set"].click()
        XCTAssertTrue(app.textFields["quick-add-set-field"].waitForExistence(timeout: 5), "no field for the set")
        app.typeText(name + "\r")
        XCTAssertTrue(app.textFields["quick-add-field"].waitForExistence(timeout: 5), "the set was not taken")
        XCTAssertTrue(waitUntil { app.buttons["quick-add-set"].label == "Set, \(name)" }, app.buttons["quick-add-set"].label)
    }

    private func stored(_ game: String) throws -> [String: Int] {
        Dictionary(try storedCollection(game: game).map { ("\($0.productID) \($0.finish)", $0.count) }, uniquingKeysWith: +)
    }

    /// Goal 1: after the set only numbers and Enter; then Cmd-Z, a count of the list, and the list ends with the panel.
    func testCardsInARow() throws {
        let app = try open()
        let width = app.windows.firstMatch.frame.width
        moreItem(app, "quick-add-open", of: "collection").click()
        XCTAssertTrue(app.textFields["quick-add-field"].waitForExistence(timeout: 5), "no Quick Add")
        chooseSet(app, "Radiance")
        app.typeText("136\r3x63\rr02a\r")
        waitForText(app, "quick-add-count", "5 cards added")
        shot("quick-add-01-three-cards")
        XCTAssertEqual(app.windows.firstMatch.frame.width, width, "the window grew")
        XCTAssertTrue(waitUntil { (try? self.stored("riftbound")) == ["721334 Normal": 1, "721337 Normal": 3, "722282 Normal": 1] },
                      "\((try? stored("riftbound")) ?? [:])")
        app.typeKey("z", modifierFlags: .command)
        waitForText(app, "quick-add-count", "4 cards added")
        app.typeText("999\r")
        waitForText(app, "quick-add-message", "No card 999 in this set.")
        XCTAssertEqual(app.textFields["quick-add-field"].value as? String, "999")
        element(app, "inspector-close").click()
        XCTAssertTrue(waitUntil { !app.textFields["quick-add-field"].exists })
        moreItem(app, "quick-add-open", of: "collection").click()
        XCTAssertTrue(app.textFields["quick-add-field"].waitForExistence(timeout: 5))
        XCTAssertFalse(element(app, "quick-add-count").exists, "the list outlived Quick Add")
        XCTAssertEqual(app.buttons["quick-add-set"].label, "Set, Radiance", "the set used last is not there")
    }

    /// Two cards on one number: the first Enter goes into the matches, an arrow moves, the second Enter adds.
    func testTwoCardsOnOneNumber() throws {
        let app = try open("yu-gi-oh")
        app.typeKey("a", modifierFlags: [.command, .shift])
        XCTAssertTrue(app.textFields["quick-add-field"].waitForExistence(timeout: 5), "the menu command opened nothing")
        chooseSet(app, "Beyond the Brave")
        app.typeText("1\r")
        let first = app.buttons["quick-add-match-719834"], second = app.buttons["quick-add-match-719835"]
        XCTAssertTrue(waitUntil { first.exists && second.exists && first.isSelected }, "Enter did not go into the matches")
        XCTAssertFalse(element(app, "quick-add-count").exists, "a card was added unseen")
        app.typeKey(.downArrow, modifierFlags: [])
        XCTAssertTrue(waitUntil { second.isSelected }, "the arrow did not move")
        shot("quick-add-02-two-cards")
        app.typeText("\r")
        waitForText(app, "quick-add-count", "1 card added")
        XCTAssertTrue(waitUntil { (try? self.storedCollection(game: "yu-gi-oh").map(\.productID)) == [719835] })
    }

    /// A name; then a press on a card shows Card, and the tab brings Quick Add back with its list.
    func testANameAndTheTabs() throws {
        let app = try open(rows: [StoredRow(productID: 722282, finish: "Normal", count: 1, name: "Calm Rune (R02a)")])
        moreItem(app, "quick-add-open", of: "collection").click()
        XCTAssertTrue(app.textFields["quick-add-field"].waitForExistence(timeout: 5))
        app.typeText("dockside lock-up\r")
        waitForText(app, "quick-add-count", "1 card added")
        app.buttons["collection-cell-722282-Normal"].click()
        waitForText(app, "card-panel-title", "Calm Rune (R02a)")
        element(app, "inspector-tab-quick-add").click()
        waitForText(app, "quick-add-count", "1 card added")
        shot("quick-add-03-tabs")
    }

    /// The finish is a menu under the set; after a choice in it the next number goes into the field without a click.
    func testTheFinishMenuLeavesTheKeysInTheField() throws {
        let app = try open()
        moreItem(app, "quick-add-open", of: "collection").click()
        XCTAssertTrue(app.textFields["quick-add-field"].waitForExistence(timeout: 5), "no Quick Add")
        chooseSet(app, "Radiance")
        let finish = element(app, "quick-add-finish")
        XCTAssertTrue(finish.waitForExistence(timeout: 5), "no finish for a set with foils")
        finish.click()
        let foil = finish.menuItems["Foil"].firstMatch
        XCTAssertTrue(foil.waitForExistence(timeout: 5), "no Foil in the menu")
        foil.click()
        XCTAssertTrue(waitUntil { finish.label == "Finish, Foil" || finish.title == "Finish, Foil" }, "\(finish.label) \(finish.title)")
        app.typeText("136\r")
        waitForText(app, "quick-add-count", "1 card added")
        XCTAssertTrue(waitUntil { (try? self.stored("riftbound")) == ["721334 Foil": 1] }, "\((try? stored("riftbound")) ?? [:])")
        shot("quick-add-04-finish")
    }
}

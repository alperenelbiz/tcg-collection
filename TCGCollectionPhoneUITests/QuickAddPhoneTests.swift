import XCTest

/// Quick Add on the iPhone (efficiency step 3): its sheet with its own number pad.
final class QuickAddPhoneTests: PhoneUITestCase {
    private func open(_ game: String = "riftbound", extra: [String] = []) -> XCUIApplication {
        let app = launch(game: game, extra: ["-screen", "collection"] + extra, prepare: { root in
            try self.writeCollection([], game: game)
        })
        let plus = app.buttons["quick-add-open"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 30), "no + on the Collection")
        plus.tap()
        XCTAssertTrue(app.buttons["quick-add-done"].waitForExistence(timeout: 10), "no Quick Add")
        return app
    }

    private func key(_ app: XCUIApplication, _ name: String) -> XCUIElement { app.buttons["quick-add-key-\(name)"].firstMatch }
    private func add(_ app: XCUIApplication) -> XCUIElement { app.buttons["quick-add-add"].firstMatch }

    private func type(_ app: XCUIApplication, _ digits: String) {
        for digit in digits { key(app, String(digit)).tap() }
    }

    private func waitForText(_ app: XCUIApplication, _ identifier: String, _ expected: String,
                             file: StaticString = #filePath, line: UInt = #line) {
        let target = app.staticTexts[identifier].firstMatch
        XCTAssertTrue(waitUntil(timeout: 15) { target.exists && self.text(target) == expected },
                      "\(identifier): \(target.exists ? text(target) : "not there"), not \(expected)", file: file, line: line)
    }

    private func chooseSet(_ app: XCUIApplication, _ name: String) {
        let set = app.buttons["quick-add-set"].firstMatch
        XCTAssertTrue(waitUntil(timeout: 60) { set.isEnabled && set.isHittable }, "Quick Add stays off")
        set.tap()
        let field = app.textFields["quick-add-set-field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "no field for the set")
        field.typeText(name + "\n")
        XCTAssertTrue(waitUntil(timeout: 10) { set.exists && set.label == "Set, \(name)" }, "the set was not taken")
    }

    private func stored(_ game: String) -> [Int: Int] {
        guard let file = root?.appending(path: "user/\(game).json"), let data = try? Data(contentsOf: file),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rows = object["collection"] as? [[String: Any]] else { return [:] }
        return Dictionary(rows.compactMap { row in
            (row["productID"] as? Int).flatMap { id in (row["count"] as? Int).map { (id, $0) } }
        }, uniquingKeysWith: +)
    }

    /// Goal 1 on the pad: number, Add, number, Add; then the message over the Collection takes all back at once.
    func testCardsInARowAndOneUndo() {
        let app = open()
        chooseSet(app, "Radiance")
        // Set and finish share a line where they fit.
        let set = app.buttons["quick-add-set"].firstMatch, normal = app.buttons["quick-add-finish-Normal"].firstMatch
        XCTAssertTrue(normal.waitForExistence(timeout: 5), "no finish")
        XCTAssertEqual(set.frame.midY, normal.frame.midY, accuracy: 1, "set \(set.frame), finish \(normal.frame)")
        XCTAssertLessThan(set.frame.maxX, normal.frame.minX)
        XCTAssertGreaterThan(set.frame.width, 150, "no room for the set's name")
        type(app, "136")
        waitForText(app, "quick-add-typed", "136")
        shot("quick-add-phone-01-match")
        add(app).tap()
        type(app, "63")
        key(app, "x3").tap()
        waitForText(app, "quick-add-typed", "3×63")
        add(app).tap()
        waitForText(app, "quick-add-count", "4 cards added")
        XCTAssertTrue(waitUntil(timeout: 10) { self.stored("riftbound") == [721334: 1, 721337: 3] }, "\(stored("riftbound"))")
        app.buttons["added-plus-721334-Normal"].firstMatch.tap()
        waitForText(app, "quick-add-count", "5 cards added")
        shot("quick-add-phone-01b-added")
        // Nothing found, no room for it.
        let step = app.buttons["added-plus-721334-Normal"].firstMatch.frame, other = app.buttons["added-plus-721337-Normal"].firstMatch.frame
        XCTAssertLessThan(min(step.minY, other.minY) - set.frame.maxY, 36, "an empty gap over the added cards")
        let foil = app.buttons["quick-add-finish-Foil"].firstMatch
        XCTAssertGreaterThanOrEqual(foil.frame.height, 44, "a small target: \(foil.frame)")
        foil.tap()
        XCTAssertTrue(waitUntil(timeout: 5) { foil.isSelected }, "Foil is not chosen")
        type(app, "999")
        waitForText(app, "quick-add-message", "No card 999 in this set.")
        shot("quick-add-phone-02-nothing")
        key(app, "delete").tap()
        waitForText(app, "quick-add-typed", "99")
        app.buttons["quick-add-done"].firstMatch.tap()
        let message = element(app, "change-message").firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 5), "no message over the Collection")
        XCTAssertTrue(message.staticTexts["5 cards added"].exists, "another message")
        shot("quick-add-phone-03-message")
        // It takes no tap in its first second.
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))
        app.buttons["change-message-undo"].firstMatch.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { self.stored("riftbound").isEmpty }, "\(stored("riftbound"))")
    }

    /// Two cards share the number: Add goes into the matches, a tap takes the other one, Add adds it. Then Undo in the sheet.
    func testTwoCardsOnOneNumber() {
        let app = open("yu-gi-oh")
        chooseSet(app, "Beyond the Brave")
        type(app, "1")
        add(app).tap()
        let first = app.buttons["quick-add-match-719834"].firstMatch, second = app.buttons["quick-add-match-719835"].firstMatch
        XCTAssertTrue(waitUntil(timeout: 10) { first.exists && first.isSelected }, "Add did not go into the matches")
        XCTAssertEqual(stored("yu-gi-oh"), [:], "a card was added unseen")
        second.tap()
        XCTAssertTrue(waitUntil(timeout: 5) { second.isSelected }, "the tap did not choose")
        shot("quick-add-phone-04-two-cards")
        add(app).tap()
        waitForText(app, "quick-add-count", "1 card added")
        XCTAssertTrue(waitUntil(timeout: 10) { self.stored("yu-gi-oh") == [719835: 1] }, "\(stored("yu-gi-oh"))")
        app.buttons["quick-add-undo"].firstMatch.tap()
        waitForText(app, "quick-add-count", "Quick Add")
        XCTAssertTrue(waitUntil(timeout: 10) { self.stored("yu-gi-oh").isEmpty })
        XCTAssertFalse(app.buttons["quick-add-undo"].firstMatch.isEnabled)
    }

    /// ABC brings the keyboard, which stays after an add; names need no set.
    func testNamesWithTheKeyboard() {
        let app = open()
        XCTAssertTrue(waitUntil(timeout: 60) { self.key(app, "abc").isEnabled }, "Quick Add stays off")
        key(app, "abc").tap()
        let field = app.textFields["quick-add-field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "no field")
        field.typeText("dockside lock-up\n")
        waitForText(app, "quick-add-count", "1 card added")
        app.typeText("kai'sa, rebel\n")
        waitForText(app, "quick-add-count", "2 cards added")
        shot("quick-add-phone-05-keyboard")
        for part in [key(app, "123"), add(app)] { XCTAssertEqual(part.frame.height, 44, accuracy: 0.6, "\(part)") }
        XCTAssertEqual(key(app, "123").frame.midY, add(app).frame.midY, accuracy: 0.6)
        XCTAssertEqual(stored("riftbound"), [721334: 1, 721337: 1])
        key(app, "123").tap()
        XCTAssertTrue(key(app, "1").waitForExistence(timeout: 5), "no pad")
    }

    /// From a card's sheet: that one goes first. And the largest text: the pad and the counts can still be used.
    func testAfterACardsSheetAtTheLargestText() {
        let app = launch(extra: ["-screen", "collection", "-UIPreferredContentSizeCategoryName",
                                 "UICTContentSizeCategoryAccessibilityXXXL"], prepare: { root in
            try self.writeCollection([["productID": 721334, "finish": "Normal", "count": 1, "condition": "",
                                       "name": "Dockside Lock-Up"]], game: "riftbound")
        })
        let cell = app.buttons["collection-cell-721334-Normal"].firstMatch
        XCTAssertTrue(waitUntil(timeout: 30) { cell.exists && cell.isHittable }, "no cell")
        cell.tap()
        XCTAssertTrue(element(app, "card-panel").waitForExistence(timeout: 10), "no card sheet")
        app.buttons["quick-add-open"].firstMatch.tap()
        XCTAssertTrue(app.buttons["quick-add-done"].waitForExistence(timeout: 10), "no Quick Add after the card's sheet")
        XCTAssertFalse(element(app, "card-panel").exists)
        chooseSet(app, "Radiance")
        // No room beside the set: the finish stands under it.
        let set = app.buttons["quick-add-set"].firstMatch, normal = app.buttons["quick-add-finish-Normal"].firstMatch
        XCTAssertTrue(normal.waitForExistence(timeout: 5), "no finish")
        XCTAssertGreaterThanOrEqual(normal.frame.minY, set.frame.maxY, "set \(set.frame), finish \(normal.frame)")
        type(app, "63")
        add(app).tap()
        waitForText(app, "quick-add-count", "1 card added")
        shot("quick-add-phone-06-largest-text")
        XCTAssertTrue(add(app).isHittable)
        XCTAssertTrue(app.windows.firstMatch.frame.contains(add(app).frame), "Add leaves the screen")
    }
}

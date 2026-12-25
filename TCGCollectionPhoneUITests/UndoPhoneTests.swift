import XCTest

/// Efficiency step 1 on the iPhone: the message after a change (`change-message`) and its "Undo", over pushed pages and
/// above the status line and the tab bar.
final class UndoPhoneTests: PhoneUITestCase {
    private static let dockside = 721334
    private static let longName = "Vanished Cards of the Extraordinarily Long Riftbound Archive"

    private func tab(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.tabBars.buttons[title].firstMatch
    }

    /// Dockside Lock-Up ×1 in the collection (also for sale with `forSale`), launched on the Collection; its card page,
    /// once the count is read.
    private func openOwnedCard(forSale: Bool = false) -> XCUIApplication {
        let app = launch(prepare: { root in
            try self.writeCollection([["productID": Self.dockside, "finish": "Normal", "count": 1, "condition": "",
                                       "name": "Dockside Lock-Up"]], game: "riftbound")
            guard forSale else { return }
            let file = root.appending(path: "user/riftbound.json")
            var object = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
            object["forSale"] = [["productID": Self.dockside, "finish": "Normal", "count": 1, "name": "Dockside Lock-Up"]]
            try JSONSerialization.data(withJSONObject: object).write(to: file)
        })
        let cell = app.buttons["collection-cell-\(Self.dockside)-Normal"].firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 30), "no Collection cell")
        XCTAssertTrue(waitUntil(timeout: 30) { cell.isHittable }, "the cell is not hittable")
        openPage(cell)
        XCTAssertTrue(element(app, "card-page").waitForExistence(timeout: 10), "no card page")
        let owned = app.staticTexts["card-owned"].firstMatch
        XCTAssertTrue(waitUntil(timeout: 20) { self.text(owned) == "In your collection: 1" }, text(owned))
        return app
    }

    /// The message goes after 6 s; the Collection's bar still takes the change back. The number is typed in the card sheet.
    func testUndoStaysInTheBarOfAList() throws {
        let app = launch(prepare: { _ in
            try self.writeCollection([["productID": Self.dockside, "finish": "Normal", "count": 1, "condition": "",
                                       "name": "Dockside Lock-Up"]], game: "riftbound")
        })
        let cell = app.buttons["collection-cell-\(Self.dockside)-Normal"].firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 30), "no Collection cell")
        let undo = app.buttons["list-undo"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 10), "no Undo in the bar")
        XCTAssertFalse(undo.isEnabled, "there is nothing to take back")
        shot("undo-list-before")
        cell.tap()
        let number = app.staticTexts["count-value-Normal"].firstMatch
        XCTAssertTrue(number.waitForExistence(timeout: 10), "no number in the sheet")
        XCTAssertTrue(waitUntil(timeout: 10) { number.isHittable })
        shot("undo-list-sheet")
        number.tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "a tap on the number asks for none")
        field.typeText("12")
        shot("undo-list-typed")
        app.alerts.buttons["Set"].tap()
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedCount() == 12 }, "\(String(describing: storedCount()))")
        app.buttons["card-panel-close"].firstMatch.tap()
        XCTAssertTrue(waitUntil(timeout: 15) { !self.element(app, "change-message").exists }, "the message stays")
        XCTAssertTrue(waitUntil(timeout: 5) { undo.isEnabled && undo.isHittable }, "no Undo after the message")
        shot("undo-list-after")
        undo.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedCount() == 1 }, "\(String(describing: storedCount()))")
    }

    private func storedCount() -> Int? {
        guard let file = root?.appending(path: "user/riftbound.json"), let data = try? Data(contentsOf: file),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rows = object["collection"] as? [[String: Any]] else { return nil }
        return rows.first { $0["productID"] as? Int == Self.dockside }?["count"] as? Int
    }

    /// The frames of the message and of what it must leave free. The message stays 6 s and a query costs seconds on a
    /// busy Mac, so all are read from one snapshot.
    private struct Frames {
        var message: CGRect?
        var undo: CGRect?
        var status: CGRect?
        var tabBar: CGRect?
    }

    /// The frames once the message shows and has moved in from below (0.2 s).
    private func frames(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) throws -> Frames {
        XCTAssertTrue(element(app, "change-message").firstMatch.waitForExistence(timeout: 5), "no message",
                      file: file, line: line)
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        var found = Frames()
        func walk(_ node: any XCUIElementSnapshot) {
            if node.identifier == "change-message", found.message == nil { found.message = node.frame }
            if node.identifier == "change-message-undo", found.undo == nil { found.undo = node.frame }
            if node.identifier == "status-inset", node.frame.height > 0 { found.status = node.frame }
            if node.elementType == .tabBar, found.tabBar == nil { found.tabBar = node.frame }
            node.children.forEach(walk)
        }
        walk(try app.snapshot())
        return found
    }

    /// The message is wholly above the tab bar and, when it shows, the status line.
    private func assertAboveTheBars(_ frames: Frames, file: StaticString = #filePath, line: UInt = #line) throws {
        let message = try XCTUnwrap(frames.message, "no message", file: file, line: line)
        var limit = try XCTUnwrap(frames.tabBar, "no tab bar", file: file, line: line).minY
        if let status = frames.status { limit = min(limit, status.minY) }
        XCTAssertLessThanOrEqual(message.maxY, limit + 0.5,
                                 "the message \(message) covers the bars (top \(limit))", file: file, line: line)
    }

    /// `+` on a card page → the message → its Undo: the count is back, on the page and in the file.
    func testUndoOnTheIPhone() {
        let app = openOwnedCard()
        app.buttons["count-plus-Normal"].firstMatch.tap()
        let message = element(app, "change-message").firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 5), "no message on the pushed page")
        let undo = app.buttons["change-message-undo"].firstMatch
        shot("undo-phone-01-card-page")
        XCTAssertTrue(waitUntil(timeout: 5) { self.storedCount() == 2 }, "\(String(describing: storedCount()))")
        // The message takes no tap for a second after a change, so a fast second tap on `+` never undoes.
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))
        // No query of its own before the tap (the message stays 6 s): the tap fails when Undo cannot be hit.
        undo.tap()
        XCTAssertTrue(waitUntil(timeout: 5) { self.storedCount() == 1 }, "\(String(describing: storedCount()))")
        let owned = app.staticTexts["card-owned"].firstMatch
        XCTAssertTrue(waitUntil(timeout: 5) { self.text(owned) == "In your collection: 1" }, text(owned))
        XCTAssertTrue(waitUntil(timeout: 5) { !undo.exists }, "Undo beside what was undone")
        XCTAssertTrue(message.exists, "no message of the undo")
        shot("undo-phone-02-undone")
    }

    /// A 60-character card name, on a deck page: the message stays 16 pt inside the screen, Undo is whole and 44 pt tall.
    func testALongNameInTheMessage() throws {
        XCTAssertEqual(Self.longName.count, 60)
        let app = launch(extra: ["-screen", "decks"], prepare: { root in
            let folder = root.appending(path: "user", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data("""
                {"version": 1, "collection": [],
                 "decks": [{"id": "rb1", "name": "Long", "format": "standard", "active": false,
                            "cards": [{"cardKey": "vanished long", "name": "\(Self.longName)", "section": "main",
                                       "count": 1}]}]}
                """.utf8).write(to: folder.appending(path: "riftbound.json"))
        })
        XCTAssertTrue(element(app, "sidebar-deck-rb1").waitForExistence(timeout: 20), "no deck row")
        element(app, "sidebar-deck-rb1").tap()
        let row = element(app, "deck-cell-vanished long-main").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 30), "no row")
        row.press(forDuration: 1.2)
        let add = app.buttons["Add one copy"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5), "no Add one copy")
        let screen = app.windows.firstMatch.frame
        add.tap()
        let frames = try frames(app)
        shot("undo-phone-03-long-name")
        let message = try XCTUnwrap(frames.message), undo = try XCTUnwrap(frames.undo, "no Undo")
        XCTAssertGreaterThanOrEqual(message.minX, screen.minX + 16 - 0.5, "\(message)")
        XCTAssertLessThanOrEqual(message.maxX, screen.maxX - 16 + 0.5, "\(message)")
        XCTAssertEqual(message.height, 48, accuracy: 1, "\(message)")
        XCTAssertGreaterThanOrEqual(undo.height, 44, "Undo \(undo)")
        XCTAssertGreaterThanOrEqual(undo.width, 44, "Undo \(undo)")
        XCTAssertTrue(message.insetBy(dx: -0.5, dy: -0.5).contains(undo), "Undo \(undo) leaves \(message)")
        try assertAboveTheBars(frames)
    }

    /// On pushed pages (a card page, a set's page) the message covers neither the status line nor the tab bar, whose tabs
    /// stay usable under it.
    func testTheMessageLeavesTheTabBarFree() throws {
        // Taking the only copy, which is for sale, also says "1 copy is no longer for sale." in the status line.
        let app = openOwnedCard(forSale: true)
        app.buttons["count-minus-Normal"].firstMatch.tap()
        let onCard = try frames(app)
        shot("undo-phone-05-status-line")
        XCTAssertNotNil(onCard.status, "no status line")
        try assertAboveTheBars(onCard)
        tab(app, "Sets").tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'sets-row-'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 30), "the Sets tab did not open under the message")
        row.tap()
        let plus = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'set-cell-plus-'")).firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 20), "no set cell")
        XCTAssertTrue(waitUntil(timeout: 20) { plus.isEnabled && plus.isHittable }, "+ is off")
        plus.tap()
        let onSet = try frames(app)
        shot("undo-phone-04-set-page")
        XCTAssertNotNil(onSet.undo, "no Undo on the set's page")
        try assertAboveTheBars(onSet)
        XCTAssertTrue(element(app, "set-screen").exists, "not on the set's page")
    }
}

import XCTest

/// Efficiency step 4 on the iPhone: three columns in the galleries, and the Collection as a list with counts.
final class CollectionListPhoneTests: PhoneUITestCase {
    private static let foil = "721334-Foil", normal = "721334-Normal", kaisa = "721337-Normal", rune = "722282-Normal"

    /// By name: Calm Rune ×3, Dockside Lock-Up Foil ×1 and Normal ×2, Kai'Sa ×1.
    private func launchCollection(screen: String = "collection", extra: [String] = []) -> XCUIApplication {
        let app = launch(extra: ["-screen", screen] + extra, prepare: { root in
            let folder = root.appending(path: "user", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data("""
            {"version": 1, "collection": [
              {"productID": 722282, "finish": "Normal", "count": 3, "condition": "", "name": "Calm Rune (R02a)"},
              {"productID": 721334, "finish": "Foil", "count": 1, "condition": "", "name": "Dockside Lock-Up"},
              {"productID": 721334, "finish": "Normal", "count": 2, "condition": "", "name": "Dockside Lock-Up"},
              {"productID": 721337, "finish": "Normal", "count": 1, "condition": "", "name": "Kai'Sa, Rebel"}],
             "forSale": [{"productID": 721334, "finish": "Foil", "count": 1, "name": "Dockside Lock-Up"},
                         {"productID": 721334, "finish": "Normal", "count": 1, "name": "Dockside Lock-Up"},
                         {"productID": 722282, "finish": "Normal", "count": 1, "name": "Calm Rune (R02a)"}]}
            """.utf8).write(to: folder.appending(path: "riftbound.json"))
        })
        return app
    }

    private func cell(_ app: XCUIApplication, _ key: String, _ prefix: String = "collection-cell") -> XCUIElement {
        app.buttons["\(prefix)-\(key)"].firstMatch
    }

    private func showList(_ app: XCUIApplication) {
        XCTAssertTrue(cell(app, Self.rune).waitForExistence(timeout: 30))
        chooseView(app, "List")
        XCTAssertTrue(app.buttons["collection-cell-plus-\(Self.rune)"].firstMatch.waitForExistence(timeout: 5), "no list")
    }

    private func chooseView(_ app: XCUIApplication, _ title: String) {
        let view = app.buttons["collection-view"].firstMatch
        XCTAssertTrue(view.waitForExistence(timeout: 10), "no View in the page")
        // By its place: over a scrolled list XCUITest takes the cell under the header for the one a tap would hit.
        view.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let item = app.buttons["collection-view-\(title == "List" ? "table" : "gallery")"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "no \(title) in View")
        item.tap()
    }

    func testThreeColumns() {
        let app = launchCollection(), screen = app.windows.firstMatch.frame
        XCTAssertTrue(cell(app, Self.kaisa).waitForExistence(timeout: 30))
        let row = [Self.rune, Self.foil, Self.normal].map { cell(app, $0).frame }
        XCTAssertTrue(row.allSatisfy { abs($0.minY - row[0].minY) < 1 }, "\(row)")
        XCTAssertGreaterThan(cell(app, Self.kaisa).frame.minY, row[0].maxY)
        XCTAssertLessThanOrEqual(row[2].maxX, screen.maxX - 16 + 0.5)
        shot("list-01-three-columns")
        // A long press changes a count.
        cell(app, Self.rune).press(forDuration: 1.2)
        let add = app.buttons["Add One"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5), "a long press has no Add One")
        XCTAssertTrue(app.buttons["Remove One"].firstMatch.exists)
        add.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { self.cell(app, Self.rune).label.contains("×4") }, cell(app, Self.rune).label)
        element(app, "collection-switch").buttons["For sale"].tap()
        XCTAssertTrue(cell(app, Self.foil, "for-sale-cell").waitForExistence(timeout: 10))
        let sale = [Self.rune, Self.foil, Self.normal].map { cell(app, $0, "for-sale-cell").frame }
        XCTAssertTrue(sale.allSatisfy { abs($0.minY - sale[0].minY) < 1 }, "\(sale)")
        for key in [Self.rune, Self.foil, Self.normal] {
            let sold = app.buttons["for-sale-sold-\(key)"].firstMatch.frame
            XCTAssertGreaterThanOrEqual(min(sold.width, sold.height), 44 - 0.5)
            XCTAssertLessThanOrEqual(sold.width, sale[0].width + 0.5, "Sold is wider than its cell")
        }
        shot("list-02-for-sale")
    }

    func testTheListChangesCounts() {
        let app = launchCollection(), screen = app.windows.firstMatch.frame
        showList(app)
        shot("list-03-rows")
        let plus = app.buttons["collection-cell-plus-\(Self.foil)"].firstMatch
        let minus = app.buttons["collection-cell-minus-\(Self.foil)"].firstMatch
        for target in [plus, minus] { XCTAssertGreaterThanOrEqual(min(target.frame.width, target.frame.height), 44 - 0.5) }
        XCTAssertLessThanOrEqual(plus.frame.maxX, screen.maxX - 16 + 0.5)
        plus.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { self.cell(app, Self.foil).label.contains("×2") }, cell(app, Self.foil).label)
        XCTAssertFalse(element(app, "card-panel").exists, "+ selected the card")
        minus.tap(); minus.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !self.cell(app, Self.foil).exists })
        // The message takes no tap for a second after a change.
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))
        app.buttons["change-message-undo"].firstMatch.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { self.cell(app, Self.foil).exists }, "Undo did not bring the row back")
        cell(app, Self.normal).tap()
        XCTAssertTrue(element(app, "card-panel").waitForExistence(timeout: 5), "a tap opened no sheet")
        XCTAssertTrue(waitUntil(timeout: 10) { self.cell(app, Self.normal).isSelected })
        shot("list-04-selected")
        app.buttons["card-panel-close"].firstMatch.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !self.element(app, "card-panel").exists })
        chooseView(app, "Gallery")
        XCTAssertTrue(waitUntil(timeout: 10) { !plus.exists }, "View did not show the gallery")
    }

    func testAtTheLargestTextSize() {
        let app = launchCollection(extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        XCTAssertTrue(cell(app, Self.kaisa).waitForExistence(timeout: 30))
        XCTAssertGreaterThan(cell(app, Self.normal).frame.minY, cell(app, Self.rune).frame.maxY, "three columns")
        showList(app)
        let screen = app.windows.firstMatch.frame
        for key in [Self.rune, Self.foil] {
            let plus = app.buttons["collection-cell-plus-\(key)"].firstMatch.frame
            XCTAssertLessThanOrEqual(plus.maxX, screen.maxX)
            XCTAssertLessThanOrEqual(plus.maxY, cell(app, key).frame.maxY + 1, "the control hangs out of its row")
        }
        shot("list-05-largest-text")
    }
}

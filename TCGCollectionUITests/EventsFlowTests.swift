import XCTest

/// The events on the Mac: an event by hand and by its link, its rounds, its notes with Cmd-Q and Cmd-Z.
final class EventsFlowTests: UITestCase {
    /// An event played a day ago; a round is missing.
    private static let file: String = {
        let day = Date(timeIntervalSinceNow: -86400).formatted(.iso8601)
        return #"""
        {"version": 1, "collection": [], "events": [{"id": "e1", "name": "Nexus Night", "date": "\#(day)", "store": "Demo Cards", "bestOf": 3,
         "plannedRounds": 3, "notes": "Half the room was on Jinx.", "rounds": []}]}
        """#
    }()

    /// `<root>/fixtures`: the fixtures with three legends, which they have none of. Without one there are no matchups.
    private func prepareLegends(in root: URL) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let fixtures = root.appending(path: "fixtures", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: Self.fixturesDirectory, to: fixtures)
        let file = fixtures.appending(path: "products-89.json")
        var products = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        var results = try XCTUnwrap(products["results"] as? [[String: Any]])
        let pattern = try XCTUnwrap(results.first { $0["productId"] as? Int == 721337 })
        let legends = [("Kai'Sa, Daughter of the Void", "Fury;Mind"), ("Viktor, Herald of the Arcane", "Mind;Order"),
                       ("Jinx, Loose Cannon", "Fury;Chaos")]
        for (index, legend) in legends.enumerated() {
            var card = pattern
            card["productId"] = 799101 + index
            card["name"] = legend.0
            card["cleanName"] = legend.0
            card["extendedData"] = (card["extendedData"] as? [[String: Any]] ?? []).map { field in
                let new = ["Number": "20\(index)/167", "Card Type": "Legend", "Domain": legend.1]
                guard let name = field["name"] as? String, let value = new[name] else { return field }
                return ["name": name, "displayName": name, "value": value]
            }
            results.append(card)
        }
        products["results"] = results
        try JSONSerialization.data(withJSONObject: products).write(to: file)
    }

    private func launchEvents(_ json: String? = nil) throws -> XCUIApplication {
        let app = try launch(game: "riftbound", extra: { root in
            ["-fixtures", root.appending(path: "fixtures").path, "-screen", "events"]
        }, fixtures: false) { root in
            try prepareLegends(in: root)
            try writePinPrices(in: root)
            if let json { try writeUserFile(game: "riftbound", json: json) }
        }
        XCTAssertTrue(element(app, "events-new").waitForExistence(timeout: 20), "no events")
        XCTAssertTrue(waitUntilSynced(app))
        return app
    }

    private func storedEvents() -> [[String: Any]] {
        ((try? storedUserFile(game: "riftbound")) ?? nil)?["events"] as? [[String: Any]] ?? []
    }

    private func openEvent(_ app: XCUIApplication) {
        element(app, "event-row-e1").click()
        XCTAssertTrue(element(app, "event-notes").waitForExistence(timeout: 10), "the page did not open")
    }

    private func press(_ app: XCUIApplication, _ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(app, identifier)
        XCTAssertTrue(target.waitForExistence(timeout: 5), "no \(identifier)", file: file, line: line)
        target.click()
    }

    private func notes(_ app: XCUIApplication) -> XCUIElement { app.textViews["event-notes"] }

    func testAnEventByHand() throws {
        let app = try launchEvents()
        XCTAssertTrue(element(app, "sidebar-events").exists)
        XCTAssertFalse(element(app, "inspector-toggle").exists, "the card panel's button is on the events")
        shot("events-01-empty")
        press(app, "events-new")
        press(app, "event-form-name")
        app.typeText("Friday Night")
        press(app, "event-form-store")
        app.typeText("Demo Cards")
        shot("events-02-form", of: app.sheets.firstMatch)
        // Return is the white button.
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(element(app, "event-page").waitForExistence(timeout: 10), "the new event's page did not open")
        XCTAssertEqual(text(element(app, "event-header-name")), "Friday Night")
        XCTAssertTrue(waitUntil { self.storedEvents().first?["store"] as? String == "Demo Cards" })
        shot("events-03-page")
        app.toolbars.buttons["Back"].firstMatch.click()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'event-row-'")).firstMatch
            .waitForExistence(timeout: 5), "Back did not return to the list")

        press(app, "events-new")
        press(app, "event-form-name")
        app.typeText("Nothing")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(waitUntil { !app.sheets.firstMatch.exists }, "Escape did not cancel")
        XCTAssertEqual(storedEvents().count, 1)
    }

    func testAnEventByItsLink() throws {
        let app = try launchEvents()
        press(app, "events-link")
        app.typeText("playriftbound.com/en-US/events/100000000000000001\n")
        let name = element(app, "event-form-name")
        XCTAssertTrue(name.waitForExistence(timeout: 10), "Return opened no form")
        XCTAssertTrue(waitUntil { self.text(name) == "Nexus Night" }, "the page was not read: \(text(name))")
        XCTAssertEqual(text(element(app, "event-form-store")), "Demo Cards")
        shot("events-04-link", of: app.sheets.firstMatch)
        press(app, "event-form-add")
        XCTAssertTrue(element(app, "event-page").waitForExistence(timeout: 10))
        XCTAssertTrue(waitUntil { self.storedEvents().first?["linkID"] as? String == "100000000000000001" })
    }

    func testThreeRounds() throws {
        let app = try launchEvents(Self.file)
        openEvent(app)
        for (number, result) in ["Won", "Lost", "Draw"].enumerated() {
            press(app, "event-add-round")
            XCTAssertTrue(element(app, "round-opponent").waitForExistence(timeout: 5))
            // The opponent's field has the keys; Return leaves it and saves nothing.
            app.typeText("Somebody \(number + 1)\n")
            press(app, "round-result-\(result)")
            press(app, "round-note")
            app.typeText("One\nTwo")
            if number == 0 { shot("events-05-round", of: app.sheets.firstMatch) }
            XCTAssertEqual(storedEvents().first.flatMap { $0["rounds"] as? [Any] }?.count, number, "Return saved the round")
            press(app, "round-save")
            XCTAssertTrue(waitUntil { !app.sheets.firstMatch.exists })
            XCTAssertTrue(element(app, "event-round-\(number + 1)").waitForExistence(timeout: 5))
        }
        let rounds = storedEvents().first?["rounds"] as? [[String: Any]] ?? []
        XCTAssertEqual(rounds.map { $0["result"] as? String }, ["won", "lost", "draw"])
        XCTAssertEqual(rounds.map { ($0["opponent"] as? [String: Any])?["name"] as? String }, ["Somebody 1", "Somebody 2", "Somebody 3"])
        XCTAssertEqual(rounds.first?["note"] as? String, "One\nTwo")
        shot("events-06-rounds")

        // Escape is Cancel and drops what was typed.
        press(app, "event-round-1")
        press(app, "round-result-Lost")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(waitUntil { !app.sheets.firstMatch.exists }, "Escape did not cancel")
        press(app, "event-round-1")
        XCTAssertTrue(element(app, "round-result-Won").waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, "round-result-Won").isSelected, "the cancelled change came back")
    }

    /// Typed, and quit in the same moment: nothing has left the field yet.
    func testNotesSurviveAQuit() throws {
        let app = try launchEvents(Self.file)
        openEvent(app)
        notes(app).click()
        app.typeKey(.end, modifierFlags: [])
        app.typeKey(.downArrow, modifierFlags: .command)
        app.typeText("\nMore")
        quit(app)
        app.launch()
        XCTAssertTrue(element(app, "event-row-e1").waitForExistence(timeout: 20))
        openEvent(app)
        XCTAssertEqual(notes(app).value as? String, "Half the room was on Jinx.\nMore")
        XCTAssertTrue(waitUntil { self.storedEvents().first?["notes"] as? String == "Half the room was on Jinx.\nMore" })
    }

    /// In the field Cmd-Z takes back what was typed; after it was left, the change.
    func testUndoInTheNotes() throws {
        let app = try launchEvents(Self.file)
        openEvent(app)
        notes(app).click()
        app.typeKey(.downArrow, modifierFlags: .command)
        app.typeText(" One")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(waitUntil { self.notes(app).value as? String == "Half the room was on Jinx." }, "the typing is still there")
        app.typeText(" Two")
        // The page's empty ground, under the details.
        element(app, "event-page").coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.97)).click()
        XCTAssertTrue(waitUntil { self.storedEvents().first?["notes"] as? String == "Half the room was on Jinx. Two" }, "not saved")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(waitUntil { self.storedEvents().first?["notes"] as? String == "Half the room was on Jinx." }, "the change is still there")
        XCTAssertTrue(waitUntil { self.notes(app).value as? String == "Half the room was on Jinx." })
        // The field's own steps are of a text that is gone: this one must do nothing, and not end the app.
        notes(app).click()
        app.typeKey("z", modifierFlags: .command)
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertEqual(notes(app).value as? String, "Half the room was on Jinx.")
    }

    /// The row at the sidebar's foot, Edit, a matchup and Back, an event, the Settings window, and ↑ ↓ after it.
    func testTheProfile() throws {
        let day = Date(timeIntervalSinceNow: -86400).formatted(.iso8601)
        let app = try launchEvents(#"""
        {"version": 1, "collection": [], "events": [{"id": "e1", "name": "Nexus Night", "date": "\#(day)", "rounds": [
         {"id": "r1", "result": "won", "opponent": {"name": "Somebody"}, "wentFirst": true, "note": "Close."}]}]}
        """#)
        XCTAssertEqual(element(app, "sidebar-profile").label, "Profile")
        press(app, "sidebar-profile")
        XCTAssertTrue(element(app, "profile-settings").waitForExistence(timeout: 10), "no profile")
        XCTAssertFalse(element(app, "inspector-toggle").exists, "the card panel's button is on the profile")
        shot("profile-01")

        press(app, "profile-edit")
        press(app, "profile-edit-name")
        app.typeText("Sam")
        shot("profile-02-edit", of: app.sheets.firstMatch)
        press(app, "profile-edit-search")
        app.typeText("dock\r")
        XCTAssertFalse(waitUntil(timeout: 2) { !app.sheets.firstMatch.exists }, "Return in the search saved")
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(waitUntil { !app.sheets.firstMatch.exists }, "Return did not save")
        XCTAssertTrue(waitUntil { self.element(app, "sidebar-profile").label == "Profile, Sam" })
        XCTAssertEqual(text(element(app, "profile-header-name")), "Sam")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(waitUntil { self.element(app, "sidebar-profile").label == "Profile" }, "the name is still there")

        press(app, "profile-matchup-1")
        XCTAssertTrue(element(app, "matchup-round-1").waitForExistence(timeout: 5))
        shot("profile-03-matchup")
        press(app, "sidebar-wanted")
        XCTAssertTrue(element(app, "wanted-screen").waitForExistence(timeout: 5))
        press(app, "sidebar-profile")
        XCTAssertTrue(element(app, "matchup-round-1").waitForExistence(timeout: 5), "the matchup did not stay open")
        app.toolbars.buttons["Back"].firstMatch.click()
        press(app, "profile-event-e1")
        XCTAssertTrue(element(app, "event-page").waitForExistence(timeout: 10), "the event did not open")

        press(app, "sidebar-profile")
        press(app, "profile-settings")
        XCTAssertTrue(element(app, "settings-games").waitForExistence(timeout: 5), "no Settings window")
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(waitUntil { !self.element(app, "settings-games").exists })

        press(app, "sidebar-profile")
        app.typeKey(.downArrow, modifierFlags: [])
        XCTAssertTrue(element(app, "collection-screen").waitForExistence(timeout: 5), "the arrows do nothing after the row")
    }

    /// An event's page, and the deck as played over it, are open again after a visit to another screen.
    func testTheEventsPagesStayOpen() throws {
        let day = Date(timeIntervalSinceNow: -86400).formatted(.iso8601)
        let app = try launchEvents(#"""
        {"version": 1, "collection": [], "events": [{"id": "e1", "name": "Nexus Night", "date": "\#(day)", "rounds": [],
         "deck": {"id": "d1", "name": "Demo Deck", "format": "standard", "cards":
          [{"cardKey": "dockside lock up", "name": "Dockside Lock-Up", "section": "main", "count": 3}]}}]}
        """#)
        openEvent(app)
        for page in ["event-page", "event-deck-screen"] {
            if page == "event-deck-screen" { press(app, "event-deck") }
            XCTAssertTrue(element(app, page).waitForExistence(timeout: 5), "\(page) did not open")
            for other in ["sidebar-wanted", "sidebar-profile"] {
                press(app, other)
                XCTAssertTrue(waitUntil { !self.element(app, page).exists })
                press(app, "sidebar-events")
                XCTAssertTrue(element(app, page).waitForExistence(timeout: 5), "\(page) did not stay open")
                XCTAssertFalse(waitUntil(timeout: 1) { !self.element(app, page).exists }, "\(page) closed")
            }
        }
        shot("events-pages-kept")
        app.toolbars.buttons["Back"].firstMatch.click()
        XCTAssertTrue(element(app, "event-notes").waitForExistence(timeout: 5), "Back did not show the event")
    }

    /// The profile stays through a game switch; another game has no word about events.
    func testTheProfileOfAnotherGame() throws {
        let app = try launchEvents(Self.file)
        press(app, "sidebar-profile")
        XCTAssertTrue(element(app, "profile-facts").waitForExistence(timeout: 10))
        revealInSidebar(app, "game-picker").click()
        app.menuItems["Yu-Gi-Oh!"].firstMatch.click()
        XCTAssertTrue(waitUntil { self.element(app, "profile-facts").label.hasPrefix("Yu-Gi-Oh!") }, "the profile left with the game")
        XCTAssertFalse(element(app, "profile-no-events").exists)
        XCTAssertTrue(element(app, "profile-settings").exists)
        shot("profile-04-yu-gi-oh")
    }
}

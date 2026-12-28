import XCTest

/// What the tests of the events and of the profile share: a file with events, three legends in the catalog, and the steps to a round.
class EventsPhoneTestCase: PhoneUITestCase {
    static let largestText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    static let kaisa = 721337, legendID = 799101

    // MARK: Files

    /// The fixtures with three legends, and prices that ask for no download.
    func prepareLegends(in root: URL) throws {
        let fixtures = root.appending(path: "fixtures", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: Self.fixturesDirectory, to: fixtures)
        let file = fixtures.appending(path: "products-89.json")
        var products = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        var results = try XCTUnwrap(products["results"] as? [[String: Any]])
        let pattern = try XCTUnwrap(results.first { $0["productId"] as? Int == Self.kaisa })
        let legends = [("Kai'Sa, Daughter of the Void", "Fury;Mind"), ("Viktor, Herald of the Arcane", "Mind;Order"),
                       ("Jinx, Loose Cannon", "Fury;Chaos")]
        for (index, legend) in legends.enumerated() {
            var card = pattern
            card["productId"] = Self.legendID + index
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
        try writePinPrices(in: root)
    }

    static let deckCards = #"""
    [{"cardKey": "kaisa daughter of the void", "name": "Kai'Sa, Daughter of the Void", "section": "legend", "count": 1},
     {"cardKey": "kaisa rebel", "name": "Kai'Sa, Rebel", "section": "champion", "count": 1},
     {"cardKey": "dockside lock up", "name": "Dockside Lock-Up", "section": "main", "count": 3}]
    """#

    /// An instant of the device's day `days` from today, at 15:00, as the file has it.
    static func date(_ days: Int) -> String {
        let start = Calendar.current.date(bySettingHour: 15, minute: 0, second: 0, of: Date())!
        return Calendar.current.date(byAdding: .day, value: days, to: start)!.formatted(.iso8601)
    }

    static func event(_ id: String, _ name: String, days: Int, _ more: String = "", rounds: String = "[]") -> String {
        #"{"id": "\#(id)", "name": "\#(name)", "date": "\#(date(days))", "rounds": \#(rounds)\#(more)}"#
    }

    static let rounds = #"""
    [{"id": "r1", "result": "won", "opponent": {"cardKey": "viktor herald of the arcane", "name": "Viktor, Herald of the Arcane"},
      "wentFirst": true, "note": "Removed my early units, then ran out of cards. Falling Star finished it."},
     {"id": "r2", "result": "lost", "opponent": {"cardKey": "jinx loose cannon", "name": "Jinx, Loose Cannon"}, "wentFirst": false,
      "note": "Too slow on turn 2 and 3. Bring in Smoke Screen next time."},
     {"id": "r3", "result": "won", "opponent": {"name": "Somebody"}, "wentFirst": true}]
    """#

    static func copy(_ id: String = "rb1", _ name: String = "Kai'Sa Burn") -> String {
        #", "deck": {"id": "\#(id)", "name": "\#(name)", "format": "standard", "cards": \#(deckCards)}"#
    }

    /// One upcoming and three played events, one that this build cannot read, and the deck they are played with.
    static var fullFile: String {
        let details = #", "store": "Sample Game Shop", "address": "Musterdorf (Wald), Germany", "format": "Constructed, 1v1, Swiss""#
        let events = [
            event("up", "Radiance Summoner Skirmish II", days: 12, details + #", "fee": "€10", "bestOf": 3, "plannedRounds": 4"# + copy()),
            event("done", "Nexus Night", days: -1, #", "store": "Demo Cards", "format": "Constructed, Swiss", "bestOf": 1, "plannedRounds": 3, "place": 4, "players": 16, "fee": "€7", "linkID": "117", "notes": "Half the room was on Jinx.""# + copy(), rounds: rounds),
            event("mid", "Monday Nexus Night", days: -8, #", "store": "X.Y. Spielesammler", "plannedRounds": 4"# + copy("gone", "Viktor Control"),
                  rounds: #"[{"id": "a", "result": "bye"}, {"id": "b", "result": "draw"}]"#),
            event("old", "Summoner Skirmish", days: -17), #"{"id": "bad", "name": 7}"#,
        ]
        return #"{"version": 1, "collection": [], "decks": [{"id": "rb1", "name": "Kai'Sa Burn", "format": "standard", "active": true, "cards": \#(deckCards)}], "events": [\#(events.joined(separator: ","))]}"#
    }

    func launchEvents(_ json: String?, game: String = "riftbound", screen: String = "events", extra: [String] = []) -> XCUIApplication {
        launch(game: game, extra: ["-screen", screen] + extra, fixtures: { $0.appending(path: "fixtures", directoryHint: .isDirectory) },
               prepare: { root in
                   try self.prepareLegends(in: root)
                   guard let json else { return }
                   let folder = root.appending(path: "user", directoryHint: .isDirectory)
                   try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                   try Data(json.utf8).write(to: folder.appending(path: "\(game).json"))
               })
    }

    func storedEvents() -> [[String: Any]] {
        guard let file = root?.appending(path: "user/riftbound.json"), let data = try? Data(contentsOf: file),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        return object["events"] as? [[String: Any]] ?? []
    }

    // MARK: Steps

    func tapWhenReady(_ element: XCUIElement, _ message: String, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 20), "no \(message)", line: line)
        XCTAssertTrue(waitUntil(timeout: 10) { element.isHittable }, "\(message) is out of reach", line: line)
        element.tap()
    }

    /// Swipes the page up until the element can be pressed.
    func reveal(_ app: XCUIApplication, _ element: XCUIElement, _ message: String, line: UInt = #line) {
        for _ in 0..<12 where !(element.exists && element.isHittable) {
            // Above a sheet's button where the keyboard lifts it.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
        }
        XCTAssertTrue(element.exists && element.isHittable, "\(message) is out of reach", line: line)
    }

    func assertInside(_ element: XCUIElement, _ message: String, line: UInt = #line) {
        let screen = XCUIScreen.main.screenshot().image.size.width, frame = element.frame
        XCTAssertTrue(frame.minX >= 0 && frame.maxX <= screen, "\(message) leaves the screen: \(frame)", line: line)
    }

    func openEvent(_ app: XCUIApplication, _ id: String, line: UInt = #line) {
        tapWhenReady(app.buttons["event-row-\(id)"].firstMatch, "row \(id)", line: line)
        XCTAssertTrue(element(app, "event-page").waitForExistence(timeout: 10), "no page of \(id)", line: line)
    }

    // MARK: Rounds

    /// An event of today without rounds, after one with three opponents met.
    static func roundsFile(bestOf: Int = 3) -> String {
        let met = #"[{"id": "m1", "result": "won", "opponent": {"name": "Somebody"}}, {"id": "m2", "result": "lost", "opponent": {"cardKey": "jinx loose cannon", "name": "Jinx, Loose Cannon"}}, {"id": "m3", "result": "won", "opponent": {"cardKey": "viktor herald of the arcane", "name": "Viktor, Herald of the Arcane"}}]"#
        let events = [event("now", "Nexus Night", days: 0, #", "format": "Constructed, Swiss", "bestOf": \#(bestOf), "plannedRounds": 3"# + copy()),
                      event("then", "Last Week", days: -7, rounds: met)]
        return #"{"version": 1, "collection": [], "events": [\#(events.joined(separator: ","))]}"#
    }

    func storedRounds(_ id: String = "now") -> [[String: Any]] {
        storedEvents().first { $0["id"] as? String == id }?["rounds"] as? [[String: Any]] ?? []
    }

    func addRound(_ app: XCUIApplication, line: UInt = #line) {
        let add = element(app, "event-add-round")
        reveal(app, add, "Add round", line: line)
        add.tap()
        XCTAssertTrue(app.buttons["round-save"].waitForExistence(timeout: 10), "no round's sheet", line: line)
        XCTAssertTrue(waitUntil(timeout: 5) { app.buttons["round-result-Won"].isHittable }, line: line)
    }

    func assertClosed(_ app: XCUIApplication, line: UInt = #line) {
        XCTAssertTrue(waitUntil(timeout: 10) { !app.buttons["round-save"].exists }, "the sheet did not go", line: line)
    }
}

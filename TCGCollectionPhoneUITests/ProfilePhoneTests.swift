import XCTest

/// The profile, a sheet from the picture in the bar.
final class ProfilePhoneTests: EventsPhoneTestCase {
    // MARK: Files

    private static let owned = #"""
    [{"productID": 721334, "finish": "Normal", "count": 3, "condition": "", "name": "Dockside Lock-Up"},
     {"productID": 721337, "finish": "Normal", "count": 1, "condition": "", "name": "Kai'Sa, Rebel"},
     {"productID": 722282, "finish": "Foil", "count": 2, "condition": "", "name": "Calm Rune (R02a)"}]
    """#
    private static let me = #""me": {"name": "Sam", "picture": 721337, "playerID": "Sam#0000"}"#

    /// The events' file with cards of his own and who he is.
    private static func file(me: String = me) -> String {
        fullFile.replacingOccurrences(of: #""collection": []"#, with: #""collection": \#(owned), \#(me)"#)
    }

    private static let yugioh = #"""
    {"version": 1, "collection": [{"productID": 719834, "finish": "1st Edition", "count": 312, "condition": "", "name": "Swiftwind Panther Warrior"}],
     "me": {"playerID": "0000000000"},
     "decks": [{"id": "mix", "name": "Panther Mix", "format": "standard", "active": true, "cards": [
       {"cardKey": "swiftwind panther warrior", "name": "Swiftwind Panther Warrior", "section": "main", "count": 3},
       {"cardKey": "stardust dragon", "name": "Stardust Dragon", "section": "extra", "count": 3}]}]}
    """#

    private func launchProfile(_ json: String?, game: String = "riftbound", extra: [String] = [], yugioh: String = yugioh) -> XCUIApplication {
        launch(game: game, extra: ["-screen", "collection"] + extra, fixtures: { $0.appending(path: "fixtures", directoryHint: .isDirectory) },
               prepare: { root in
                   try self.prepareLegends(in: root)
                   let folder = root.appending(path: "user", directoryHint: .isDirectory)
                   try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                   try Data(yugioh.utf8).write(to: folder.appending(path: "yu-gi-oh.json"))
                   if let json { try Data(json.utf8).write(to: folder.appending(path: "riftbound.json")) }
               })
    }

    private func storedMe(_ game: String = "riftbound") -> [String: Any]? {
        guard let file = root?.appending(path: "user/\(game).json"), let data = try? Data(contentsOf: file) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["me"] as? [String: Any]
    }

    private func matchup(_ app: XCUIApplication, _ number: Int) -> XCUIElement { app.buttons["profile-matchup-\(number)"].firstMatch }

    private func facts(_ app: XCUIApplication) -> String { element(app, "profile-facts").label }

    /// Time for a picture to load or a sheet to come to rest before a shot.
    private func settle(_ seconds: TimeInterval = 1) { _ = waitUntil(timeout: seconds) { false } }

    // MARK: Tests

    func testTheNumbersAfterThreeRounds() {
        let app = launchEvents(Self.roundsFile())
        openEvent(app, "now")
        for (met, result) in [(1, "Won"), (2, "Lost")] {
            addRound(app)
            XCTAssertTrue(waitUntil(timeout: 10) { app.buttons["round-met-\(met)"].exists })
            app.buttons["round-met-\(met)"].tap()
            app.buttons["round-result-\(result)"].tap()
            app.buttons["round-save"].tap()
            assertClosed(app)
        }
        addRound(app)
        app.buttons["round-bye"].tap()
        app.buttons["round-save"].tap()
        assertClosed(app)
        goBack(app)

        openProfile(app)
        // With the week before: a bye is a win here and in no matchup.
        XCTAssertTrue(waitUntil(timeout: 10) { self.facts(app) == "4–2–0 record, 2 events" }, facts(app))
        XCTAssertTrue(waitUntil(timeout: 20) { self.matchup(app, 3).exists }, "no matchups")
        let rows = [1, 2, 3].map { matchup(app, $0).label }
        // The first two met swap places with the last round against them; the list is by rounds, then by name.
        XCTAssertEqual(rows.filter { $0.contains("2–0–0, won, won") || $0.contains("0–2–0, lost, lost") || $0.contains("1–1–0") }.count, 2, "\(rows)")
        XCTAssertEqual(element(app, "profile-header-name").label, "Profile")
    }

    func testTheProfileAndAMatchup() throws {
        let app = launchProfile(Self.file())
        openProfile(app)
        XCTAssertTrue(waitUntil(timeout: 20) { self.matchup(app, 3).exists }, "no matchups")
        XCTAssertEqual(facts(app), "3–1–1 record, 3 events, best 4th of 16")
        XCTAssertEqual(element(app, "profile-header-name").label, "Sam")
        settle(2)
        shot("402-profile-1-riftbound")
        XCTAssertTrue(app.buttons["profile-next"].label.contains("Radiance Summoner Skirmish II"), app.buttons["profile-next"].label)
        XCTAssertEqual([1, 2, 3].map { matchup(app, $0).label },
                       ["Jinx, 0–1–0, lost", "Somebody, 1–0–0, won", "Viktor, 1–0–0, won"])

        // One deck's rounds: the deleted deck met nobody.
        app.buttons["profile-matchups-deck"].tap()
        tapWhenReady(app.buttons["Viktor Control"].firstMatch, "the deck in the menu")
        XCTAssertTrue(waitUntil(timeout: 5) { !self.matchup(app, 1).exists }, "rounds of another deck")
        app.buttons["profile-matchups-deck"].tap()
        tapWhenReady(app.buttons["Kai'Sa Burn"].firstMatch, "the deck in the menu")
        XCTAssertTrue(matchup(app, 3).waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["profile-matchups-deck"].value as? String, "Kai'Sa Burn")

        matchup(app, 1).tap()
        let round = element(app, "matchup-round-1")
        XCTAssertTrue(round.waitForExistence(timeout: 10), "no rounds against Jinx")
        for part in ["Nexus Night", "Lost", "Kai'Sa Burn, went second", "Bring in Smoke Screen next time."] {
            XCTAssertTrue(round.label.contains(part), "no \(part): \(round.label)")
        }
        XCTAssertEqual(element(app, "matchup-facts").label, "0–1–0 record, first 0–0–0, second 0–1–0")
        settle()
        shot("402-matchup")
        goBack(app)

        // The foot: a deleted deck opens nothing, the ID is copied, the status.
        let gone = element(app, "profile-deck-gone")
        reveal(app, gone, "the deleted deck")
        XCTAssertFalse(app.buttons["profile-deck-gone"].exists, "a deleted deck is a button")
        XCTAssertEqual(app.buttons["profile-deck-rb1"].label, "Kai'Sa Burn, 1 event, 2–1–0")
        let status = element(app, "status-line")
        reveal(app, status, "the status line")
        settle(2)
        shot("402-profile-2-riftbound-foot")
        XCTAssertEqual(text(element(app, "profile-player-id")), "Sam#0000")
        let copy = app.buttons["profile-copy-id"]
        XCTAssertGreaterThanOrEqual(min(copy.frame.width, copy.frame.height), 43.9)
        copy.tap()
        XCTAssertTrue(waitUntil(timeout: 2) { copy.label == "Copied" }, copy.label)
        XCTAssertTrue(waitUntil(timeout: 5) { copy.label != "Copied" }, "it says Copied for ever")

        // A deck and an event open in the Decks tab.
        tapWhenReady(app.buttons["profile-deck-rb1"], "the deck")
        XCTAssertTrue(element(app, "deck-screen").waitForExistence(timeout: 10), "no deck page")
        XCTAssertFalse(app.buttons["profile-close"].exists)
        tapWhenReady(app.buttons["deck-list-back"], "back")
        openProfile(app)
        tapWhenReady(app.buttons["profile-next"], "the next event")
        XCTAssertTrue(element(app, "event-page").waitForExistence(timeout: 10), "no event page")
        XCTAssertEqual(element(app, "event-header-name").label, "Radiance Summoner Skirmish II")
        XCTAssertFalse(app.buttons["profile-close"].exists)
    }

    func testEditTheNameAndUndo() throws {
        let app = launchProfile(Self.file())
        openProfile(app)
        tapWhenReady(app.buttons["profile-edit"], "Edit")
        let name = app.textFields["profile-edit-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10), "no form")
        XCTAssertTrue(app.buttons["profile-edit-card-721337"].waitForExistence(timeout: 20), "none of his cards")
        XCTAssertTrue(app.buttons["profile-edit-card-721337"].isSelected)
        settle(2)
        shot("402-edit")
        name.tap()
        name.typeText(" the Second of a Very Long Line")
        XCTAssertEqual((name.value as? String)?.count, 30, "\(name.value ?? "")")

        // Another device's ID: what is typed stays, and only that is written.
        try changeUserFile(game: "riftbound", json: Self.file(me: Self.me.replacingOccurrences(of: "Sam#0000", with: "Sam#1111")))
        settle(3)
        XCTAssertEqual((name.value as? String)?.count, 30, "a reload took what was typed: \(name.value ?? "")")
        let search = app.textFields["profile-edit-search"]
        reveal(app, search, "the search")
        search.tap()
        search.typeText("dock\n")
        XCTAssertTrue(waitUntil(timeout: 5) { !app.buttons["profile-edit-card-721337"].exists }, "the search finds everything")
        reveal(app, app.buttons["profile-edit-card-721334"], "Dockside Lock-Up")
        app.buttons["profile-edit-card-721334"].tap()
        app.buttons["event-sheet-save"].tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !name.exists }, "the form did not close")
        let new = "Sam the Second of a Very Long "
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedMe()?["picture"] as? Int == 721334 }, "\(storedMe() ?? [:])")
        XCTAssertEqual(storedMe()?["name"] as? String, new.trimmingCharacters(in: .whitespaces))
        XCTAssertEqual(storedMe()?["playerID"] as? String, "Sam#1111", "the old ID was written back")

        closeProfile(app)
        let undo = app.buttons["change-message-undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "no Undo")
        settle(1.2)
        undo.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedMe()?["name"] as? String == "Sam" }, "\(storedMe() ?? [:])")
        XCTAssertEqual(storedMe()?["picture"] as? Int, 721337)
        openProfile(app)
        XCTAssertEqual(element(app, "profile-header-name").label, "Sam")
        // "No picture", then nothing changed.
        tapWhenReady(app.buttons["profile-edit"], "Edit")
        tapWhenReady(app.buttons["profile-edit-no-picture"], "No picture")
        app.buttons["event-sheet-save"].tap()
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedMe().map { $0["picture"] == nil } ?? false }, "\(storedMe() ?? [:])")
    }

    func testEveryGameHasItsProfile() { checkGames([], name: "402") }

    func testEveryGameOnANarrowerIPhone() { checkGames(["-phoneWidth", "375"], name: "375") }

    private func checkGames(_ extra: [String], name width: String) {
        let app = launchProfile(Self.file(), extra: extra)
        openProfile(app)
        closeProfile(app)
        for (game, name) in [("yu-gi-oh", "Yu-Gi-Oh!"), ("magic-the-gathering", "Magic: The Gathering"), ("cyberpunk", "Cyberpunk TCG")] {
            tapWhenReady(element(app, "game-menu"), "the game menu")
            tapWhenReady(app.buttons["game-menu-\(game)"].firstMatch, name)
            openProfile(app)
            // The name goes with him, the picture and the ID are the game's own.
            XCTAssertEqual(element(app, "profile-header-name").label, "Sam", game)
            XCTAssertTrue(waitUntil(timeout: 5) { self.facts(app).hasPrefix(name) }, facts(app))
            for id in ["profile-no-events", "profile-next", "profile-matchup-1", "profile-new-event"] { XCTAssertFalse(element(app, id).exists, "\(id) in \(game)") }
            if game == "yu-gi-oh" {
                XCTAssertEqual(facts(app), "Yu-Gi-Oh!, 312 cards, 1 deck")
                XCTAssertTrue(waitUntil(timeout: 20) { app.buttons["profile-deck-mix"].label == "Panther Mix, 6 cards, 3 missing" }, app.buttons["profile-deck-mix"].label)
                XCTAssertEqual(text(element(app, "profile-player-id")), "0000000000")
            }
            settle(2)
            shot("\(width)-profile-\(game)")
            closeProfile(app)
        }
    }

    /// Its file is a newer build's: no number of it is known.
    func testALockedGame() {
        let app = launchProfile(Self.file(), game: "yu-gi-oh", yugioh: #"{"version": 99}"#)
        openProfile(app)
        XCTAssertTrue(waitUntil(timeout: 10) { self.facts(app) == "Yu-Gi-Oh!" }, facts(app))
        let note = element(app, "profile-locked")
        XCTAssertTrue(note.exists && text(note).contains("newer version"), "no reason")
        settle()
        shot("402-profile-locked")
    }

    /// From an event to its deck, another tab, and a deck from the profile: back is the decks.
    func testADeckOfTheProfileGoesBackToTheDecks() {
        let app = launchEvents(Self.fullFile)
        openEvent(app, "up")
        tapWhenReady(app.buttons["event-deck"], "the event's deck")
        XCTAssertTrue(app.buttons["deck-list-back"].waitForExistence(timeout: 10), "no deck page")
        XCTAssertEqual(app.buttons["deck-list-back"].label, "Events")
        app.tabBars.buttons["Collection"].tap()
        openProfile(app)
        let deck = app.buttons["profile-deck-rb1"]
        reveal(app, deck, "the deck")
        deck.tap()
        XCTAssertTrue(app.buttons["deck-list-back"].waitForExistence(timeout: 10), "no deck page")
        XCTAssertEqual(app.buttons["deck-list-back"].label, "Decks")
        app.buttons["deck-list-back"].tap()
        XCTAssertTrue(element(app, "decks-screen").waitForExistence(timeout: 10), "not the deck list")
    }

    /// A swipe closes Edit only while nothing is typed.
    func testASwipeKeepsWhatIsTyped() {
        let app = launchProfile(Self.file())
        openProfile(app)
        tapWhenReady(app.buttons["profile-edit"], "Edit")
        let name = app.textFields["profile-edit-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10), "no form")
        XCTAssertTrue(app.buttons["profile-edit-card-721337"].waitForExistence(timeout: 20), "none of his cards")
        name.tap()
        name.typeText("uel")
        swipeAway(app)
        XCTAssertFalse(waitUntil(timeout: 2) { !name.exists }, "the swipe took what was typed")
        XCTAssertEqual(name.value as? String, "Samuel")
        // Cleared, another game's name would show, not the old one.
        name.tap()
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6))
        XCTAssertNotEqual(name.value as? String, "Sam", "its own old name as the hint")
        name.typeText("Sam")
        swipeAway(app)
        XCTAssertTrue(waitUntil(timeout: 5) { !name.exists }, "nothing is changed, but the swipe does not close it")
    }

    private func swipeAway(_ app: XCUIApplication) {
        let title = app.staticTexts["Edit profile"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        title.press(forDuration: 0.05, thenDragTo: title.withOffset(CGVector(dx: 0, dy: 600)), withVelocity: .fast, thenHoldForDuration: 0)
    }

    /// The bar's picture: the card he chose in Riftbound, a person in Yu-Gi-Oh!.
    func testThePictureInTheBar() { checkBar([], name: "402") }

    func testThePictureInTheBarOfANarrowerIPhone() { checkBar(["-phoneWidth", "375"], name: "375") }

    private func checkBar(_ extra: [String], name: String) {
        let app = launchProfile(Self.file(), extra: extra)
        let button = app.buttons["profile-button"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 20), "no profile")
        for game in ["riftbound", "yu-gi-oh"] {
            if game != "riftbound" {
                tapWhenReady(element(app, "game-menu"), "the game menu")
                tapWhenReady(app.buttons["game-menu-\(game)"].firstMatch, game)
            }
            settle(3)
            XCTAssertGreaterThanOrEqual(min(button.frame.width, button.frame.height), 43.9)
            XCTAssertEqual(button.label, "Profile")
            assertInside(button, "the profile's picture")
            shot("\(name)-bar-\(game)")
        }
    }

    func testAnEmptyProfileOnANarrowerIPhone() {
        let app = launchProfile(nil, extra: ["-phoneWidth", "375"])
        openProfile(app)
        for id in ["profile-new-event", "profile-add-me", "profile-settings-catalog"] { assertInside(app.buttons[id], id) }
        settle(2)
        shot("375-profile-empty")
    }

    func testAProfileWithoutEvents() {
        let app = launchProfile(nil)
        openProfile(app)
        XCTAssertEqual(element(app, "profile-header-name").label, "Profile")
        XCTAssertTrue(text(element(app, "profile-no-events")).hasPrefix("No events yet."))
        XCTAssertTrue(app.buttons["profile-settings-games"].exists, "no Settings")
        settle(2)
        shot("402-profile-empty")
        tapWhenReady(app.buttons["profile-add-me"], "Add name and ID")
        XCTAssertTrue(app.textFields["profile-edit-name"].waitForExistence(timeout: 10), "no form")
        app.textFields["profile-edit-name"].tap()
        app.textFields["profile-edit-name"].typeText("Sam")
        shot("402-edit-keyboard")
        // Cancel leaves nothing.
        app.buttons["event-sheet-cancel"].tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !app.textFields["profile-edit-name"].exists })
        XCTAssertNil(storedMe())
        tapWhenReady(app.buttons["profile-new-event"], "New event…")
        XCTAssertTrue(element(app, "event-form").waitForExistence(timeout: 10), "no form of an event")
        XCTAssertFalse(app.buttons["profile-close"].exists, "the profile stays under the form")
    }

    func testTheSettingsPages() { checkPages([], name: "402") }

    func testANarrowerIPhone() { checkScreens(["-phoneWidth", "375"], name: "375") }

    func testTheLargestText() { checkScreens(Self.largestText, name: "largest") }

    private func checkPages(_ extra: [String], name: String) {
        let app = launchProfile(Self.file(), extra: extra)
        openProfile(app)
        checkPages(app, name: name)
    }

    private func checkPages(_ app: XCUIApplication, name: String) {
        for page in ["games", "folder", "catalog"] {
            openSettingsPage(app, page)
            settle()
            shot("\(name)-settings-\(page)")
            goBack(app)
        }
    }

    private func checkScreens(_ extra: [String], name: String) {
        let app = launchProfile(Self.file(), extra: extra)
        openProfile(app)
        XCTAssertTrue(waitUntil(timeout: 20) { app.buttons["profile-next"].exists }, "no next event")
        settle(2)
        shot("\(name)-profile-1")
        for id in ["profile-close", "profile-edit"] { assertInside(app.buttons[id], id) }
        for id in ["profile-next", "profile-matchups-deck", "profile-matchup-1", "profile-deck-rb1", "profile-copy-id", "profile-settings-catalog"] {
            let part = app.buttons[id].firstMatch
            reveal(app, part, id)
            assertInside(part, id)
            XCTAssertGreaterThanOrEqual(part.frame.height, 43.9, id)
            if id == "profile-matchup-1" || id == "profile-copy-id" { shot("\(name)-profile-at-\(id)") }
        }
        let status = element(app, "status-line")
        reveal(app, status, "the status line")
        shot("\(name)-profile-foot")
        checkPages(app, name: name)
        app.buttons["profile-edit"].tap()
        XCTAssertTrue(app.textFields["profile-edit-name"].waitForExistence(timeout: 10), "no form")
        settle(2)
        shot("\(name)-edit")
        for id in ["event-sheet-cancel", "event-sheet-save"] { assertInside(app.buttons[id], id) }
        let card = app.buttons["profile-edit-card-721337"].firstMatch
        for _ in 0..<12 where !(card.exists && card.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(card.isHittable, "his cards are out of reach")
        assertInside(card, "a card")
        shot("\(name)-edit-cards")
        app.buttons["event-sheet-cancel"].tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !card.exists })
        for _ in 0..<12 where !(app.buttons["profile-matchup-1"].exists && app.buttons["profile-matchup-1"].isHittable) { app.swipeDown() }
        tapWhenReady(matchup(app, 1), "a matchup")
        XCTAssertTrue(element(app, "matchup-round-1").waitForExistence(timeout: 10), "no rounds")
        settle()
        shot("\(name)-matchup")
        assertInside(element(app, "matchup-round-1"), "a round")
    }
}

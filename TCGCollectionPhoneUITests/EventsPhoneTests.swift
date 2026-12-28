import XCTest

/// The events of Riftbound in the Decks tab, entered by hand.
final class EventsPhoneTests: EventsPhoneTestCase {
    // MARK: Tests

    func testAddAnEventByHand() throws {
        let app = launchEvents(#"{"version": 1, "collection": [], "decks": [{"id": "rb1", "name": "Kai'Sa Burn", "format": "standard", "active": true, "cards": \#(Self.deckCards)}]}"#)
        XCTAssertTrue(element(app, "events-empty").waitForExistence(timeout: 20), "no sentence for no events")
        shot("events-02-empty")

        // Untouched, a swipe closes the form; with a name typed it does not.
        tapWhenReady(app.buttons["events-empty-new"], "New event…")
        XCTAssertTrue(element(app, "event-form").waitForExistence(timeout: 10), "no form")
        let add = app.buttons["event-form-add"]
        XCTAssertFalse(add.isEnabled, "an event without a name can be added")
        let name = app.textFields["event-form-name"]
        tapWhenReady(name, "Name")
        name.typeText("Kept")
        XCTAssertTrue(waitUntil(timeout: 5) { add.isEnabled })
        swipeAway(app, "New event")
        XCTAssertFalse(waitUntil(timeout: 3) { !self.element(app, "event-form").exists }, "the swipe threw the name away")
        XCTAssertEqual(name.value as? String, "Kept")
        tapWhenReady(name, "Name")
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4))
        XCTAssertTrue(waitUntil(timeout: 5) { !add.isEnabled })
        swipeAway(app, "New event")
        XCTAssertTrue(waitUntil(timeout: 10) { !self.element(app, "event-form").exists }, "the untouched form did not go")
        XCTAssertTrue(storedEvents().isEmpty, "the form was saved")

        tapWhenReady(app.buttons["events-new"], "+")
        tapWhenReady(name, "Name")
        name.typeText("Nexus Night")
        app.textFields["event-form-store"].tap()
        app.textFields["event-form-store"].typeText("Demo Cards")
        app.textFields["event-form-format"].tap()
        app.textFields["event-form-format"].typeText("Constructed, 1v1, Swiss")
        shot("events-03-form-keyboard")
        app.buttons["event-form-date"].tap()
        XCTAssertTrue(element(app, "event-form-date-picker").waitForExistence(timeout: 5), "no date picker")
        shot("events-03-form-date")
        app.buttons["event-form-date"].tap()
        app.buttons["event-form-time"].tap()
        XCTAssertTrue(element(app, "event-form-time-picker").waitForExistence(timeout: 5), "no time picker")
        shot("events-03-form-time")
        app.buttons["event-form-time"].tap()
        let bestOf = app.buttons["event-form-bestof"]
        reveal(app, bestOf, "Best of")
        bestOf.tap()
        tapWhenReady(app.buttons["3"].firstMatch, "3")
        let rounds = app.textFields["event-form-rounds"]
        reveal(app, rounds, "Rounds")
        rounds.tap()
        rounds.typeText("21")
        XCTAssertTrue(waitUntil(timeout: 5) { rounds.value as? String == "2" }, "the field shows \(rounds.value ?? "")")
        rounds.typeText(XCUIKeyboardKey.delete.rawValue + "4")
        let deck = app.buttons["event-form-deck"]
        reveal(app, deck, "Deck")
        deck.tap()
        tapWhenReady(app.buttons["Kai'Sa Burn"].firstMatch, "the deck")
        XCTAssertTrue(waitUntil(timeout: 5) { deck.value as? String == "Kai'Sa Burn" })
        shot("events-03-form")
        tapWhenReady(add, "Add event")

        XCTAssertTrue(element(app, "event-page").waitForExistence(timeout: 10), "the new event's page did not open")
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedEvents().count == 1 }, "the event is not in the file")
        let event = try XCTUnwrap(storedEvents().first)
        XCTAssertEqual(event["name"] as? String, "Nexus Night")
        XCTAssertEqual(event["store"] as? String, "Demo Cards")
        XCTAssertEqual(event["bestOf"] as? Int, 3)
        XCTAssertEqual(event["plannedRounds"] as? Int, 4)
        XCTAssertEqual((event["deck"] as? [String: Any])?["id"] as? String, "rb1")
        shot("events-04-new-page")
    }

    /// Pulls the sheet with this title down to the screen's foot.
    private func swipeAway(_ app: XCUIApplication, _ title: String) {
        app.staticTexts[title].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
    }

    /// "Cancel" or "Add event", then the next sheet before the last one is gone: it is a new one, and it works.
    func testTheNextSheetAtOnceWorks() throws {
        let app = launchEvents(Self.deckFile)
        let new = app.buttons["events-new"], name = app.textFields["event-form-name"], cancel = app.buttons["event-sheet-cancel"]
        XCTAssertTrue(new.waitForExistence(timeout: 20), "no +")
        // Places, not elements: a tap on an element waits until it can be reached.
        let plus = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: new.frame.midX, dy: new.frame.midY))
        new.tap()
        XCTAssertTrue(cancel.waitForExistence(timeout: 10) && waitUntil(timeout: 5) { cancel.isHittable })
        for _ in 0..<3 {
            cancel.tap()
            plus.tap()
            if !name.waitForExistence(timeout: 3) { tapWhenReady(new, "+") }
            XCTAssertTrue(waitUntil(timeout: 5) { cancel.isHittable })
        }
        tapWhenReady(name, "Name")
        name.typeText("At once")
        let add = app.buttons["event-form-add"]
        XCTAssertTrue(waitUntil(timeout: 5) { add.isEnabled }, "the form is dead")
        add.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedEvents().first?["name"] as? String == "At once" }, "not added")

        let addRound = element(app, "event-add-round"), save = app.buttons["round-save"]
        reveal(app, addRound, "Add round")
        let round = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: addRound.frame.midX, dy: addRound.frame.midY))
        addRound.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { cancel.exists && cancel.isHittable })
        cancel.tap()
        round.tap()
        if !save.waitForExistence(timeout: 3) { tapWhenReady(addRound, "Add round") }
        tapWhenReady(app.buttons["round-result-Won"], "Won")
        XCTAssertTrue(waitUntil(timeout: 5) { save.isEnabled }, "the round's sheet is dead")
        save.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { (self.storedEvents().first?["rounds"] as? [Any])?.count == 1 }, "no round")
    }

    func testTheListAndThePages() throws {
        let app = launchEvents(Self.fullFile)
        XCTAssertTrue(app.buttons["event-row-up"].firstMatch.waitForExistence(timeout: 20), "no events")
        XCTAssertTrue(app.buttons["event-row-done"].firstMatch.label.contains("2–1–0, 4th of 16"), app.buttons["event-row-done"].firstMatch.label)
        XCTAssertTrue(app.buttons["event-row-mid"].firstMatch.label.contains("1–0–1"))
        XCTAssertEqual(text(element(app, "events-unreadable")), "1 event cannot be read.")
        shot("events-01-list")

        openEvent(app, "up")
        XCTAssertTrue(waitUntil(timeout: 20) { app.buttons["event-deck"].label.contains("missing") }, app.buttons["event-deck"].label)
        shot("events-04-upcoming")
        // The event follows its deck, so the deck itself opens, and its back button returns here.
        app.buttons["event-deck"].tap()
        XCTAssertTrue(element(app, "deck-screen").waitForExistence(timeout: 10), "no deck page")
        tapWhenReady(app.buttons["deck-list-back"], "the way back")
        XCTAssertTrue(element(app, "event-page").waitForExistence(timeout: 10), "not back on the event")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        openEvent(app, "done")
        XCTAssertTrue(waitUntil(timeout: 20) { app.buttons["event-round-1"].label.contains("Viktor, went first") }, app.buttons["event-round-1"].label)
        XCTAssertEqual(text(element(app, "event-record")), "2–1–0")
        shot("events-06-played")
        app.buttons["event-deck"].tap()
        XCTAssertTrue(element(app, "event-deck-day").waitForExistence(timeout: 10), "no deck as played")
        XCTAssertTrue(waitUntil(timeout: 10) { self.element(app, "event-deck-card-dockside lock up-main").exists }, "no cards")
        shot("events-08-deck")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // The place.
        tapWhenReady(app.buttons["event-place"], "the place")
        let players = app.textFields["event-place-players"]
        tapWhenReady(players, "of")
        players.typeText(XCUIKeyboardKey.delete.rawValue + XCUIKeyboardKey.delete.rawValue + "3")
        XCTAssertTrue(waitUntil(timeout: 5) { !app.buttons["event-place-save"].isEnabled }, "the 4th of 3 can be saved")
        shot("events-09-place")
        swipeAway(app, "Place")
        XCTAssertFalse(waitUntil(timeout: 3) { !players.exists }, "the swipe threw the number away")
        tapWhenReady(players, "of")                              // the drag took the keys away
        players.typeText(XCUIKeyboardKey.delete.rawValue + "30")
        tapWhenReady(app.buttons["event-place-save"], "Save")
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedEvents().contains { $0["players"] as? Int == 30 } }, "the place is not in the file")

        // "…".
        tapWhenReady(app.buttons["event-more"], "…")
        XCTAssertTrue(app.buttons["event-web"].waitForExistence(timeout: 5), "no web page")
        shot("events-10-menu")
        app.buttons["event-change-deck"].tap()
        XCTAssertTrue(app.buttons["event-deck-choice-none"].waitForExistence(timeout: 10), "no decks to choose from")
        shot("events-11-change-deck")
        app.buttons["event-deck-choice-none"].tap()
        XCTAssertTrue(waitUntil(timeout: 10) { app.buttons["event-deck"].label.contains("Choose a deck") })
        shot("events-12-no-deck")
        tapWhenReady(app.buttons["event-more"], "…")
        tapWhenReady(app.buttons["event-edit"], "Edit…")
        XCTAssertTrue(element(app, "event-form").waitForExistence(timeout: 10), "no form")
        XCTAssertEqual(app.buttons["event-form-add"].label, "Save")
        shot("events-13-edit")
        app.buttons["event-sheet-cancel"].tap()
    }

    /// Typed and never left: the app ends, and the notes are there at the next launch.
    func testNotesSurviveARelaunch() throws {
        let app = launchEvents(Self.fullFile)
        openEvent(app, "done")
        let notes = element(app, "event-notes")
        reveal(app, notes, "Notes")
        notes.tap()
        XCTAssertTrue(app.buttons["event-notes-done"].waitForExistence(timeout: 5), "the field has no way out")
        notes.typeText("First. ")
        app.buttons["event-notes-done"].tap()
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedEvents().contains { ($0["notes"] as? String ?? "").contains("First.") } })
        let saved = notes.value as? String
        notes.tap()
        notes.typeText(" Bring more answers.")
        shot("events-14-notes")
        // Undo takes the typing back, in the field too, and nothing more.
        app.buttons["event-undo"].tap()
        XCTAssertTrue(waitUntil(timeout: 10) { notes.value as? String == saved }, "\(notes.value ?? "")")
        notes.typeText(" Bring more answers.")
        app.terminate()
        app.launch()
        openEvent(app, "done")
        reveal(app, notes, "Notes")
        XCTAssertTrue((notes.value as? String ?? "").contains("Bring more answers."), "\(notes.value ?? "")")
        XCTAssertTrue(waitUntil(timeout: 10) {
            self.storedEvents().contains { ($0["notes"] as? String ?? "").contains("Bring more answers.") }
        }, "the notes are not in the file")
    }

    // MARK: Rounds

    private func swipeSheetDown(_ app: XCUIApplication, title: String) {
        app.staticTexts[title].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
    }

    func testThreeRounds() throws {
        let app = launchEvents(Self.roundsFile())
        openEvent(app, "now")
        addRound(app)
        XCTAssertTrue(app.staticTexts["Round 1"].exists)
        XCTAssertFalse(app.buttons["round-save"].isEnabled, "a round without a result can be saved")
        XCTAssertTrue(waitUntil(timeout: 10) { app.buttons["round-met-1"].label == "Viktor" }, app.buttons["round-met-1"].label)
        XCTAssertEqual(app.buttons["round-met-3"].label, "Somebody")
        shot("rounds-01-empty")
        // Three taps: an opponent met before, the result, Save.
        app.buttons["round-met-1"].tap()
        app.buttons["round-result-Won"].tap()
        app.buttons["round-save"].tap()
        assertClosed(app)
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedRounds().count == 1 }, "round 1 is not in the file")
        XCTAssertEqual((storedRounds()[0]["opponent"] as? [String: Any])?["cardKey"] as? String, "viktor herald of the arcane")

        addRound(app)
        XCTAssertTrue(app.staticTexts["Round 2"].exists)
        XCTAssertFalse(app.buttons["round-save"].isEnabled, "the last result is still chosen")
        let opponent = app.textFields["round-opponent"]
        opponent.tap()
        opponent.typeText("jin")
        let found = app.buttons["round-found-jinx loose cannon"]
        XCTAssertTrue(found.waitForExistence(timeout: 5), "Jinx is not found")
        shot("rounds-02-search")
        found.tap()
        XCTAssertEqual(opponent.value as? String, "Jinx, Loose Cannon")
        tapWhenReady(app.buttons["round-result-Lost"], "Lost")
        app.buttons["round-games-1–2"].tap()
        app.buttons["round-went-Second"].tap()
        let note = element(app, "round-note")
        reveal(app, note, "Note")
        note.tap()
        note.typeText("Lost both early battlefields\n")
        note.typeText("and never came back.")
        XCTAssertTrue(app.buttons["round-save"].isHittable, "Save round is out of reach under the keyboard")
        _ = waitUntil(timeout: 0.6) { false }
        shot("rounds-03-filled")
        app.staticTexts["Round 2"].firstMatch.tap()
        app.buttons["round-save"].tap()
        assertClosed(app)
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedRounds().count == 2 }, "round 2 is not in the file")
        let lost = storedRounds()[1]
        XCTAssertEqual(lost["gamesWon"] as? Int, 1)
        XCTAssertEqual(lost["gamesLost"] as? Int, 2)
        XCTAssertEqual(lost["wentFirst"] as? Bool, false)
        XCTAssertEqual(lost["note"] as? String, "Lost both early battlefields\nand never came back.", "Return saved the round")

        addRound(app)
        app.buttons["round-result-Draw"].tap()
        app.buttons["round-save"].tap()
        assertClosed(app)
        XCTAssertTrue(waitUntil(timeout: 10) { self.text(self.element(app, "event-record")) == "1–1–1" }, text(element(app, "event-record")))
        shot("rounds-04-page")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        _ = waitUntil(timeout: 2) { false }
        shot("rounds-09-list")
        XCTAssertTrue(waitUntil(timeout: 10) { app.buttons["event-row-now"].firstMatch.label.contains("1–1–1") }, app.buttons["event-row-now"].firstMatch.label)
    }

    /// Swiped away half filled, then the app ends: "Add round" has it again, until "Cancel".
    func testAHalfFilledRoundIsKept() throws {
        let app = launchEvents(Self.roundsFile())
        openEvent(app, "now")
        addRound(app)
        let opponent = app.textFields["round-opponent"]
        opponent.tap()
        opponent.typeText("A stranger from the next table with a deck I do not know\n")
        XCTAssertEqual(opponent.value as? String, "A stranger from the next table with a deck I do not know", "fast typing lost letters")
        tapWhenReady(app.buttons["round-result-Lost"], "Lost")
        swipeSheetDown(app, title: "Round 1")
        assertClosed(app)
        XCTAssertTrue(storedRounds().isEmpty, "the round was saved")
        app.terminate()
        app.launch()
        openEvent(app, "now")
        addRound(app)
        XCTAssertEqual(opponent.value as? String, "A stranger from the next table with a deck I do not know")
        XCTAssertTrue(app.buttons["round-result-Lost"].isSelected)
        shot("rounds-05-kept")
        app.buttons["event-sheet-cancel"].tap()
        assertClosed(app)
        addRound(app)
        XCTAssertFalse((opponent.value as? String ?? "").contains("A stranger"))
        XCTAssertFalse(app.buttons["round-save"].isEnabled)
    }

    func testChangeUndoAndDeleteARound() throws {
        let app = launchEvents(Self.roundsFile(bestOf: 1))
        openEvent(app, "now")
        addRound(app)
        app.buttons["round-result-Won"].tap()
        XCTAssertFalse(app.buttons["round-games-2–0"].exists, "a best of 1 has games")
        app.buttons["round-save"].tap()
        assertClosed(app)
        let undo = app.buttons["change-message-undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "no Undo")
        // The message takes no press right after the change.
        _ = waitUntil(timeout: 1.2) { false }
        undo.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !app.buttons["event-round-1"].exists && self.storedRounds().isEmpty }, "the round is still there")

        addRound(app)
        app.buttons["round-bye"].tap()
        XCTAssertFalse(app.textFields["round-opponent"].exists, "a bye has an opponent")
        _ = waitUntil(timeout: 0.6) { false }
        shot("rounds-06-bye")
        app.buttons["round-save"].tap()
        assertClosed(app)
        let row = app.buttons["event-round-1"]
        XCTAssertTrue(waitUntil(timeout: 10) { row.exists && self.storedRounds().first?["result"] as? String == "bye" })
        reveal(app, row, "round 1")
        row.tap()
        tapWhenReady(app.buttons["round-result-Draw"], "Draw")
        app.buttons["round-met-3"].tap()
        _ = waitUntil(timeout: 0.6) { false }
        shot("rounds-07-edit")
        app.buttons["round-save"].tap()
        assertClosed(app)
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedRounds().first?["result"] as? String == "draw" })
        XCTAssertEqual(storedRounds().count, 1)
        XCTAssertEqual((storedRounds()[0]["opponent"] as? [String: Any])?["name"] as? String, "Somebody")
        reveal(app, row, "round 1")
        row.tap()
        XCTAssertTrue(app.buttons["round-save"].waitForExistence(timeout: 10))
        let delete = app.buttons["round-delete"]
        reveal(app, delete, "Delete round")
        delete.tap()
        assertClosed(app)
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedRounds().isEmpty && !row.exists }, "not deleted")
    }

    /// The event goes away on another device while its round is typed: the sheet says it and keeps everything.
    func testARoundOfARemovedEvent() throws {
        let app = launchEvents(Self.roundsFile())
        openEvent(app, "now")
        addRound(app)
        app.buttons["round-result-Won"].tap()
        try changeUserFile(game: "riftbound", json: #"{"version": 1, "collection": []}"#)
        XCTAssertTrue(element(app, "round-locked").waitForExistence(timeout: 15), "the sheet does not say that the event is gone")
        XCTAssertFalse(app.buttons["round-save"].isEnabled)
        XCTAssertTrue(app.buttons["round-result-Won"].isSelected)
        shot("rounds-08-gone")
    }

    func testARoundAtTheLargestText() throws { try checkRound(Self.largestText, name: "largest") }

    func testARoundOverTheKeyboard() throws { try checkRound([], name: "402") }

    func testARoundOnANarrowerIPhone() throws { try checkRound(["-phoneWidth", "375"], name: "375") }

    private func checkRound(_ extra: [String], name: String) throws {
        let app = launchEvents(Self.roundsFile(), extra: extra)
        openEvent(app, "now")
        let add = element(app, "event-add-round"), save = app.buttons["round-save"]
        reveal(app, add, "Add round")
        add.tap()
        XCTAssertTrue(save.waitForExistence(timeout: 10), "no round's sheet")
        XCTAssertTrue(waitUntil(timeout: 10) { app.buttons["round-met-1"].exists }, "no opponents met")
        shot("\(name)-rounds-01")
        for id in ["round-met-2", "round-result-Lost", "round-games-1–2", "round-went-Second"] {
            let button = app.buttons[id]
            reveal(app, button, id)
            assertInside(button, id)
            XCTAssertGreaterThanOrEqual(button.frame.height, 43.9, id)
            button.tap()
            XCTAssertTrue(waitUntil(timeout: 5) { button.isSelected }, "\(id) is not chosen")
        }
        _ = waitUntil(timeout: 0.6) { false }
        shot("\(name)-rounds-02-filled")
        let note = element(app, "round-note")
        reveal(app, note, "Note")
        note.tap()
        // `typeText` counts as a hardware keyboard and hides the one on the screen; its keys do not.
        if app.keyboards.keys["space"].waitForExistence(timeout: 3) {
            for letter in "lost both early fields and never came back from it" {
                let key = letter == " " ? "space" : String(letter)
                let small = app.keyboards.keys[key], large = app.keyboards.keys[key.uppercased()]
                XCTAssertTrue(waitUntil(timeout: 5) { small.exists || large.exists }, "no key \(key)")
                (small.exists ? small : large).tap()
            }
            XCTAssertTrue(save.isHittable, "Save round is out of reach over the keyboard")
            XCTAssertTrue(waitUntil(timeout: 5) { note.frame.maxY <= save.frame.minY }, "the note's last line is under Save round")
            _ = waitUntil(timeout: 0.6) { false }
            shot("\(name)-rounds-03-keyboard")
        }
        note.typeText("Lost both early battlefields and never came back.")
        XCTAssertTrue(save.isHittable, "Save round is out of reach")
        XCTAssertTrue(waitUntil(timeout: 5) { note.frame.maxY <= save.frame.minY }, "the note's last line is under Save round")
        assertInside(save, "Save round")
        _ = waitUntil(timeout: 0.6) { false }
        shot("\(name)-rounds-04-note")
    }

    // MARK: Deleting

    func testDeleteAndUndo() throws {
        let app = launchEvents(Self.fullFile)
        openEvent(app, "done")
        tapWhenReady(app.buttons["event-more"], "…")
        tapWhenReady(app.buttons["event-delete"], "Delete Event…")
        XCTAssertTrue(app.staticTexts["Its rounds and notes go with it. You can undo this."].waitForExistence(timeout: 5), "no question")
        shot("events-15-delete")
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !self.storedEvents().contains { $0["id"] as? String == "done" } }, "not deleted")
        XCTAssertFalse(app.buttons["event-row-done"].exists)
        let undo = app.buttons["change-message-undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "no Undo")
        shot("events-16-deleted")
        // The message takes no press right after the change.
        _ = waitUntil(timeout: 1.2) { false }
        undo.tap()
        XCTAssertTrue(app.buttons["event-row-done"].firstMatch.waitForExistence(timeout: 10), "the event did not come back")
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedEvents().contains { $0["id"] as? String == "done" } })
    }

    func testRemovedElsewhere() throws {
        let app = launchEvents(Self.fullFile)
        openEvent(app, "done")
        try changeUserFile(game: "riftbound", json: #"{"version": 1, "collection": []}"#)
        XCTAssertTrue(element(app, "event-gone").waitForExistence(timeout: 15), "the page does not say that the event is gone")
        shot("events-17-gone")
        app.buttons["event-gone-back"].tap()
        XCTAssertTrue(element(app, "events-empty").waitForExistence(timeout: 10), "not back on the list")
    }

    /// The words lead from the decks to the events and back; a pasted link opens the form with its text. Another game has neither.
    func testTheWordsAndTheOtherGames() throws {
        let app = launchEvents(Self.fullFile, screen: "decks")
        let words = element(app, "events-switch")
        XCTAssertTrue(words.waitForExistence(timeout: 20), "no words over the decks")
        shot("events-18-decks")
        words.buttons["Events"].tap()
        let link = app.textFields["events-link"]
        tapWhenReady(link, "the link field")
        link.typeText("playriftbound.com/en-US/events/118")
        XCTAssertTrue(app.buttons["events-link-open"].waitForExistence(timeout: 5), "no New event beside the link")
        shot("events-19-link")
        link.typeText("\n")
        XCTAssertTrue(element(app, "event-form").waitForExistence(timeout: 10), "no form")
        XCTAssertEqual(app.textFields["event-form-link"].value as? String, "playriftbound.com/en-US/events/118")
        shot("events-20-link-form")
        app.buttons["event-sheet-cancel"].tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !self.element(app, "event-form").exists })
        XCTAssertEqual(link.value as? String, "playriftbound.com/en-US/events/118", "the link's text is lost")

        element(app, "game-menu").tap()
        tapWhenReady(app.buttons["game-menu-yu-gi-oh"], "Yu-Gi-Oh!")
        XCTAssertTrue(element(app, "collection-screen").waitForExistence(timeout: 10), "not on the Collection")
        app.tabBars.buttons["Decks"].tap()
        XCTAssertTrue(element(app, "decks-screen").waitForExistence(timeout: 10), "no deck list")
        XCTAssertFalse(words.exists, "Yu-Gi-Oh! has events")
        shot("events-21-yugioh")
    }

    // MARK: The link

    private static let linkID = "100000000000000001"
    private static let deckFile = #"{"version": 1, "collection": [], "decks": [{"id": "rb1", "name": "Kai'Sa Burn", "format": "standard", "active": true, "cards": \#(deckCards)}]}"#

    /// Typed, and read at Return: a test does not write the pasteboard.
    private func enterLink(_ app: XCUIApplication, _ text: String, line: UInt = #line) {
        let link = app.textFields["events-link"]
        tapWhenReady(link, "the link field", line: line)
        link.typeText(text + "\n")
        XCTAssertTrue(element(app, "event-form").waitForExistence(timeout: 10), "no form", line: line)
    }

    func testAnEventFromItsLink() throws {
        let app = launchEvents(Self.deckFile)
        enterLink(app, "https://playriftbound.com/de-DE/events/\(Self.linkID)")
        let name = app.textFields["event-form-name"]
        XCTAssertTrue(waitUntil(timeout: 10) { name.value as? String == "Nexus Night" }, "\(name.value ?? "")")
        XCTAssertFalse(element(app, "event-form-note").exists)
        XCTAssertEqual(app.textFields["event-form-store"].value as? String, "Demo Cards")
        XCTAssertEqual(app.textFields["event-form-rounds"].value as? String, "3")
        XCTAssertEqual(app.textFields["event-form-fee"].value as? String, "€7")
        XCTAssertTrue(storedEvents().isEmpty, "saved before Add event")
        let deck = app.buttons["event-form-deck"]
        reveal(app, deck, "Deck")
        deck.tap()
        tapWhenReady(app.buttons["Kai'Sa Burn"].firstMatch, "the deck")
        XCTAssertTrue(waitUntil(timeout: 5) { deck.value as? String == "Kai'Sa Burn" })
        _ = waitUntil(timeout: 0.6) { false }
        shot("link-02-filled")
        tapWhenReady(app.buttons["event-form-add"], "Add event")
        XCTAssertTrue(element(app, "event-page").waitForExistence(timeout: 10), "the new event's page did not open")
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedEvents().count == 1 })
        let event = try XCTUnwrap(storedEvents().first)
        XCTAssertEqual(event["linkID"] as? String, Self.linkID)
        XCTAssertEqual(event["date"] as? String, "2026-12-28T17:00:00Z")
        XCTAssertEqual((event["deck"] as? [String: Any])?["id"] as? String, "rb1")

        // The same event in another language: its page, and no second one.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let link = app.textFields["events-link"]
        tapWhenReady(link, "the link field")
        link.typeText("playriftbound.com/en-US/events/\(Self.linkID)\n")
        XCTAssertTrue(element(app, "event-page").waitForExistence(timeout: 10), "the event did not open")
        XCTAssertTrue(waitUntil(timeout: 10) { !self.element(app, "event-form").exists }, "the form stayed")
        XCTAssertEqual(storedEvents().count, 1)
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // By hand, with the link in the form: what was typed lies over the event, not saved yet.
        tapWhenReady(app.buttons["events-new"], "+")
        tapWhenReady(name, "Name")
        name.typeText("Typed")
        app.textFields["event-form-link"].tap()
        app.textFields["event-form-link"].typeText("playriftbound.com/en-US/events/\(Self.linkID)\n")
        XCTAssertTrue(app.staticTexts["Edit event"].waitForExistence(timeout: 10), "the typed name is lost")
        XCTAssertTrue(waitUntil(timeout: 5) { name.value as? String == "Typed" }, "\(name.value ?? "")")
        XCTAssertEqual(app.textFields["event-form-store"].value as? String, "Demo Cards")
        XCTAssertEqual(text(element(app, "event-form-note")), Self.alreadyThere)
        XCTAssertEqual(storedEvents().first?["name"] as? String, "Nexus Night")
        app.buttons["event-sheet-cancel"].tap()
        XCTAssertTrue(element(app, "event-page").waitForExistence(timeout: 10), "the event did not open")
    }

    private static let alreadyThere = "This event is already in your list. What you typed is not saved yet."

    func testAPlayedEventsLink() throws { try checkPlayed([], name: "402") }

    func testAPlayedEventsLinkAtTheLargestText() throws { try checkPlayed(Self.largestText, name: "largest") }

    /// The link of an event that was played, over a typed name: the sentence says so, and its deck stays.
    private func checkPlayed(_ extra: [String], name shots: String) throws {
        let app = launchEvents(Self.fullFile, extra: extra)
        tapWhenReady(app.buttons["events-new"], "+")
        let name = app.textFields["event-form-name"], link = app.textFields["event-form-link"]
        tapWhenReady(name, "Name")
        name.typeText("Typed")
        tapWhenReady(link, "the link")
        link.typeText("playriftbound.com/en-US/events/117\n")
        XCTAssertTrue(app.staticTexts["Edit event"].waitForExistence(timeout: 10), "the typed name is lost")
        let note = element(app, "event-form-note")
        XCTAssertTrue(waitUntil(timeout: 5) { note.exists && self.text(note) == Self.alreadyThere })
        assertInside(note, "the note")
        _ = waitUntil(timeout: 1) { false }
        shot("\(shots)-link-04-existing")
        XCTAssertTrue(waitUntil(timeout: 5) { name.value as? String == "Typed" }, "\(name.value ?? "")")
        let deck = app.buttons["event-form-deck"]
        reveal(app, deck, "Deck")
        XCTAssertEqual(deck.value as? String, "Kai'Sa Burn")
        shot("\(shots)-link-04-existing-end")
        app.buttons["event-sheet-cancel"].tap()
        XCTAssertTrue(element(app, "event-page").waitForExistence(timeout: 10), "the event did not open")
        XCTAssertTrue(storedEvents().contains { $0["name"] as? String == "Nexus Night" })
        XCTAssertFalse(storedEvents().contains { $0["name"] as? String == "Typed" })
    }

    func testALinkThatGivesNothing() throws {
        let app = launchEvents(Self.deckFile)
        enterLink(app, "https://playriftbound.com/en-US/events/5")
        let note = element(app, "event-form-note")
        XCTAssertTrue(waitUntil(timeout: 10) { note.exists && self.text(note) == "This event was not found." })
        let add = app.buttons["event-form-add"]
        XCTAssertFalse(add.isEnabled)
        shot("link-03-failed")
        let name = app.textFields["event-form-name"]
        tapWhenReady(name, "Name")
        name.typeText("By hand")
        XCTAssertFalse(add.isEnabled, "an event without a date can be added")
        app.buttons["event-form-date"].tap()
        XCTAssertTrue(waitUntil(timeout: 5) { add.isEnabled })
        app.buttons["event-form-date"].tap()
        add.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { self.storedEvents().first?["linkID"] as? String == "5" }, "not added with its number")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        enterLink(app, "https://example.org/en-US/events/5")
        XCTAssertTrue(waitUntil(timeout: 10) { note.exists && self.text(note) == "This is not a playriftbound.com event link." })
    }

    func testReadingALink() throws { try checkReading([], name: "402") }

    func testReadingALinkAtTheLargestText() throws { try checkReading(Self.largestText, name: "largest") }

    private func checkReading(_ extra: [String], name shots: String) throws {
        let app = launchEvents(Self.deckFile, extra: ["-fixtureDelay", "6000"] + extra)
        enterLink(app, "https://playriftbound.com/en-US/events/\(Self.linkID)")
        let note = element(app, "event-form-note"), name = app.textFields["event-form-name"]
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertEqual(text(note), "Reading the page…")
        assertInside(note, "the note")
        shot("\(shots)-link-01-reading")
        tapWhenReady(name, "Name")
        name.typeText("Mine")
        XCTAssertTrue(waitUntil(timeout: 20) { !note.exists }, "still reading")
        XCTAssertEqual(name.value as? String, "Mine", "the typed name was replaced")
        XCTAssertEqual(app.textFields["event-form-store"].value as? String, "Demo Cards")
        app.staticTexts["New event"].firstMatch.tap()
        shot("\(shots)-link-02-filled")
        let fee = app.textFields["event-form-fee"]
        reveal(app, fee, "Fee")
        assertInside(fee, "Fee")
        shot("\(shots)-link-02-filled-end")
        app.terminate()
        app.launch()
        enterLink(app, "https://playriftbound.com/en-US/events/5")
        XCTAssertTrue(waitUntil(timeout: 20) { note.exists && self.text(note) == "This event was not found." })
        assertInside(note, "the note")
        shot("\(shots)-link-03-failed")
    }

    /// Everything stays inside the screen and in reach at the largest text size.
    func testTheLargestText() throws { try checkScreens(Self.largestText, name: "largest") }

    func testANarrowerIPhone() throws { try checkScreens(["-phoneWidth", "375"], name: "375") }

    private func checkScreens(_ extra: [String], name: String) throws {
        let app = launchEvents(Self.fullFile, extra: extra)
        let first = app.buttons["event-row-up"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 20), "no events")
        shot("\(name)-01-list")
        for id in ["up", "done", "mid", "old"] {
            let row = app.buttons["event-row-\(id)"].firstMatch
            reveal(app, row, "row \(id)")
            assertInside(row, "row \(id)")
        }
        shot("\(name)-01-list-end")
        tapWhenReady(app.buttons["events-new"], "+")
        let add = app.buttons["event-form-add"]
        XCTAssertTrue(add.waitForExistence(timeout: 10), "no form")
        XCTAssertTrue(waitUntil(timeout: 5) { add.isHittable }, "Add event is out of reach")
        assertInside(add, "Add event")
        shot("\(name)-03-form")
        let deck = app.buttons["event-form-deck"]
        reveal(app, deck, "Deck")
        XCTAssertTrue(add.isHittable, "Add event is out of reach at the form's end")
        shot("\(name)-03-form-end")
        app.buttons["event-sheet-cancel"].tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !self.element(app, "event-form").exists })

        app.terminate()
        app.launch()
        openEvent(app, "up")
        shot("\(name)-04-upcoming")
        reveal(app, element(app, "event-add-round"), "Add round")
        assertInside(element(app, "event-add-round"), "Add round")
        app.terminate()
        app.launch()
        let done = app.buttons["event-row-done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 20))
        reveal(app, done, "row done")
        done.tap()
        XCTAssertTrue(element(app, "event-page").waitForExistence(timeout: 10))
        shot("\(name)-06-played")
        let place = app.buttons["event-place"]
        assertInside(place, "the place")
        tapWhenReady(place, "the place")
        XCTAssertTrue(app.buttons["event-place-save"].waitForExistence(timeout: 10))
        shot("\(name)-09-place")
        app.buttons["event-sheet-cancel"].tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !app.buttons["event-place-save"].exists })
        reveal(app, app.buttons["event-round-2"], "round 2")
        shot("\(name)-06-rounds")
        // Not `isHittable`: it is true for a card half under the bar.
        for _ in 0..<8 where !app.buttons["event-deck"].isHittable || app.buttons["event-deck"].frame.minY < 150 { app.swipeDown() }
        app.buttons["event-deck"].tap()
        XCTAssertTrue(element(app, "event-deck-day").waitForExistence(timeout: 10), "no deck as played")
        shot("\(name)-08-deck")
    }
}

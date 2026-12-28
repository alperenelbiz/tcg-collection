#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TCGCollection2

/// The events on the Mac: the sidebar's row, the list, an event's page and its sheets, in the app's own window off the screen.
@MainActor @Suite(.serialized, .oneWindow) struct EventsHostTests: HostTesting {
    // MARK: Files

    private static let deckCards = #"""
    [{"cardKey": "kaisa daughter of the void", "name": "Kai'Sa, Daughter of the Void", "section": "legend", "count": 1},
     {"cardKey": "kaisa rebel", "name": "Kai'Sa, Rebel", "section": "champion", "count": 1},
     {"cardKey": "dockside lock up", "name": "Dockside Lock-Up", "section": "main", "count": 3}]
    """#

    private static func copy(_ id: String = "rb1", _ name: String = "Kai'Sa Burn") -> String {
        #", "deck": {"id": "\#(id)", "name": "\#(name)", "format": "standard", "cards": \#(deckCards)}"#
    }

    private static func event(_ id: String, _ name: String, days: Int, _ more: String = "", rounds: String = "[]") -> String {
        let start = Calendar.current.date(bySettingHour: 15, minute: 0, second: 0, of: Date())!
        let date = Calendar.current.date(byAdding: .day, value: days, to: start)!.formatted(.iso8601)
        return #"{"id": "\#(id)", "name": "\#(name)", "date": "\#(date)", "rounds": \#(rounds)\#(more)}"#
    }

    private static let rounds = #"""
    [{"id": "r1", "result": "won", "opponent": {"cardKey": "viktor herald of the arcane", "name": "Viktor, Herald of the Arcane"},
      "wentFirst": true, "note": "Removed my early units, then ran out of cards. Falling Star finished it."},
     {"id": "r2", "result": "lost", "opponent": {"cardKey": "jinx loose cannon", "name": "Jinx, Loose Cannon"}, "wentFirst": false,
      "note": "Too slow on turn 2 and 3. Bring in Smoke Screen next time."},
     {"id": "r3", "result": "won", "opponent": {"name": "Somebody"}, "wentFirst": true}]
    """#

    /// One upcoming event, then "done", "open" (rounds are missing) and `more` older ones.
    private static func file(more: Int = 0, profile: String = "{}") -> String {
        let events = [
            event("up", "Radiance Summoner Skirmish II", days: 12,
                  #", "store": "Sample Game Shop", "address": "Musterdorf (Wald), Germany", "format": "Constructed, 1v1, Swiss", "fee": "€10", "bestOf": 3, "plannedRounds": 4"# + copy()),
            event("done", "Nexus Night", days: -1,
                  #", "store": "Demo Cards", "address": "Beispielstadt, Germany", "format": "Constructed, 1v1, Swiss", "bestOf": 1, "plannedRounds": 3, "place": 4, "players": 16, "fee": "€7", "linkID": "117", "notes": "Half the room was on Jinx.""# + copy(),
                  rounds: rounds),
            event("open", "Monday Nexus Night", days: -8, #", "store": "X.Y. Spielesammler", "bestOf": 3, "plannedRounds": 4"# + copy("gone", "Viktor Control"),
                  rounds: #"[{"id": "a", "result": "bye"}, {"id": "b", "result": "draw"}]"#),
        ] + (0..<more).map { event("old\($0)", "Summoner Skirmish \($0)", days: -20 - $0) }
        return #"{"version": 1, "collection": [], "decks": [{"id": "rb1", "name": "Kai'Sa Burn", "format": "standard", "active": true, "cards": \#(deckCards)}], "events": [\#(events.joined(separator: ","))], "profile": \#(profile)}"#
    }

    /// The fixtures with three legends.
    private static func products() throws -> Data {
        var products = try #require(JSONSerialization.jsonObject(with: fixture("products-89.json")) as? [String: Any])
        var results = try #require(products["results"] as? [[String: Any]])
        let pattern = try #require(results.first { $0["productId"] as? Int == 721337 })
        for (index, legend) in [("Kai'Sa, Daughter of the Void", "Fury;Mind"), ("Viktor, Herald of the Arcane", "Mind;Order"),
                                ("Jinx, Loose Cannon", "Fury;Chaos")].enumerated() {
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
        return try JSONSerialization.data(withJSONObject: products)
    }

    // MARK: The window

    private func open(_ user: String = file(), game: String = "riftbound", category: Int = 89, screen: String = "events",
                      width: CGFloat = 900, height: CGFloat = 600) async throws -> (model: AppModel, host: Host) {
        let model = try await model(game, category: category, screen: screen, user: user,
                                    products: game == "riftbound" ? Self.products() : nil)
        let host = Host(RootView().environment(\.controlActiveState, .key), model: model, height: height)
        host.window.setFrame(CGRect(x: -3000, y: -3000, width: width, height: height), display: true)
        try await Task.sleep(for: .milliseconds(900))
        return (model, host)
    }

    private func openPage(_ id: String, _ host: Host) async throws {
        try #require(await soon { host.accessible("event-row-\(id)") != nil }, "no row \(id)")
        #expect(host.pressAccessible("event-row-\(id)"))
        try #require(await soon { host.accessible("event-add-round") != nil }, "no page of \(id)")
        try await Task.sleep(for: .milliseconds(700))
    }

    private func frame(_ id: String, _ host: Host) throws -> CGRect { try #require(host.frame(id), "no \(id)") }

    // MARK: The sidebar

    @Test func theSidebarHasEventsBetweenSetsAndTheDecks() async throws {
        let (model, host) = try await open(screen: "collection")
        defer { host.window.close() }
        #expect(try await rows(host, model) == [.collection, .wanted, .forSale, .sets, .events, .deck("rb1"), .allCards])
    }

    @Test func anotherGameHasNoEvents() async throws {
        let (model, host) = try await open(#"{"version": 1, "collection": []}"#, game: "yu-gi-oh", category: 2)
        defer { host.window.close() }
        #expect(model.screen == .collection, "a stored Events is still on show")
        #expect(!(try await rows(host, model)).contains(.events))
    }

    @Test func withoutThePlayerRoleThereAreNoEvents() async throws {
        let (model, host) = try await open(Self.file(profile: #"{"player": false}"#))
        defer { host.window.close() }
        #expect(model.screen == .collection)
        #expect(try await rows(host, model) == [.collection, .wanted, .forSale, .sets, .allCards])
    }

    // MARK: The list

    @Test(arguments: [700.0, 900, 1400]) func aRowsPartsStandInTheirOrder(_ width: CGFloat) async throws {
        let (model, host) = try await open(width: width)
        defer { host.window.close() }
        #expect(model.screen == .events)
        try #require(await soon { host.accessible("event-row-done") != nil }, "no list")
        host.look("list-\(Int(width))")
        #expect(host.text("list-header-name") == "Events")
        #expect(host.text("list-header-facts") == "2 played · 3–1–1 record")
        #expect(host.window.frame.width == width, "the window grew")
        let parts = try ["date", "name", "deck", "store", "place", "record"].map { try frame("event-\($0)-done", host) }
        for part in parts { #expect(part.minX >= 0 && part.maxX <= width - 15 && part.width > 8, "\(part)") }
        for (part, next) in zip(parts, parts.dropFirst()) {
            // In a narrow list the deck and the store stand under the name.
            let comes = part.maxX <= next.minX + 1 || (width < 900 && part.maxY <= next.minY + 1)
            #expect(comes, "\(part) \(next)")
        }
        #expect(host.text("event-record-done") == "2–1–0")
        #expect(host.text("event-place-done") == "4th of 16")
        #expect(host.text("event-store-up") == "Sample Game Shop, 15:00")
        #expect(host.text("event-place-up") == "€10")
        let field = try frame("events-link", host), new = try frame("events-new", host)
        #expect(field.maxX <= new.minX && abs(field.midY - new.midY) < 2, "New event… is not beside the field")
    }

    @Test func aRowOpensItsPageAndBackReturnsToItsPlace() async throws {
        let (model, whole) = try await open(Self.file(more: 30))
        whole.window.close()
        // Its own path: a host window draws no Back.
        let state = EventsScreenState(gameID: "riftbound")
        let host = Host(stack(Bindable(state).path, on: .events) { EventsView(state: state) }, model: model, height: 600)
        defer { host.window.close() }
        try #require(await soon { host.accessible("event-row-done") != nil }, "no list")
        await host.wake()
        let list = try #require(scroll(host))
        let row = try frame("event-row-old4", host)
        list.contentView.scroll(to: CGPoint(x: 0, y: list.contentView.bounds.minY + row.midY - 300))
        list.reflectScrolledClipView(list.contentView)
        try await Task.sleep(for: .milliseconds(500))
        let before = try frame("event-row-old4", host)
        await host.click(before.midX, before.midY)
        try #require(await soon { host.accessible("event-page") != nil }, "a click opened nothing")
        try await Task.sleep(for: .milliseconds(700))
        #expect(host.text("event-header-name") == "Summoner Skirmish 4")
        state.path.removeLast()
        try #require(await soon { host.accessible("event-page") == nil && host.accessible("event-row-old4") != nil }, "Back did not return")
        try await Task.sleep(for: .milliseconds(700))
        #expect(abs(try frame("event-row-old4", host).minY - before.minY) < 2, "the list is at another place")
    }

    // MARK: The page

    @Test func thePageHasTwoColumnsAndOneWhereItIsNarrow() async throws {
        let (_, host) = try await open()
        defer { host.window.close() }
        try await openPage("done", host)
        host.look("page-900")
        let rounds = try frame("event-round-1", host), details = try frame("event-details", host), deck = try frame("event-deck", host)
        #expect(rounds.maxX < details.minX && rounds.maxX < deck.minX, "\(rounds) \(details) \(deck)")
        #expect(deck.maxY <= details.minY, "the details are not under the deck")
        #expect(host.window.frame.width == 900)
        for (width, isWide) in [(1400.0, true), (700, false)] {
            host.window.setFrame(CGRect(x: -3000, y: -3000, width: width, height: 600), display: true)
            try await Task.sleep(for: .milliseconds(700))
            host.look("page-\(Int(width))")
            let rounds = try frame("event-round-1", host), deck = try frame("event-deck", host)
            #expect((rounds.maxX < deck.minX) == isWide, "\(width): \(rounds) \(deck)")
            #expect(isWide || deck.maxY <= rounds.minY, "\(width): the deck is not over the rounds")
        }
    }

    /// A page pushed on the list takes no keys: what is typed there by mistake would be a note.
    @Test func thePageTakesNoKeysByItself() async throws {
        let (model, host) = try await open()
        defer { host.window.close() }
        try await openPage("done", host)
        #expect(!((host.window.firstResponder as? NSTextView)?.isEditable ?? false), "\(String(describing: host.window.firstResponder))")
        #expect(host.accessible("inspector-toggle") == nil && host.accessible("inspector-close") == nil)
        #expect(model.library.event(game: "riftbound", id: "done")?.notes == "Half the room was on Jinx.")
    }

    @Test func theDeckAsItWasPlayed() async throws {
        let (_, host) = try await open(width: 1200)
        defer { host.window.close() }
        try await openPage("done", host)
        #expect(host.pressAccessible("event-deck"))
        try #require(await soon { host.accessible("event-deck-heading-legend") != nil }, "no deck")
        try await Task.sleep(for: .milliseconds(700))
        host.look("deck-1200")
        #expect(host.text("event-deck-header-name") == "Kai'Sa Burn")
        let cards = ["event-deck-card-kaisa daughter of the void-legend", "event-deck-card-dockside lock up-main"]
        let frames = try cards.map { try frame($0, host) }
        #expect(frames[0].maxX < frames[1].minX, "one column: \(frames)")
    }

    // MARK: Notes

    private var stored: (AppModel) -> String? { { $0.library.event(game: "riftbound", id: "done")?.notes } }

    private func notes(_ host: Host) async throws -> NSTextView {
        let place = try frame("event-notes", host)
        await host.pressText(place.minX + 30, place.minY + 18)
        if !(host.window.firstResponder is NSTextView) {
            // With another app in front a text editor (not a button) lets the press go.
            host.window.makeFirstResponder(try #require(views(NSTextView.self, in: host.window.contentView).first { !$0.isFieldEditor }))
            try await Task.sleep(for: .milliseconds(300))
        }
        let editor = try #require(host.window.firstResponder as? NSTextView, "the notes take no keys")
        editor.setSelectedRange(NSRange(location: (editor.string as NSString).length, length: 0))
        return editor
    }

    @Test func returnInTheNotesIsANewLineAndEscapeLeavesThem() async throws {
        let (model, host) = try await open(height: 800)
        defer { host.window.close() }
        try await openPage("done", host)
        await host.wake()
        let editor = try await notes(host), height = try frame("event-notes", host).height
        await host.tap("\r", code: 36)
        await host.tap("x", code: 7)
        #expect(editor.string == "Half the room was on Jinx.\nx")
        #expect(stored(model) == "Half the room was on Jinx.", "saved before the field was left")
        // Typed, and on the device already: Cmd-Q now loses nothing.
        #expect(model.unsavedNotes(of: "done", game: "riftbound") == "Half the room was on Jinx.\nx")
        #expect(await soon { (host.frame("event-notes")?.height ?? 0) > height + 10 }, "the field did not grow")
        host.look("page-notes")
        await host.press("\u{1B}", code: 53)
        #expect(!((host.window.firstResponder as? NSTextView)?.isEditable ?? false), "Escape does not leave the notes")
        #expect(await soon { stored(model) == "Half the room was on Jinx.\nx" })
    }

    @Test func aPressBesideTheNotesSavesThem() async throws {
        let (model, host) = try await open(height: 800)
        defer { host.window.close() }
        try await openPage("done", host)
        await host.wake()
        _ = try await notes(host)
        await host.tap("x", code: 7)
        await host.click(host.window.frame.width - 60, 760)
        let isSaved = await soon { stored(model) == "Half the room was on Jinx.x" }
        inFront(host) { #expect(isSaved, "\(stored(model) ?? "")") }
    }

    /// While the field has the keys Cmd-Z is the typing's; after it was left, the change's.
    @Test func undoTakesTheTypingFirstThenTheChange() async throws {
        let (model, host) = try await open(height: 800)
        let watcher = TextUndoWatcher(model: model)
        defer { host.window.close(); withExtendedLifetime(watcher) {} }
        try await openPage("done", host)
        await host.wake()
        let editor = try await notes(host)
        await host.tap("x", code: 7)
        #expect(TextUndoWatcher.handle(try undoKey(host), model: model, keyWindow: host.window))
        #expect(editor.string == "Half the room was on Jinx.", "\(editor.string)")
        let isGone = await soon { model.unsavedNotes(of: "done", game: "riftbound") == nil }
        inFront(host) { #expect(isGone, "\(model.unsavedNotes(of: "done", game: "riftbound") ?? "")") }
        await host.tap("y", code: 16)
        await host.press("\u{1B}", code: 53)
        try #require(await soon { stored(model) == "Half the room was on Jinx.y" }, "\(stored(model) ?? "")")
        #expect(TextUndoWatcher.handle(try undoKey(host), model: model, keyWindow: host.window))
        #expect(await soon { stored(model) == "Half the room was on Jinx." && host.text("event-notes") == "Half the room was on Jinx." },
                "\(host.text("event-notes") ?? "")")
        // The field's own steps are of a text that is gone.
        let again = try await notes(host)
        _ = TextUndoWatcher.handle(try undoKey(host), model: model, keyWindow: host.window)
        try await Task.sleep(for: .milliseconds(300))
        #expect(again.string == "Half the room was on Jinx.", "\(again.string)")
    }

    /// With another app in front (the owner works on this Mac) SwiftUI moves no focus and misses the text an undo brought back:
    /// then a check of these may fail.
    private func inFront(_ host: Host, _ check: () -> Void) {
        guard !host.window.isKeyWindow else { return check() }
        withKnownIssue("another app is in front", isIntermittent: true, check)
    }

    private func undoKey(_ host: Host) throws -> NSEvent {
        try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: ProcessInfo.processInfo.systemUptime,
                                      windowNumber: host.window.windowNumber, context: nil, characters: "z", charactersIgnoringModifiers: "z",
                                      isARepeat: false, keyCode: 6))
    }

    // MARK: Sheets

    private func sheet(_ button: String, _ host: Host, has part: String) async throws -> NSWindow {
        #expect(host.pressAccessible(button), "no \(button)")
        try #require(await soon { host.window.attachedSheet != nil && host.accessible(part) != nil }, "\(button) opens no sheet")
        try await Task.sleep(for: .milliseconds(900))
        let sheet = try #require(host.window.attachedSheet)
        #expect(sheet.frame.width == 460)
        return sheet
    }

    private func type(_ text: String, _ host: Host) async {
        for letter in text { await host.pressInSheet(String(letter), code: 0) }
    }

    private func typed(_ sheet: NSWindow) -> String? { (sheet.firstResponder as? NSTextView).flatMap { $0.isEditable ? $0.string : nil } }

    private func enter(_ host: Host) async { await host.pressInSheet("\r", code: 36) }
    private func closed(_ host: Host) async -> Bool { await soon { host.window.attachedSheet == nil } }
    private func rounds(_ model: AppModel, _ id: String = "open") -> [EventRound] { model.library.event(game: "riftbound", id: id)?.rounds ?? [] }

    @Test func aNewEventByHandAndReturnAddsIt() async throws {
        let (model, host) = try await open()
        defer { host.closeSheet() }
        let sheet = try await sheet("events-new", host, has: "event-form-add")
        host.lookAtSheet("sheet-new")
        #expect(sheet.frame.height < 700, "\(sheet.frame)")
        let link = try #require(host.accessible("event-form-link")), name = try #require(host.accessible("event-form-name"))
        _ = link
        name.setValue(true, forKey: "accessibilityFocused")
        try #require(await soon { typed(sheet) != nil })
        await type("Friday", host)
        await enter(host)
        #expect(await closed(host), "Return did not add it")
        #expect(model.library.events(game: "riftbound").filter { $0.name == "Friday" }.count == 1)
        #expect(await soon { host.text("event-header-name") == "Friday" }, "its page did not open")
    }

    /// The date and the time open a picker beside their row.
    @Test func theDateAndTheTimeOpenTheirPickers() async throws {
        let (_, host) = try await open()
        defer { host.closeSheet() }
        let sheet = try await sheet("events-new", host, has: "event-form-add")
        func pickers() -> [NSDatePicker] { (sheet.childWindows ?? []).flatMap { views(NSDatePicker.self, in: $0.contentView) } }
        #expect(host.pressAccessible("event-form-date"))
        #expect(await soon { pickers().contains { $0.datePickerStyle == .clockAndCalendar } }, "no calendar")
        #expect(host.pressAccessible("event-form-date"))
        #expect(await soon { pickers().isEmpty }, "it does not close")
        #expect(host.pressAccessible("event-form-time"))
        #expect(await soon { pickers().contains { $0.datePickerStyle == .textFieldAndStepper } }, "no time")
        #expect(sheet.frame.width == 460)
    }

    /// Return in the link's field reads the link and adds nothing; Escape cancels.
    @Test func returnInTheLinkReadsItAndEscapeCancels() async throws {
        let (model, host) = try await open()
        defer { host.closeSheet() }
        let count = model.library.events(game: "riftbound").count
        var draft = EventDraft()
        draft.name = "Friday"
        draft.date = Date()
        model.newEvent(draft)
        try #require(await soon { host.accessible("event-form-link") != nil })
        try await Task.sleep(for: .milliseconds(900))
        let sheet = try #require(host.window.attachedSheet)
        #expect(typed(sheet) == "", "the link has not the keys first")
        await type("abc", host)
        await enter(host)
        #expect(await soon { host.text("event-form-note") == "This is not a playriftbound.com event link." }, "\(host.text("event-form-note") ?? "")")
        #expect(host.window.attachedSheet != nil && model.library.events(game: "riftbound").count == count, "Return added the event")
        host.lookAtSheet("sheet-link-note")
        await host.pressInSheet("\u{1B}", code: 53)
        #expect(await closed(host), "Escape did not cancel")
        #expect(model.library.events(game: "riftbound").count == count)
    }

    @Test func theLinkBesideTheListOpensTheForm() async throws {
        let (model, host) = try await open()
        defer { host.closeSheet() }
        model.eventLink = "playriftbound.com/en-US/events/"
        try await Task.sleep(for: .milliseconds(300))
        _ = try await sheet("events-new", host, has: "event-form-link")
        #expect(host.text("event-form-link") == "playriftbound.com/en-US/events/")
    }

    @Test func aRoundByTheKeys() async throws {
        let (model, host) = try await open()
        defer { host.closeSheet() }
        await model.readLegends()
        try await openPage("open", host)
        let sheet = try await sheet("event-add-round", host, has: "round-save")
        host.lookAtSheet("sheet-round")
        #expect(typed(sheet) == "", "the opponent has not the keys first")
        #expect(host.pressAccessible("round-result-Won"))
        host.accessible("round-opponent")?.setValue(true, forKey: "accessibilityFocused")
        try #require(await soon { typed(sheet) != nil }, "the opponent takes no keys")
        await type("jin", host)
        #expect(await soon { host.accessible("round-found-jinx loose cannon") != nil }, "Jinx is not found")
        host.lookAtSheet("sheet-round-search")
        await enter(host)
        #expect(await soon { host.text("round-opponent") == "Jinx, Loose Cannon" }, "\(host.text("round-opponent") ?? "")")
        #expect(rounds(model).count == 2 && host.window.attachedSheet != nil, "Return saved the round from the opponent's field")
        // In the note it is a new line.
        host.accessible("round-note")?.setValue(true, forKey: "accessibilityFocused")
        try #require(await soon { typed(sheet) == "" }, "the note takes no keys")
        await type("a", host)
        await enter(host)
        await type("b", host)
        #expect(typed(sheet) == "a\nb")
        #expect(rounds(model).count == 2 && host.window.attachedSheet != nil, "Return saved the round from the note")
        host.lookAtSheet("sheet-round-filled")
        #expect(host.pressAccessible("round-went-Second"))
        #expect(host.pressAccessible("round-games-2–1"))
        #expect(host.pressAccessible("round-save"))
        #expect(await closed(host))
        let round = try #require(rounds(model).last)
        #expect(rounds(model).count == 3)
        #expect(round.opponent == Opponent(cardKey: "jinx loose cannon", name: "Jinx, Loose Cannon") && round.note == "a\nb")
        #expect(round.wentFirst == false && round.gamesWon == 2 && round.gamesLost == 1)
    }

    /// A name no legend has: Return only leaves the field, and the next one saves.
    @Test func returnOnANameMovesOnThenSaves() async throws {
        let (model, host) = try await open()
        defer { host.closeSheet() }
        await model.readLegends()
        try await openPage("open", host)
        _ = try await sheet("event-add-round", host, has: "round-save")
        #expect(host.pressAccessible("round-result-Lost"))
        host.accessible("round-opponent")?.setValue(true, forKey: "accessibilityFocused")
        try await Task.sleep(for: .milliseconds(300))
        await type("qqq", host)
        await enter(host)
        try await Task.sleep(for: .milliseconds(500))
        #expect(rounds(model).count == 2 && host.window.attachedSheet != nil, "saved from the opponent's field")
        await enter(host)
        #expect(await closed(host), "Return did not save")
        #expect(rounds(model).last?.opponent?.name == "qqq")
    }

    /// Escape is Cancel and drops what was typed, also in the note; a sheet that goes another way has it again.
    @Test func escapeDropsARoundAndClosingKeepsIt() async throws {
        let (model, host) = try await open()
        defer { host.closeSheet() }
        try await openPage("open", host)
        _ = try await sheet("event-add-round", host, has: "round-save")
        #expect(host.pressAccessible("round-result-Lost"))
        try await Task.sleep(for: .milliseconds(200))
        model.eventSheet = nil
        #expect(await closed(host))
        _ = try await sheet("event-add-round", host, has: "round-save")
        #expect(host.isSelected("round-result-Lost") == true, "the round is lost")
        await host.pressInSheet("\u{1B}", code: 53)
        #expect(await closed(host), "Escape did not cancel")
        _ = try await sheet("event-add-round", host, has: "round-save")
        #expect(host.isSelected("round-result-Lost") != true, "the cancelled round came back")
        #expect(host.pressAccessible("round-result-Lost"))
        host.accessible("round-note")?.setValue(true, forKey: "accessibilityFocused")
        try await Task.sleep(for: .milliseconds(300))
        await host.pressInSheet("\u{1B}", code: 53)
        #expect(await closed(host), "Escape did not cancel")
        _ = try await sheet("event-add-round", host, has: "round-save")
        #expect(host.isSelected("round-result-Lost") != true, "the cancelled round came back")
        #expect(rounds(model).count == 2)
    }

    @Test func aStoredRoundShowsTheOpponentsMet() async throws {
        let (_, host) = try await open()
        defer { host.closeSheet() }
        try await openPage("done", host)
        let sheet = try await sheet("event-round-2", host, has: "round-delete")
        host.lookAtSheet("sheet-round-stored")
        #expect(host.accessible("round-met-1") != nil && host.accessible("round-found-jinx loose cannon") == nil, "it searches the name it has")
        await enter(host)
        try await Task.sleep(for: .milliseconds(400))
        #expect(host.text("round-opponent") == "Jinx, Loose Cannon" && typed(sheet) == nil, "Return did not leave the field")
    }

    @Test func placeAndDeck() async throws {
        let (model, host) = try await open()
        defer { host.closeSheet() }
        try await openPage("open", host)
        #expect(host.pressAccessible("event-place"))
        try #require(await soon { host.accessible("event-place-save") != nil })
        try await Task.sleep(for: .milliseconds(900))
        host.lookAtSheet("sheet-place")
        let sheet = try #require(host.window.attachedSheet)
        await type("7", host)
        #expect(await soon { typed(sheet) == "7" }, "\(typed(sheet) ?? "")")
        await enter(host)
        #expect(await closed(host))
        #expect(await soon { model.library.event(game: "riftbound", id: "open")?.place == 7 }, "\(String(describing: model.library.event(game: "riftbound", id: "open")))")
        try await Task.sleep(for: .milliseconds(500))
        model.openEventSheet(.deck(event: "open", game: "riftbound"))
        try #require(await soon { host.accessible("event-deck-choice-rb1") != nil })
        try await Task.sleep(for: .milliseconds(900))
        host.lookAtSheet("sheet-deck")
        #expect(host.pressAccessible("event-deck-choice-rb1"))
        #expect(await closed(host))
        #expect(model.library.event(game: "riftbound", id: "open")?.deck?.name == "Kai'Sa Burn")
    }

    // MARK: Helpers

    /// The screens of the sidebar's rows, from the top: each is chosen once. (AppKit gives the rows' identifiers only to an
    /// assistive app.)
    private func rows(_ host: Host, _ model: AppModel) async throws -> [Screen] {
        try #require(await soon { (sidebar(host)?.numberOfRows ?? 0) > 4 }, "no sidebar")
        let table = try #require(sidebar(host))
        var screens: [Screen] = []
        for row in 0..<table.numberOfRows where table.delegate?.tableView?(table, shouldSelectRow: row) ?? true {
            table.selectRowIndexes([row], byExtendingSelection: false)
            try await Task.sleep(for: .milliseconds(150))
            if screens.last != model.screen { screens.append(model.screen) }
        }
        return screens
    }

    private func views<View: NSView>(_ type: View.Type, in view: NSView?) -> [View] {
        guard let view else { return [] }
        return (view as? View).map { [$0] } ?? view.subviews.flatMap { views(type, in: $0) }
    }

    /// The detail column's scroll view: the one furthest to the right.
    private func scroll(_ host: Host) -> NSScrollView? {
        views(NSScrollView.self, in: host.window.contentView).max { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
    }
}
#endif

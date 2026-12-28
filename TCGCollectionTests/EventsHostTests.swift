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
    private static func file(more: Int = 0, profile: String = "{}", me: String = "{}") -> String {
        let events = [
            event("up", "Radiance Summoner Skirmish II", days: 12,
                  #", "store": "Sample Game Shop", "address": "Musterdorf (Wald), Germany", "format": "Constructed, 1v1, Swiss", "fee": "€10", "bestOf": 3, "plannedRounds": 4"# + copy()),
            event("done", "Nexus Night", days: -1,
                  #", "store": "Demo Cards", "address": "Beispielstadt, Germany", "format": "Constructed, 1v1, Swiss", "bestOf": 1, "plannedRounds": 3, "place": 4, "players": 16, "fee": "€7", "linkID": "117", "notes": "Half the room was on Jinx.""# + copy(),
                  rounds: rounds),
            event("open", "Monday Nexus Night", days: -8, #", "store": "X.Y. Spielesammler", "bestOf": 3, "plannedRounds": 4"# + copy("gone", "Viktor Control"),
                  rounds: #"[{"id": "a", "result": "bye"}, {"id": "b", "result": "draw"}]"#),
        ] + (0..<more).map { event("old\($0)", "Summoner Skirmish \($0)", days: -20 - $0) }
        return #"{"version": 1, "collection": [], "decks": [{"id": "rb1", "name": "Kai'Sa Burn", "format": "standard", "active": true, "cards": \#(deckCards)}], "events": [\#(events.joined(separator: ","))], "profile": \#(profile), "me": \#(me)}"#
    }

    /// The fixtures with three legends, and `more`.
    private static func products(more: Int = 0) throws -> Data {
        var products = try #require(JSONSerialization.jsonObject(with: fixture("products-89.json")) as? [String: Any])
        var results = try #require(products["results"] as? [[String: Any]])
        let pattern = try #require(results.first { $0["productId"] as? Int == 721337 })
        for (index, legend) in [("Kai'Sa, Daughter of the Void", "Fury;Mind"), ("Viktor, Herald of the Arcane", "Mind;Order"),
                                ("Jinx, Loose Cannon", "Fury;Chaos")].enumerated() + (0..<more).map({ ($0 + 3, ("Legend \(["One", "Two", "Three", "Four", "Five", "Six"][$0]), Of the Test", "Mind")) }) {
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
                      width: CGFloat = 900, height: CGFloat = 600, legends: Int = 0, page: any DataFetching = NoNetwork()) async throws -> (model: AppModel, host: Host) {
        let model = try await model(game, category: category, screen: screen, user: user,
                                    products: game == "riftbound" ? Self.products(more: legends) : nil, eventFetcher: page)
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
        let row = try frame("event-row-done", host)
        #expect(row.minX >= 230 && row.maxX <= width - 15, "\(row)")
        // VoiceOver reads a row once: its link says all, in the order of its parts.
        #expect(host.label("event-row-done")?.hasPrefix("Nexus Night, ") == true)
        #expect(host.label("event-row-done")?.hasSuffix(", Kai'Sa Burn, Demo Cards, 4th of 16, 2–1–0") == true, "\(host.label("event-row-done") ?? "")")
        #expect(host.label("event-row-up")?.hasSuffix(", Kai'Sa Burn, Sample Game Shop, 15:00, €10") == true, "\(host.label("event-row-up") ?? "")")
        for part in ["date", "name", "deck", "store", "place", "record"] { #expect(host.accessible("event-\(part)-done") == nil, "\(part) is read too") }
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
        #expect(await soon { stored(model) == "Half the room was on Jinx.x" }, "\(stored(model) ?? "")")
    }

    /// So does a press on a text of the page or on its header.
    @Test(arguments: ["event-header-name", "event-details", "event-round-1"]) func aPressOnATextLeavesTheNotes(_ place: String) async throws {
        let (model, host) = try await open(height: 800)
        defer { host.window.close() }
        try await openPage("done", host)
        await host.wake()
        _ = try await notes(host)
        await host.tap("x", code: 7)
        let frame = try frame(place, host)
        await host.click(frame.minX + 12, frame.minY + (place == "event-header-name" ? 12 : place == "event-details" ? 30 : -20))
        #expect(await soon { stored(model) == "Half the room was on Jinx.x" }, "\(place) \(frame)")
    }

    // MARK: Two windows

    /// Two of the app's windows on one model; `front` says which one has the keys.
    @Observable final class Front { var window = 0 }

    private struct OneOfTwo: View {
        let index: Int
        let front: Front
        var body: some View { RootView().environment(\.controlActiveState, front.window == index ? .key : .inactive) }
    }

    private func openTwo(page: any DataFetching = NoNetwork()) async throws -> (AppModel, Front, [Host]) {
        let model = try await model("riftbound", category: 89, screen: "events", user: Self.file(), products: Self.products(), eventFetcher: page)
        let front = Front()
        let hosts = [0, 1].map { Host(OneOfTwo(index: $0, front: front), model: model, height: 800) }
        try await Task.sleep(for: .milliseconds(900))
        return (model, front, hosts)
    }

    @Test func anEventsSheetAndPageBelongToTheWindowThatAsked() async throws {
        let page = FakeFetcher(body: try fixture("event-100000000000000001.html"))
        let (model, front, hosts) = try await openTwo(page: page)
        defer { hosts.forEach { $0.closeSheet() } }
        for index in [0, 1] {
            front.window = index
            try await Task.sleep(for: .milliseconds(300))
            model.eventLink = "playriftbound.com/en-US/events/100000000000000001"
            let asking = hosts[index], other = hosts[1 - index]
            #expect(asking.pressAccessible("events-new"))
            try #require(await soon { asking.window.attachedSheet != nil && asking.text("event-form-name") == "Nexus Night" }, "\(index): no form")
            #expect(other.window.attachedSheet == nil, "\(index): the other window has the form too")
            // The other window is looked at meanwhile.
            front.window = 1 - index
            try await Task.sleep(for: .milliseconds(300))
            let calls = await page.calls
            #expect(calls == index + 1, "asked \(calls) times")
            #expect(asking.window.attachedSheet != nil && other.window.attachedSheet == nil, "\(index): the form changed its window")
            #expect(asking.pressAccessible("event-form-add"))
            #expect(await soon { asking.accessible("event-page") != nil }, "\(index): no page")
            try await Task.sleep(for: .milliseconds(500))
            #expect(other.accessible("event-page") == nil || index == 1, "\(index): the page opened in the other window")
            let id = try #require(model.library.events(game: "riftbound").first { $0.linkID == "100000000000000001" }?.id)
            model.deleteEvent(id, game: "riftbound")
        }
    }

    /// A second window's "New event…" leaves the first one's form as it is, and that window comes to the front.
    @Test func aSecondWindowDoesNotTakeTheOpenSheetAway() async throws {
        let (model, front, hosts) = try await openTwo()
        defer { hosts.forEach { $0.closeSheet() } }
        try await Task.sleep(for: .milliseconds(300))
        #expect(hosts[0].pressAccessible("events-new"))
        try #require(await soon { hosts[0].window.attachedSheet != nil && hosts[0].accessible("event-form-name") != nil })
        try await Task.sleep(for: .milliseconds(700))
        hosts[0].accessible("event-form-name")?.setValue(true, forKey: "accessibilityFocused")
        try await Task.sleep(for: .milliseconds(300))
        await type("Friday", hosts[0])
        front.window = 1
        try await Task.sleep(for: .milliseconds(300))
        hosts[1].window.orderFront(nil)
        #expect(hosts[1].pressAccessible("events-new"))
        try await Task.sleep(for: .milliseconds(700))
        #expect(hosts[1].window.attachedSheet == nil, "a second sheet")
        #expect(hosts[0].text("event-form-name") == "Friday", "\(hosts[0].text("event-form-name") ?? "no form")")
        #expect(model.eventWindowAsked == 1)
        #expect(hosts[0].window.orderedIndex < hosts[1].window.orderedIndex, "its window stays behind")
    }

    /// Without a sheet: the window that asks opens the page, not the one that had the last sheet.
    @Test func aPageOpensInTheWindowThatAsks() async throws {
        let (model, front, hosts) = try await openTwo()
        defer { hosts.forEach { $0.closeSheet() } }
        #expect(hosts[0].pressAccessible("events-new"))
        try #require(await soon { hosts[0].window.attachedSheet != nil })
        let first = try #require(model.eventWindow)
        await hosts[0].pressInSheet("\u{1B}", code: 53)
        #expect(await closed(hosts[0]))
        front.window = 1
        try await Task.sleep(for: .milliseconds(300))
        #expect(hosts[1].pressAccessible("events-new"))
        try #require(await soon { hosts[1].window.attachedSheet != nil })
        let second = try #require(model.eventWindow)
        #expect(first != second)
        await hosts[1].pressInSheet("\u{1B}", code: 53)
        #expect(await closed(hosts[1]))
        model.openEvent("done", in: first)
        #expect(await soon { hosts[0].accessible("event-page") != nil }, "no page")
        #expect(hosts[1].accessible("event-page") == nil, "it opened where the last sheet was")
    }

    /// The notes one window has go into the event when another one gets the keys, and that one types into them.
    @Test func twoWindowsLoseNoNotes() async throws {
        let (model, front, hosts) = try await openTwo()
        defer { hosts.forEach { $0.window.close() } }
        for host in hosts { try await openPage("done", host) }
        await hosts[0].wake()
        _ = try await notes(hosts[0])
        await hosts[0].tap("x", code: 7)
        front.window = 1
        #expect(await soon { stored(model) == "Half the room was on Jinx.x" }, "not saved: \(stored(model) ?? "")")
        let second = try await notes(hosts[1])
        #expect(second.string == "Half the room was on Jinx.x", "\(second.string)")
        await hosts[1].tap("y", code: 16)
        front.window = 0
        #expect(await soon { stored(model) == "Half the room was on Jinx.xy" }, "\(stored(model) ?? "")")
        #expect(await soon { hosts[0].text("event-notes") == "Half the room was on Jinx.xy" })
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

    /// Once the page is in the form Return adds the event, also in the link's field: one request, one event.
    @Test func returnAfterThePageAddsTheEvent() async throws {
        let page = FakeFetcher(body: try fixture("event-100000000000000001.html"))
        let (model, host) = try await open(page: page)
        defer { host.closeSheet() }
        let count = model.library.events(game: "riftbound").count
        var draft = EventDraft()
        draft.link = "playriftbound.com/en-US/events/100000000000000001"
        model.newEvent(draft)
        try #require(await soon { host.text("event-form-name") == "Nexus Night" }, "the page is not in the form")
        try await Task.sleep(for: .milliseconds(900))
        #expect(typed(try #require(host.window.attachedSheet)) == draft.link, "the link has not the keys")
        await enter(host)
        #expect(await closed(host), "Return did not add it")
        #expect(await page.calls == 1)
        #expect(model.library.events(game: "riftbound").count == count + 1)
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
        #expect(host.isSelected("round-found-jinx loose cannon") == true, "nothing says what Return takes")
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

    /// Only a legend whose name begins with the text is taken: any other found one was not meant.
    @Test func returnTakesNoLegendThatOnlyHasTheText() async throws {
        let (model, host) = try await open()
        defer { host.closeSheet() }
        await model.readLegends()
        try await openPage("open", host)
        let sheet = try await sheet("event-add-round", host, has: "round-save")
        await type("cannon", host)
        #expect(await soon { host.accessible("round-found-jinx loose cannon") != nil })
        #expect(host.isSelected("round-found-jinx loose cannon") != true)
        await enter(host)
        #expect(await soon { typed(sheet) == nil }, "Return did not leave the field")
        #expect(host.text("round-opponent") == "cannon", "\(host.text("round-opponent") ?? "")")
    }

    /// Everything open at once: Cancel and "Save round" stay on a screen of 600 pt.
    @Test func aLongRoundScrollsOverItsButtons() async throws {
        let (model, host) = try await open(legends: 6)
        defer { host.closeSheet() }
        await model.readLegends()
        try await openPage("open", host)
        let sheet = try await sheet("event-add-round", host, has: "round-save")
        #expect(host.pressAccessible("round-result-Won"))
        host.accessible("round-note")?.setValue(true, forKey: "accessibilityFocused")
        try #require(await soon { typed(sheet) == "" })
        for _ in 0..<12 { await type("n", host); await enter(host) }
        host.accessible("round-opponent")?.setValue(true, forKey: "accessibilityFocused")
        try await Task.sleep(for: .milliseconds(300))
        await type("legend", host)
        try #require(await soon { host.accessible("round-found-legend six of the test") != nil }, "not six")
        try await Task.sleep(for: .milliseconds(500))
        host.lookAtSheet("sheet-round-long")
        #expect(sheet.frame.height <= 600, "\(sheet.frame)")
        for button in ["event-sheet-cancel", "round-save"] {
            let frame = try #require(host.accessible(button)?.value(forKey: "accessibilityFrame") as? CGRect)
            #expect(sheet.frame.contains(frame), "\(button) \(frame) \(sheet.frame)")
        }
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
        let (model, host) = try await open()
        defer { host.closeSheet() }
        try await openPage("done", host)
        let sheet = try await sheet("event-round-2", host, has: "round-delete")
        host.lookAtSheet("sheet-round-stored")
        #expect(typed(sheet) == nil, "a key would write over the opponent")
        #expect(host.accessible("round-met-1") != nil && host.accessible("round-found-jinx loose cannon") == nil, "it searches the name it has")
        // So Return is "Save round".
        let before = rounds(model, "done")
        await enter(host)
        #expect(await closed(host), "Return did not save")
        #expect(rounds(model, "done") == before && before.count == 3)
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

    // MARK: The profile

    private static let me = #"{"name": "Sam", "playerID": "Sam#0000", "picture": 799101}"#

    /// Riftbound with the events, a name, an ID and a picture.
    private func openProfile(_ user: String = file(me: me), game: String = "riftbound", category: Int = 89, width: CGFloat = 900,
                             height: CGFloat = 700) async throws -> (model: AppModel, host: Host) {
        let (model, host) = try await open(user, game: game, category: category, screen: "profile", width: width, height: height)
        try #require(await soon { host.accessible("profile-settings") != nil }, "no profile")
        return (model, host)
    }

    @Test func theRowAtTheFootOpensTheProfile() async throws {
        let (model, host) = try await open(Self.file(me: Self.me), screen: "wanted")
        defer { host.window.close() }
        #expect(host.isSelected("sidebar-profile") != true)
        #expect(host.label("sidebar-profile") == "Profile, Sam")
        host.look("sidebar-foot")
        #expect(host.pressAccessible("sidebar-profile"))
        #expect(await soon { host.accessible("profile-settings") != nil }, "no profile")
        #expect(model.screen == .profile)
        #expect(host.isSelected("sidebar-profile") == true)
        let table = try #require(sidebar(host))
        #expect(await soon { table.selectedRow == -1 }, "a row of the list is selected too: \(table.selectedRow)")
        let foot = try frame("sidebar-profile", host), status = try frame("status-line", host)
        #expect(foot.maxY <= status.minY && foot.minY >= table.enclosingScrollView!.frame.height - 1, "\(foot) \(status)")
        // Every row of the list is still there to choose.
        let rows = try await rows(host, model)
        #expect(rows.filter { $0 != .profile } == [.collection, .wanted, .forSale, .sets, .events, .deck("rb1"), .allCards], "\(rows)")
        #expect(host.isSelected("sidebar-profile") != true)
    }

    @Test func theArrowsGoOnFromTheRowAtTheFoot() async throws {
        let (model, host) = try await open(Self.file(me: Self.me), screen: "wanted")
        defer { host.window.close() }
        await host.wake()
        #expect(host.pressAccessible("sidebar-profile"))
        try #require(await soon { model.screen == .profile })
        try await Task.sleep(for: .milliseconds(500))
        host.window.makeFirstResponder(try #require(sidebar(host)))
        await host.down()
        #expect(await soon { model.screen == .collection }, "\(model.screen)")
        await host.down()
        #expect(await soon { model.screen == .wanted }, "\(model.screen)")
        await host.up()
        #expect(await soon { model.screen == .collection }, "\(model.screen)")
    }

    /// A short window with many decks: the list scrolls, the row, the message and the status keep their places.
    @Test func manyDecksScrollAboveTheRow() async throws {
        let decks = (0..<30).map { #"{"id": "d\#($0)", "name": "Deck \#($0)", "format": "standard", "active": false, "cards": []}"# }
        let (model, host) = try await open(#"{"version": 1, "collection": [], "decks": [\#(decks.joined(separator: ","))]}"#, screen: "collection", height: 450)
        defer { host.window.close() }
        model.library.setMe(Me(name: "Sam"), game: "riftbound")
        try #require(await soon { host.accessible("change-message") != nil }, "no message")
        try await Task.sleep(for: .milliseconds(500))
        host.look("sidebar-many-decks")
        let list = try #require(sidebar(host)?.enclosingScrollView)
        let foot = try frame("sidebar-profile", host), message = try frame("change-message", host), status = try frame("status-line", host)
        #expect(foot.maxY <= message.minY && message.maxY <= status.minY && status.maxY <= 450, "\(foot) \(message) \(status)")
        #expect((list.documentView?.frame.height ?? 0) > list.frame.height, "the list does not scroll")
    }

    /// A row chosen by code, or a new deck's, comes into sight in a short window, also above the message that shows with it.
    @Test func aRowChosenByCodeComesIntoSight() async throws {
        let (model, host) = try await open(Self.file(me: Self.me), screen: "wanted", height: 450)
        defer { host.window.close() }
        let table = try #require(sidebar(host))
        func selectedInSight() -> Bool {
            guard table.selectedRow >= 0 else { return false }
            let row = table.rect(ofRow: table.selectedRow)
            return row.height > 0 && table.visibleRect.insetBy(dx: -50, dy: -1).contains(row)
        }
        #expect(selectedInSight(), "Wanted")
        #expect(table.frame.height > table.enclosingScrollView!.contentView.bounds.height, "the list has room for all")
        model.showRoot(of: .allCards)
        #expect(await soon { model.screen == .allCards && selectedInSight() }, "\(table.selectedRow) \(table.visibleRect)")
        model.showRoot(of: .collection)
        #expect(await soon { table.selectedRow == 2 && selectedInSight() }, "\(table.selectedRow) \(table.visibleRect)")
        for name in ["One", "Two", "Three", "Four"] { model.library.addDeck(game: "riftbound", name: name, format: "standard") }
        let deck = try #require(model.library.decks(game: "riftbound").last)
        model.showRoot(of: .deck(deck.id))
        try #require(await soon { host.accessible("change-message") != nil }, "no message")
        try await Task.sleep(for: .milliseconds(900))
        host.look("sidebar-new-deck-in-sight")
        #expect(selectedInSight(), "\(table.selectedRow) \(table.rect(ofRow: max(table.selectedRow, 0))) \(table.visibleRect)")
    }

    /// Two columns from 700 pt of the page on; under it all is in one, "Played" last.
    @Test(arguments: [(700.0, false), (900, false), (1400, true)]) func theProfilesColumns(_ width: CGFloat, _ isWide: Bool) async throws {
        let (model, host) = try await openProfile(width: width, height: 900)
        defer { host.window.close() }
        try #require(await soon { host.accessible("profile-matchup-1") != nil }, "no matchups")
        try await Task.sleep(for: .milliseconds(500))
        host.look("profile-\(Int(width))")
        #expect(host.window.frame.width == width, "the window grew")
        #expect(host.text("profile-header-name") == "Sam")
        #expect(host.label("profile-facts") == "3–1–1 record, 2 events, best 4th of 16", "\(host.label("profile-facts") ?? "")")
        let ids = ["profile-event-up", "profile-matchup-1", "profile-deck-rb1", "profile-player-id", "profile-settings", "profile-event-done"]
        let frames = try ids.map { try frame($0, host) }
        for (id, frame) in zip(ids, frames) { #expect(frame.minX >= 230 && frame.maxX <= width - 15, "\(id) \(frame)") }
        if isWide {
            #expect(frames[1].maxX < frames[0].minX && frames[5].minX == frames[0].minX, "\(frames)")
            #expect(frames[1].maxY <= frames[2].minY && frames[2].maxY <= frames[3].minY && frames[3].maxY <= frames[4].minY, "\(frames)")
        } else {
            #expect(zip(frames, frames.dropFirst()).allSatisfy { $0.maxY <= $1.minY }, "\(frames)")
        }
        #expect(model.inspectorsShown.isEmpty && host.accessible("inspector-toggle") == nil)
        #expect(host.accessible("profile-edit") != nil)
        // Its deck was deleted: a row, no button.
        #expect(host.accessible("profile-deck-gone") != nil)
        _ = host.pressAccessible("profile-deck-gone")
        try await Task.sleep(for: .milliseconds(300))
        #expect(model.screen == .profile)
    }

    @Test func aMatchupsPage() async throws {
        let (model, host) = try await openProfile(width: 1200)
        defer { host.window.close() }
        try #require(await soon { host.accessible("profile-matchup-1") != nil })
        #expect(host.pressAccessible("profile-matchup-1"))
        try #require(await soon { host.accessible("matchup-round-1") != nil }, "no page")
        try await Task.sleep(for: .milliseconds(700))
        host.look("matchup-1200")
        #expect(host.text("matchup-header-name") == "Jinx")
        #expect(host.label("matchup-facts") == "0–1–0 record, first 0–0–0, second 0–1–0")
        #expect(host.accessible("sidebar-profile") != nil && host.isSelected("sidebar-profile") == true)
        // The Player role goes: so does the page.
        model.library.setProfile(GameProfile(player: false), game: "riftbound")
        #expect(await soon { host.accessible("matchup-round-1") == nil && host.accessible("profile-settings") != nil }, "the matchup is still open")
        #expect(host.accessible("profile-facts") == nil && host.accessible("profile-event-done") == nil)
        #expect(model.screen == .profile)
        model.library.setProfile(.all, game: "riftbound")
        #expect(await soon { host.accessible("profile-matchup-1") != nil })
        try await Task.sleep(for: .milliseconds(700))
        #expect(host.pressAccessible("profile-matchup-1"))
        try #require(await soon { host.accessible("matchup-round-1") != nil })
        // Its event, in the events' stack.
        #expect(host.pressAccessible("matchup-round-1"))
        #expect(await soon { host.accessible("event-page") != nil }, "no event")
        #expect(host.text("event-header-name") == "Nexus Night" && model.screen == .events)
        // The matchup stayed open, and another game has none.
        model.screen = .profile
        #expect(await soon { host.accessible("matchup-round-1") != nil }, "the matchup is gone")
        model.gameID = "yu-gi-oh"
        #expect(await soon { host.text("profile-facts") != nil || host.label("profile-facts") == "Yu-Gi-Oh!, 0 cards, 0 decks" }, "no Yu-Gi-Oh! profile")
        #expect(host.accessible("matchup-round-1") == nil && model.screen == .profile)
    }

    /// Every pushed page is open again after a visit to another screen, by code and by the sidebar's rows.
    @Test func pushedPagesStayOpen() async throws {
        let (model, host) = try await openProfile()
        defer { host.window.close() }
        let table = try #require(sidebar(host))
        /// By a row of the list, as a click; the profile has its own.
        func choose(_ screen: Screen) async throws {
            if screen == .profile { _ = host.pressAccessible("sidebar-profile"); return }
            for row in 0..<table.numberOfRows where model.screen != screen && table.delegate?.tableView?(table, shouldSelectRow: row) ?? true {
                table.selectRowIndexes([row], byExtendingSelection: false)
                try await Task.sleep(for: .milliseconds(150))
            }
        }
        let set = "sets-row-24819"
        let pages: [(screen: Screen, presses: [String], page: String)] = [
            (.profile, ["profile-matchup-1"], "matchup-round-1"), (.sets, [set], "set-screen"),
            (.events, ["event-row-done"], "event-page"), (.events, ["event-deck"], "event-deck-screen"),
        ]
        for (screen, presses, page) in pages {
            model.screen = screen
            for press in presses {
                try #require(await soon { host.accessible(press) != nil }, "no \(press)")
                try await Task.sleep(for: .milliseconds(500))
                #expect(host.pressAccessible(press))
            }
            try #require(await soon { host.accessible(page) != nil }, "\(page) did not open")
            try await Task.sleep(for: .milliseconds(700))
            for byRow in [false, true] {
                if byRow { try await choose(.wanted) } else { model.screen = .wanted }
                try #require(await soon { host.accessible("wanted-screen") != nil })
                try await Task.sleep(for: .milliseconds(300))
                if byRow { try await choose(screen) } else { model.screen = screen }
                #expect(await soon { host.accessible(page) != nil }, "\(page) is gone, by a row: \(byRow)")
                // The split view's own closing comes after the page is there.
                try await Task.sleep(for: .milliseconds(700))
                #expect(model.screen == screen && host.accessible(page) != nil, "\(page) closed, by a row: \(byRow)")
            }
        }
    }

    /// The window that asks opens the event.
    @Test func anEventOfTheProfileOpensInItsWindow() async throws {
        let (model, front, hosts) = try await openTwo()
        defer { hosts.forEach { $0.closeSheet() } }
        #expect(hosts[0].pressAccessible("events-new"))
        try #require(await soon { hosts[0].window.attachedSheet != nil })
        await hosts[0].pressInSheet("\u{1B}", code: 53)
        #expect(await closed(hosts[0]))
        front.window = 1
        model.screen = .profile
        try #require(await soon { hosts[1].accessible("profile-event-done") != nil })
        #expect(hosts[1].pressAccessible("profile-event-done"))
        #expect(await soon { hosts[1].accessible("event-page") != nil }, "no page")
        #expect(hosts[0].accessible("event-page") == nil, "it opened in the other window")
    }

    @Test func aDeckOfTheProfileOpensItsPage() async throws {
        let (model, host) = try await openProfile()
        defer { host.window.close() }
        try #require(await soon { host.accessible("profile-deck-rb1") != nil })
        #expect(host.pressAccessible("profile-deck-rb1"))
        #expect(await soon { model.screen == .deck("rb1") })
        #expect(model.deckFromEvent == nil)
    }

    @Test func aProfileWithoutEvents() async throws {
        let (_, host) = try await openProfile(#"{"version": 1, "collection": []}"#)
        defer { host.closeSheet() }
        host.look("profile-empty")
        #expect(host.text("profile-header-name") == "Profile" && host.label("sidebar-profile") == "Profile")
        #expect(host.accessible("profile-no-events") != nil && host.accessible("profile-matchups-deck") == nil && host.accessible("profile-facts") == nil)
        #expect(host.pressAccessible("profile-add-me"))
        #expect(await soon { host.accessible("profile-edit-name") != nil }, "no Edit")
    }

    @Test func anotherGamesProfile() async throws {
        let user = #"""
        {"version": 1, "collection": [{"productID": 719834, "finish": "Normal", "count": 2, "condition": "", "name": "Swiftwind Panther Warrior"}],
         "decks": [{"id": "mix", "name": "Mix", "format": "standard", "active": true, "cards":
          [{"cardKey": "swiftwind panther warrior", "name": "Swiftwind Panther Warrior", "section": "main", "count": 3}]}],
         "me": {"name": "Sam", "playerID": "0000000000"}}
        """#
        let (model, host) = try await openProfile(user, game: "yu-gi-oh", category: 2, width: 1200)
        defer { host.window.close() }
        #expect(await soon { host.label("profile-deck-mix") == "Mix, 3 cards, 1 missing" }, "\(host.label("profile-deck-mix") ?? "")")
        try await Task.sleep(for: .milliseconds(500))
        host.look("profile-yu-gi-oh")
        #expect(host.label("profile-facts") == "Yu-Gi-Oh!, 2 cards, 1 deck")
        #expect(host.text("profile-player-id") == "0000000000")
        for id in ["profile-no-events", "profile-new-event", "profile-matchups-deck"] { #expect(host.accessible(id) == nil, "\(id)") }
        // The left column's width alone.
        let deck = try frame("profile-deck-mix", host)
        #expect(deck.maxX < 230 + (1200 - 230) / 2, "\(deck)")
        // The circle under the person is seen on the selected row.
        let foot = try frame("sidebar-profile", host), picture = try #require(host.picture())
        let scale = CGFloat(picture.pixelsWide) / host.window.frame.width
        let lights = [foot.minX + Theme.controlGap + 4, foot.maxX - 20].compactMap { picture.colorAt(x: Int($0 * scale), y: Int(foot.midY * scale))?.brightnessComponent }
        #expect(lights.count == 2 && lights[0] > lights[1] + 0.05, "\(lights) \(foot)")
        // Refused: a sentence, no number, and no Edit.
        let file = AppPaths.userTestRoot(try #require(model.options.storeRoot)).appending(path: "yu-gi-oh.json")
        try Data(#"{"version": 99}"#.utf8).write(to: file)
        await model.library.fileChanged(file)?.value
        #expect(await soon { host.accessible("collection-problem") != nil }, "no sentence")
        #expect(host.accessible("profile-locked") == nil, "it is said twice")
        host.look("profile-locked")
        #expect(host.label("profile-facts") == "Yu-Gi-Oh!" && host.accessible("profile-deck-mix") == nil)
        #expect(host.accessible("profile-edit")?.value(forKey: "isAccessibilityEnabled") as? Bool == false)
    }

    /// Three owned cards, so that there is something to choose.
    private static let owning = file(me: #"{"name": "Sam", "playerID": "Sam#0000"}"#).replacingOccurrences(of: #""collection": []"#, with: #"""
        "collection": [{"productID": 721334, "finish": "Normal", "count": 1, "condition": "", "name": "Dockside Lock-Up"},
         {"productID": 721337, "finish": "Normal", "count": 1, "condition": "", "name": "Kai'Sa, Rebel"},
         {"productID": 799101, "finish": "Normal", "count": 1, "condition": "", "name": "Kai'Sa, Daughter of the Void"}]
        """#)

    @Test func editWritesWhatWasChanged() async throws {
        let (model, host) = try await openProfile(Self.owning)
        defer { host.closeSheet() }
        let sheet = try await sheet("profile-edit", host, has: "profile-edit-card-799101")
        host.lookAtSheet("sheet-edit")
        #expect(sheet.frame.height <= 600, "\(sheet.frame)")
        #expect(host.pressAccessible("profile-edit-card-799101"))
        #expect(await soon { host.isSelected("profile-edit-card-799101") == true })
        // The search leaves the sheet as high as it was, and Return only leaves the field.
        host.accessible("profile-edit-search")?.setValue(true, forKey: "accessibilityFocused")
        try #require(await soon { typed(sheet) == "" }, "the search takes no keys")
        let height = sheet.frame.height
        await type("dock", host)
        #expect(await soon { host.accessible("profile-edit-card-799101") == nil && host.accessible("profile-edit-card-721334") != nil })
        #expect(sheet.frame.height == height)
        await type("zz", host)
        #expect(await soon { host.accessible("profile-edit-no-cards") != nil })
        #expect(sheet.frame.height == height, "the sheet grew: \(height) \(sheet.frame.height)")
        host.lookAtSheet("sheet-edit-nothing")
        await enter(host)
        try await Task.sleep(for: .milliseconds(400))
        #expect(host.window.attachedSheet != nil, "Return in the search saved")
        // Another device changes the ID and the game's file is read again: what is chosen here stays, and the ID is theirs.
        var other = model.library.me(game: "riftbound")
        other.playerID = "Sam#1111"
        model.library.setMe(other, game: "riftbound")
        try await Task.sleep(for: .milliseconds(400))
        host.lookAtSheet("sheet-edit-search")
        await enter(host)
        #expect(await closed(host), "Return did not save")
        #expect(model.library.me(game: "riftbound") == Me(name: "Sam", picture: 799101, playerID: "Sam#1111"))
        try await Task.sleep(for: .milliseconds(500))
        host.look("profile-with-picture")
    }

    @Test func escapeDropsTheEdit() async throws {
        let (model, host) = try await openProfile(Self.owning)
        defer { host.closeSheet() }
        let before = model.library.me(game: "riftbound")
        let sheet = try await sheet("profile-edit", host, has: "profile-edit-name")
        host.accessible("profile-edit-name")?.setValue(true, forKey: "accessibilityFocused")
        try #require(await soon { typed(sheet) != nil })
        await type("X", host)
        #expect(host.window.attachedSheet != nil)
        await host.pressInSheet("\u{1B}", code: 53)
        #expect(await closed(host), "Escape did not cancel")
        #expect(model.library.me(game: "riftbound") == before)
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

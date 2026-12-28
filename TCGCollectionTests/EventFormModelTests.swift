import Foundation
import Testing
@testable import TCGCollection2

/// An event's link in the model and in its form. The pages are the fixtures, served by a fake: no network.
@MainActor struct EventFormModelTests {
    private static let rift = "riftbound"
    private static let first = "100000000000000001", second = "200000000000000002"
    private static let notFound = "This event was not found."
    private static let notRead = "The page could not be read. You can fill in the event by hand."
    private static let alreadyThere = "This event is already in your list. What you typed is not saved yet."
    private static let notALink = "This is not a playriftbound.com event link."

    private let root = FileManager.default.temporaryDirectory.appending(path: "tcg-link-\(UUID().uuidString)")
    private let pages = FakePages()

    private func link(_ id: String) -> String { "https://playriftbound.com/de-DE/events/\(id)?tab=my-events" }
    private func instant(_ text: String) throws -> Date { try Date(text, strategy: .iso8601) }

    private func model(_ events: String = "[]", offline: Bool = false, profile: String = "{}") async throws -> AppModel {
        let file = AppPaths.userTestRoot(root).appending(path: "riftbound.json")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"version":1,"collection":[],"decks":\#(Self.decks),"events":\#(events),"profile":\#(profile)}"#.utf8).write(to: file)
        // Not started: nothing but the event's page is asked for.
        let model = AppModel(options: .init(arguments: ["app", "-store", root.path, "-game", Self.rift] + (offline ? ["-offline", "YES"] : [])),
                             catalogClient: NoNetwork(), archiveClient: NoNetwork(), fetcher: NoNetwork(), eventFetcher: pages)
        model.dialogIsOpen = { false }
        await model.library.load()
        return model
    }

    private static let saved = #"[{"id":"old","name":"Mine","date":"2026-12-28T17:00:00Z","store":"Here","linkID":"\#(first)","rounds":[]}]"#

    private static let decks = #"[{"id":"d","name":"Tonight","format":"standard","active":true,"cards":[]},{"id":"e","name":"Other","format":"standard","active":true,"cards":[]}]"#

    /// `day` decides whether it is played: the tests do not depend on today.
    private static func withDeck(_ day: String, _ more: String = "") -> String {
        #"[{"id":"old","name":"Mine","date":"\#(day)T17:00:00Z","linkID":"\#(first)","rounds":[],"deck":{"id":"e","name":"Other","format":"standard","cards":[]}\#(more)}]"#
    }

    /// The form as the list opens it with a link.
    private func form(_ link: String, _ edit: (inout EventDraft) -> Void = { _ in }) -> EventFormModel {
        var draft = EventDraft()
        draft.link = link
        edit(&draft)
        return EventFormModel(draft: draft, eventID: nil, gameID: Self.rift)
    }

    // MARK: The model

    @Test func aLinkGivesTheFilledForm() async throws {
        let model = try await model()
        guard case .filled(let draft) = await model.readEventLink(" \(link(Self.first))\n", game: Self.rift) else {
            Issue.record("not filled"); return
        }
        var expected = EventDraft()
        expected.link = " \(link(Self.first))\n"
        expected.linkID = Self.first
        expected.name = "Nexus Night"
        expected.date = try instant("2026-12-28T17:00:00Z")
        expected.store = "Demo Cards"
        expected.address = "Musterstraße 16C, 12345 Beispielstadt, Germany"
        expected.type = "Nexus Nights"
        expected.format = "Constructed, 1v1, Swiss"
        expected.fee = "€7"
        expected.bestOf = 1
        expected.plannedRounds = 3
        #expect(draft == expected)
        #expect(await pages.asked == [URL(string: "https://playriftbound.com/en-US/events/\(Self.first)")!])
    }

    @Test func anEventThatIsThereIsNotReadAgain() async throws {
        let model = try await model(Self.saved)
        guard case .existing("old") = await model.readEventLink(link(Self.first), game: Self.rift) else { Issue.record("not found"); return }
        #expect(await pages.asked.isEmpty)
    }

    private func sentence(_ result: LinkResult) -> String? {
        if case .failed(let sentence) = result { sentence } else { nil }
    }

    @Test func everyFailureHasItsSentence() async throws {
        let model = try await model()
        #expect(sentence(await model.readEventLink("https://example.org/en-US/events/1", game: Self.rift)) == Self.notALink)
        #expect(sentence(await model.readEventLink("https://playriftbound.com/en-US/events?tab=my-events", game: Self.rift)) == Self.notALink)
        #expect(await pages.asked.isEmpty)
        #expect(sentence(await model.readEventLink(link("404"), game: Self.rift)) == Self.notFound)
        // A redirect to another host comes back as its own status.
        for id in ["302", "500", "204", "1", "2"] {
            #expect(sentence(await model.readEventLink(link(id), game: Self.rift)) == Self.notRead, "\(id)")
        }
        #expect(await pages.asked.count == 6, "a request was repeated")
    }

    @Test func offlineNothingIsAsked() async throws {
        let model = try await model(offline: true)
        #expect(sentence(await model.readEventLink(link(Self.first), game: Self.rift)) == Self.notRead)
        #expect(await pages.asked.isEmpty)
    }

    @Test func onlyAGameWithEventsAsks() async throws {
        let model = try await model()
        _ = await model.readEventLink(link(Self.first), game: "yu-gi-oh")
        let off = try await self.model(profile: #"{"player":false}"#)
        _ = await off.readEventLink(link(Self.first), game: Self.rift)
        #expect(await pages.asked.isEmpty)
    }

    // MARK: The form

    @Test func theFormIsReadOnceAndFilled() async throws {
        let model = try await model(), form = form(link(Self.first))
        #expect(form.draft.linkID == Self.first && !form.isReading)
        form.begin(model)
        #expect(form.isReading)
        #expect(form.read(model) == nil, "a second press while it reads")
        try await settled(form)
        form.begin(model)
        #expect(!form.isReading && form.draft.name == "Nexus Night" && form.draft.note == nil)
        #expect(form.draft.link == link(Self.first))
        #expect(await pages.asked.count == 1)
        #expect(form.save(model))
        #expect(model.library.events(game: Self.rift).first?.linkID == Self.first)
        #expect(model.library.events(game: Self.rift).first?.type == "Nexus Nights")
    }

    /// A page that is in the form is not asked for again; one that did not come is, once a press.
    @Test func aPageInTheFormIsNotAskedForAgain() async throws {
        let model = try await model(), form = form(link(Self.first))
        form.begin(model)
        try await settled(form)
        #expect(form.read(model) == nil && !form.isReading)
        // The same event under another address.
        form.setLink("playriftbound.com/en-US/events/\(Self.first)", model: model)
        try await settled(form)
        #expect(await pages.asked.count == 1 && form.draft.name == "Nexus Night")
        form.setLink(link("500"), model: model)
        try await settled(form)
        #expect(await pages.asked.count == 2 && form.draft.note == Self.notRead)
        await form.read(model)?.value
        #expect(await pages.asked.count == 3, "a failed page is not asked for again")
    }

    @Test func nothingIsAskedWithoutALinkOrForASavedEvent() async throws {
        let model = try await model(Self.saved)
        form("").begin(model)
        form(" \n").begin(model)
        let event = try #require(model.library.event(game: Self.rift, id: "old"))
        let edit = EventFormModel(draft: EventDraft(event), eventID: "old", gameID: Self.rift)
        edit.begin(model)
        #expect(!edit.isReading && edit.read(model) == nil)
        #expect(await pages.asked.isEmpty)
    }

    @Test func whatHeTypedStays() async throws {
        let model = try await model()
        await pages.hold()
        let form = form(link(Self.first))
        form.draft.store = "My store"
        form.begin(model)
        form.draft.fee = "free"
        form.draft.plannedRounds = 5
        form.draft.deck = .deck("d")
        await pages.release()
        try await settled(form)
        #expect(form.draft.store == "My store" && form.draft.fee == "free" && form.draft.plannedRounds == 5 && form.draft.deck == .deck("d"))
        #expect(form.draft.name == "Nexus Night" && form.draft.bestOf == 1)
        // The next page takes the place of this one's fields and of no other.
        form.setLink(link(Self.second), model: model)
        try await settled(form)
        #expect(form.draft.name == "Monday Nexus Night" && form.draft.bestOf == 3 && form.draft.linkID == Self.second)
        #expect(form.draft.store == "My store" && form.draft.fee == "free")
    }

    /// Only what he changed refuses the swipe: not the link it came with, the page, its sentence, or the hour offered.
    @Test func onlyHisOwnChangesHoldTheForm() async throws {
        let model = try await model(), form = form(link(Self.first))
        #expect(!form.isChanged)
        form.begin(model)
        form.offerDate(try instant("2026-12-20T10:00:00Z"))
        #expect(!form.isChanged)
        try await settled(form)
        #expect(form.draft.name == "Nexus Night" && !form.isChanged)
        form.draft.store += "!"
        #expect(form.isChanged)
        form.draft.store.removeLast()
        #expect(!form.isChanged)
        form.draft.deck = .deck("d")
        #expect(form.isChanged)
        let failed = self.form(link("404"))
        failed.begin(model)
        try await settled(failed)
        #expect(failed.draft.note == Self.notFound && !failed.isChanged)
        let byHand = self.form("") { $0.date = Date(timeIntervalSince1970: 0) }
        #expect(!byHand.isChanged)
        byHand.setLink("p", model: model)
        #expect(byHand.isChanged)
    }

    @Test func anEventsFormHoldsWhatDiffersFromTheEvent() async throws {
        let model = try await model(Self.saved)
        let event = EventDraft(try #require(model.library.event(game: Self.rift, id: "old")))
        #expect(!EventFormModel(draft: event, eventID: "old", gameID: Self.rift).isChanged)
        // As `openExistingEvent` opens it: with what he typed in the link's form.
        var typed = event
        typed.note = Self.alreadyThere
        #expect(!EventFormModel(draft: typed, opened: event, eventID: "old", gameID: Self.rift).isChanged)
        typed.fee = "€7"
        #expect(EventFormModel(draft: typed, opened: event, eventID: "old", gameID: Self.rift).isChanged)
    }

    /// The hour a form by hand begins with, or an open picker shows, is no choice of his.
    @Test func theDateIsThePagesOrNone() async throws {
        let model = try await model(), start = try instant("2026-12-20T10:00:00Z")
        let byHand = form("") { $0.date = start }
        byHand.setLink(link(Self.first), model: model)
        try await settled(byHand)
        #expect(byHand.draft.date == (try instant("2026-12-28T17:00:00Z")))
        let undated = form(link("3"))
        undated.begin(model)
        undated.offerDate(start)
        #expect(undated.draft.date == start)
        try await settled(undated)
        #expect(undated.draft.name == "Nexus Night" && undated.draft.date == nil)
        #expect(!undated.save(model) && model.library.events(game: Self.rift).isEmpty)
        let chosen = form(link(Self.first))
        chosen.begin(model)
        chosen.offerDate(start)
        chosen.draft.date = start + 3_600
        try await settled(chosen)
        #expect(chosen.draft.date == start + 3_600)
    }

    @Test func aFailedLinkCanBeAddedByHand() async throws {
        let model = try await model(), form = form(link("404"))
        form.begin(model)
        try await settled(form)
        #expect(form.draft.note == Self.notFound && form.draft.date == nil)
        form.draft.name = "By hand"
        form.draft.date = try instant("2026-12-28T17:00:00Z")
        #expect(form.save(model))
        #expect(model.library.events(game: Self.rift).first?.linkID == "404")
    }

    /// Another event's page says nothing of this one.
    @Test func aFailedLinkLeavesNothingOfTheLastPage() async throws {
        let model = try await model(), form = form(link(Self.first))
        form.begin(model)
        try await settled(form)
        form.draft.store = "My store"
        form.setLink(link("404"), model: model)
        try await settled(form)
        #expect(form.draft.name.isEmpty && form.draft.date == nil && form.draft.type.isEmpty && form.draft.store == "My store")
        #expect(form.draft.note == Self.notFound && form.draft.linkID == "404")
    }

    @Test func aLateAnswerIsDropped() async throws {
        let model = try await model()
        for closes in [true, false] {
            await pages.hold()
            let form = form(link(Self.first))
            let reading = try #require(form.read(model))
            for _ in 0..<2_000 where await pages.waiting == 0 { try await Task.sleep(for: .milliseconds(1)) }
            #expect(await pages.waiting == 1)
            if closes { form.stop() } else { form.setLink(link(Self.first) + "0", model: model) }
            #expect(!form.isReading)
            let left = form.draft
            await pages.release()
            await reading.value
            #expect(form.draft == left && form.draft.name.isEmpty)
            #expect(model.library.events(game: Self.rift).isEmpty)
        }
    }

    /// "Add event" while the page is still read: the answer finds the event that was just added, and must not open it again.
    @Test func anAnswerAfterAddEventIsDropped() async throws {
        let model = try await model()
        await pages.hold()
        let form = form(link(Self.first))
        model.newEvent(form.draft)
        let reading = try #require(form.read(model))
        for _ in 0..<2_000 where await pages.waiting == 0 { try await Task.sleep(for: .milliseconds(1)) }
        form.draft.name = "By hand"
        form.draft.date = try instant("2099-01-01T17:00:00Z")
        form.draft.deck = .deck("d")
        #expect(form.save(model))
        model.eventSheet = nil
        let added = model.library.events(game: Self.rift)
        #expect(added.count == 1 && added.first?.deck?.id == "d")
        #expect(!form.isReading)
        await pages.release()
        await reading.value
        #expect(model.eventSheet == nil)
        #expect(model.library.events(game: Self.rift) == added)
        // The closing form asks and adds no more.
        #expect(form.read(model) == nil && !form.save(model))
        #expect(model.library.events(game: Self.rift) == added)
    }

    /// A digit typed or deleted, without Return: what the page said does not stay under another number.
    @Test func anotherNumberClearsThePagesFieldsAtOnce() async throws {
        let model = try await model()
        for text in [link(Self.first + "0"), link(String(Self.first.dropLast())), ""] {
            let form = form(link(Self.first))
            form.begin(model)
            try await settled(form)
            form.draft.store = "My store"
            // The same event in another language.
            form.setLink("https://playriftbound.com/en-US/events/\(Self.first)", model: model)
            #expect(form.draft.name == "Nexus Night")
            try await settled(form)
            form.setLink(text, model: model)
            form.stop()
            #expect(form.draft.name.isEmpty && form.draft.date == nil && form.draft.type.isEmpty && form.draft.fee.isEmpty, "\(text)")
            #expect(form.draft.store == "My store")
            #expect(!form.save(model) && model.library.events(game: Self.rift).isEmpty)
        }
    }

    /// Typing makes a link of another event with every digit.
    @Test func typingAsksForNothingUntilReturn() async throws {
        let model = try await model(), form = form("")
        var text = ""
        for letter in "playriftbound.com/en-US/events/\(Self.first)" {
            text.append(letter)
            form.setLink(text, model: model)
        }
        #expect(!form.isReading && form.draft.linkID == Self.first)
        form.read(model)
        try await settled(form)
        #expect(await pages.asked.count == 1)
        #expect(form.draft.name == "Nexus Night")
        form.setLink("https://example.org/en-US/events/1", model: model)
        try await settled(form)
        #expect(form.draft.note == Self.notALink && form.draft.linkID == nil)
        #expect(await pages.asked.count == 1)
    }

    // MARK: An event that is there

    @Test func theExistingEventOpens() async throws {
        let model = try await model(Self.saved)
        model.eventLink = link(Self.first)
        model.newEvent({ var draft = EventDraft(); draft.link = model.eventLink; return draft }())
        let form = form(model.eventLink)
        form.begin(model)
        try await settled(form)
        #expect(model.eventSheet == nil && model.pendingEvent?.id == "old" && model.screen == .events && model.eventLink.isEmpty)
        #expect(await pages.asked.isEmpty)
        #expect(model.library.events(game: Self.rift).count == 1)
    }

    /// What he typed for it lies over the event in its own form, and nothing of it is saved yet.
    @Test func whatHeTypedIsTheExistingEventsDraft() async throws {
        for reads in [true, false] {
            let model = try await model(Self.saved), form = form("") { $0.date = Date(timeIntervalSince1970: 0) }
            form.draft.fee = "€7"
            form.draft.name = "Typed"
            if reads {
                form.setLink(link(Self.first), model: model)
                try await settled(form)
            } else {
                form.draft.linkID = Self.first
                #expect(!form.save(model))
            }
            guard case .form(let draft, "old", Self.rift, let opened?)? = model.eventSheet else { Issue.record("no form"); return }
            let event = try #require(model.library.event(game: Self.rift, id: "old"))
            #expect(opened == EventDraft(event) && event.name == "Mine" && model.pendingEvent?.id == "old")
            #expect(draft.name == "Typed" && draft.fee == "€7" && draft.store == "Here" && draft.date == event.date)
            let edit = EventFormModel(draft: draft, opened: opened, eventID: "old", gameID: Self.rift)
            #expect(edit.save(model))
            #expect(model.library.event(game: Self.rift, id: "old")?.fee == "€7")
            #expect(model.library.events(game: Self.rift).count == 1)
            await model.library.flush()
        }
    }

    /// Tonight's deck chosen, last week's link pasted: the deck as it was played stays.
    @Test(arguments: [("2020-01-01", ""), ("2099-01-01", #","place":3"#)])
    func aDeckIsNotLaidOverAPlayedEvent(day: String, more: String) async throws {
        let model = try await model(Self.withDeck(day, more))
        let deckOnly = form(link(Self.first)) { $0.link = "" }
        deckOnly.draft.deck = .deck("d")
        deckOnly.setLink(link(Self.first), model: model)
        try await settled(deckOnly)
        #expect(model.eventSheet == nil && model.pendingEvent?.id == "old")
        let named = form("")
        named.draft.deck = .deck("d")
        named.draft.name = "Typed"
        named.setLink(link(Self.first), model: model)
        try await settled(named)
        guard case .form(let draft, "old", _, let opened?)? = model.eventSheet else { Issue.record("no form"); return }
        #expect(draft.deck == .kept && draft.name == "Typed" && draft.note == Self.alreadyThere)
        #expect(EventFormModel(draft: draft, opened: opened, eventID: "old", gameID: Self.rift).save(model))
        #expect(model.library.event(game: Self.rift, id: "old")?.deck?.id == "e")
    }

    @Test func aDeckIsLaidOverAnUpcomingEvent() async throws {
        let model = try await model(Self.withDeck("2099-01-01"))
        for (deck, id) in [("d", "d"), ("e", nil)] {
            model.eventSheet = nil
            let form = form("")
            form.draft.deck = .deck(deck)
            form.setLink(link(Self.first), model: model)
            try await settled(form)
            // The deck it follows already is no change.
            guard let id else { #expect(model.eventSheet == nil); continue }
            guard case .form(let draft, "old", _, _?)? = model.eventSheet else { Issue.record("no form"); return }
            #expect(draft.deck == .deck(id) && draft.note == Self.alreadyThere)
            #expect(model.library.event(game: Self.rift, id: "old")?.deck?.id == "e", "saved without a press")
        }
    }

    private func settled(_ form: EventFormModel) async throws {
        for _ in 0..<2_000 where form.isReading { try await Task.sleep(for: .milliseconds(5)) }
        #expect(!form.isReading, "still reading")
    }
}

/// The site: the fixtures' pages; "3" is one without a date, "2" is no event; "1" is no network; else the number is the status.
private actor FakePages {
    private(set) var asked: [URL] = []
    private(set) var waiting = 0
    private var isHeld = false

    func hold() { isHeld = true }
    func release() { isHeld = false }

    func data(from url: URL) async throws -> (Data, Int) {
        asked.append(url)
        waiting += 1
        // Not cancelled with its caller: an answer that comes anyway.
        while isHeld { await Task.yield() }
        waiting -= 1
        let id = url.lastPathComponent
        switch id {
        case "1": throw URLError(.timedOut)
        case "2": return (Data("<h1>Maintenance</h1>".utf8), 200)
        case "3":
            let page = try String(contentsOf: fixturesDirectory().appending(path: "event-100000000000000001.html"), encoding: .utf8)
            return (Data(page.replacing(#"\"date\":\"2026-12-28T17:00:00Z\",\"pricing\""#, with: #"\"pricing\""#).utf8), 200)
        default:
            if let status = Int(id), status < 600 { return (Data(), status) }
            return (try Data(contentsOf: fixturesDirectory().appending(path: "event-\(id).html")), 200)
        }
    }
}
extension FakePages: DataFetching {}

import Foundation
import Testing
@testable import TCGCollection2

@MainActor private final class EventsClock {
    /// Noon of 28 December 2026 in Istanbul.
    var date = Date(timeIntervalSince1970: 1_798_448_400)
    func nextDay() { date += 86_400 }
}

/// Events in the library. The owner's word: a deck in a past event stays as it was played, whatever happens to the live
/// deck later.
@MainActor struct UserLibraryEventsTests {
    private static let rift = "riftbound"
    private static let anger = DeckCard(cardKey: "anger", name: "Anger", section: "main", count: 2)
    private static let calm = DeckCard(cardKey: "calm", name: "Calm", section: "main", count: 1)
    private static let key = PrintingKey(productID: 7, finish: "Normal")

    private let clock = EventsClock()

    /// A library on a folder of its own with the deck "Wind" (2 Anger) and an event tonight played with it.
    private func library() async -> (lib: UserLibrary, deck: String, event: String) {
        let clock = clock
        var made = 0
        let lib = UserLibrary(folder: tempDir(), watcher: nil, now: { clock.date },
                              timeZone: TimeZone(identifier: "Europe/Istanbul")!, newID: { made += 1; return "id\(made)" })
        await lib.load()
        let deck = lib.addDeck(game: Self.rift, name: "Wind", format: "standard", cards: [Self.anger]) ?? ""
        let copy = lib.deck(game: Self.rift, id: deck).map { EventDeck($0) }
        let event = lib.addEvent(GameEvent(id: "draft", name: "Nexus Night", date: clock.date + 3_600, deck: copy, rounds: []),
                                 game: Self.rift) ?? ""
        return (lib, deck, event)
    }

    private func copy(_ lib: UserLibrary, _ event: String) -> EventDeck? { lib.event(game: Self.rift, id: event)?.deck }

    private func live(_ lib: UserLibrary, _ deck: String) -> EventDeck? {
        lib.deck(game: Self.rift, id: deck).map { EventDeck($0) }
    }

    private func addCalm(_ lib: UserLibrary, to deck: String) {
        lib.changeDeck(game: Self.rift, id: deck) { var deck = $0; deck.cards.append(Self.calm); return deck }
    }

    private func setAnger(_ count: Int, _ lib: UserLibrary, in deck: String) {
        lib.changeDeck(game: Self.rift, id: deck) {
            DeckRules.setting($0, count: count, cardKey: "anger", name: "Anger", section: "main")
        }
    }

    private func addRound(_ lib: UserLibrary, to event: String) {
        lib.changeEvent(game: Self.rift, id: event) { EventRules.setting($0, round: EventRound(id: "r1", result: .won)) }
    }

    private func undo(_ lib: UserLibrary) -> Bool { lib.undo(game: Self.rift) }
    private func redo(_ lib: UserLibrary) -> Bool { lib.redo(game: Self.rift) }
    private func undoName(_ lib: UserLibrary) -> String? { lib.undoName(game: Self.rift)?.menu }

    // MARK: Changing events

    @Test func anEventIsAddedChangedAndRemoved() async {
        let (lib, _, id) = await library()
        #expect(id == "id2")
        #expect(lib.events(game: Self.rift).map(\.id) == [id])
        #expect(undoName(lib) == "Add Nexus Night")
        #expect(lib.today == "2026-12-28")

        #expect(lib.changeEvent(game: Self.rift, id: id) { var event = $0; event.id = "other"; event.place = 2; return event })
        #expect(lib.event(game: Self.rift, id: id)?.place == 2)
        // An edit that changes nothing is not a refusal.
        let version = lib.version
        #expect(lib.changeEvent(game: Self.rift, id: id) { $0 })
        #expect(lib.version == version)

        lib.removeEvent(game: Self.rift, id: id)
        #expect(lib.events(game: Self.rift).isEmpty)
        #expect(undoName(lib) == "Delete Nexus Night")
        #expect(undo(lib) && lib.event(game: Self.rift, id: id)?.place == 2)
    }

    @Test func aChangeOfAnEventThatIsGoneIsRefused() async {
        let (lib, _, event) = await library()
        lib.removeEvent(game: Self.rift, id: event)
        let version = lib.version
        #expect(!lib.changeEvent(game: Self.rift, id: event) { var event = $0; event.name = "Other"; return event })
        #expect(lib.version == version)
    }

    @Test func nothingChangesBeforeTheFolderIsRead() {
        let lib = UserLibrary(folder: tempDir(), watcher: nil)
        let event = GameEvent(id: "e", name: "Nexus Night", date: clock.date, rounds: [])
        #expect(lib.addEvent(event, game: Self.rift) == nil)
        #expect(!lib.changeEvent(game: Self.rift, id: "e") { $0 })
    }

    @Test func anEventThatCannotBeReadIsCounted() async throws {
        let dir = tempDir()
        try Data(#"{"collection":[],"events":[{"id":"e"}],"version":1}"#.utf8).write(to: dir.appending(path: "riftbound.json"))
        let lib = UserLibrary(folder: dir, watcher: nil)
        #expect(lib.unreadableEvents(game: Self.rift) == 0)
        await lib.load()
        #expect(lib.unreadableEvents(game: Self.rift) == 1)
        #expect(lib.unreadableEvents(game: "yu-gi-oh") == 0)
    }

    // MARK: The deck's copy

    @Test func anUpcomingEventFollowsItsDeck() async {
        let (lib, deck, event) = await library()
        let before = copy(lib, event)
        addCalm(lib, to: deck)
        #expect(copy(lib, event)?.cards == [Self.anger, Self.calm])
        #expect(undoName(lib) == "Add Calm to Wind")
        #expect(undo(lib))
        #expect(copy(lib, event) == before && live(lib, deck) == before)
        #expect(undoName(lib) == "Add Nexus Night")
        #expect(redo(lib) && copy(lib, event) == live(lib, deck))
    }

    @Test func onlyTheEventsOfTheChangedDeckFollow() async {
        let (lib, deck, event) = await library()
        let other = lib.addDeck(game: Self.rift, name: "Cheap", format: "standard", cards: [Self.calm]) ?? ""
        let before = copy(lib, event)
        setAnger(5, lib, in: other)
        lib.changeDeck(game: Self.rift, id: other) { var deck = $0; deck.cards = []; return deck }
        #expect(copy(lib, event) == before)
        // Whether the deck is active is no part of the copy.
        lib.changeDeck(game: Self.rift, id: deck) { var deck = $0; deck.active = true; return deck }
        #expect(copy(lib, event) == before)
        lib.changeDeck(game: Self.rift, id: deck) { var deck = $0; deck.name = "Storm"; return deck }
        #expect(copy(lib, event)?.name == "Storm")
    }

    @Test func fastClicksStillMakeOneStep() async {
        let (lib, deck, event) = await library()
        let before = copy(lib, event)
        for count in 3...5 { setAnger(count, lib, in: deck) }
        #expect(undoName(lib) == "Add 3 Anger to Wind")
        #expect(copy(lib, event)?.cards.first?.count == 5)
        #expect(undo(lib) && copy(lib, event) == before)
        #expect(undoName(lib) == "Add Nexus Night")
        // One up and one down again is no step.
        setAnger(3, lib, in: deck)
        setAnger(2, lib, in: deck)
        #expect(undoName(lib) == "Add Nexus Night" && copy(lib, event) == before)
    }

    @Test func aRoundEndsTheFollowing() async {
        let (lib, deck, event) = await library()
        addRound(lib, to: event)
        let played = copy(lib, event)
        addCalm(lib, to: deck)
        lib.changeDeck(game: Self.rift, id: deck) { var deck = $0; deck.name = "Storm"; return deck }
        #expect(live(lib, deck)?.name == "Storm")
        #expect(copy(lib, event) == played)
        lib.removeDeck(game: Self.rift, id: deck)
        #expect(copy(lib, event) == played)
    }

    @Test func aPlaceEndsTheFollowing() async {
        let (lib, deck, event) = await library()
        lib.changeEvent(game: Self.rift, id: event) { var event = $0; event.place = 1; return event }
        let played = copy(lib, event)
        addCalm(lib, to: deck)
        #expect(copy(lib, event) == played)
    }

    @Test func theDayBeingOverEndsTheFollowing() async {
        let (lib, deck, event) = await library()
        clock.nextDay()
        let played = copy(lib, event)
        addCalm(lib, to: deck)
        #expect(copy(lib, event) == played && live(lib, deck) != played)
    }

    @Test func aDeletedDeckLeavesTheUpcomingCopy() async {
        let (lib, deck, event) = await library()
        let before = copy(lib, event)
        lib.removeDeck(game: Self.rift, id: deck)
        #expect(before != nil && copy(lib, event) == before)
    }

    /// The deck went on while the event did not follow it. Upcoming again, the event has the deck of now, in one step.
    @Test func anEventThatIsUpcomingAgainGetsTheDeckOfNow() async {
        let edits: [(String, (inout GameEvent) -> Void, (inout GameEvent) -> Void)] = [
            ("place", { $0.place = 1 }, { $0.place = nil }),
            ("round", { $0.rounds = [EventRound(id: "r", result: .won)] }, { $0.rounds = [] }),
            ("date", { $0.date -= 86_400 * 3 }, { $0.date += 86_400 * 3 }),
        ]
        for (name, play, unplay) in edits {
            let (lib, deck, event) = await library()
            func edit(_ change: (inout GameEvent) -> Void) {
                lib.changeEvent(game: Self.rift, id: event) { var event = $0; change(&event); return event }
            }
            edit(play)
            let played = copy(lib, event)
            addCalm(lib, to: deck)
            #expect(copy(lib, event) == played, "\(name)")
            edit(unplay)
            #expect(copy(lib, event) == live(lib, deck) && copy(lib, event) != played, "\(name)")
            #expect(undoName(lib) == "Change Nexus Night", "\(name)")
            #expect(undo(lib) && copy(lib, event) == played, "\(name)")
            #expect(redo(lib) && copy(lib, event) == live(lib, deck), "\(name)")
            // It follows again.
            setAnger(5, lib, in: deck)
            #expect(copy(lib, event) == live(lib, deck), "\(name)")
        }
    }

    // MARK: A copy the deck has left behind

    /// A library whose deck "Wind" a build without events changed on another device: the event's copy is the deck before that.
    private func staleLibrary() async throws -> (lib: UserLibrary, deck: String, event: String, stale: EventDeck?) {
        let (lib, deck, event) = await library(), stale = copy(lib, event)
        try await Self.oldBuildAddsCalm(to: deck, lib)
        #expect(copy(lib, event) == stale && live(lib, deck) != stale, "the read changed the copy")
        return (lib, deck, event, stale)
    }

    /// What a build that keeps `events` as it reads them writes.
    private static func oldBuildAddsCalm(to deck: String, _ lib: UserLibrary) async throws {
        await lib.flush()
        let url = try #require(lib.folder).appending(path: "riftbound.json")
        var file = try GameUserFile(data: Data(contentsOf: url))
        let i = try #require(file.decks.firstIndex { $0.id == deck })
        file.decks[i] = DeckRules.addingOne(file.decks[i], cardKey: "calm", name: "Calm", section: "main", productID: nil)
        try file.data().write(to: url)
        await lib.fileChanged(url)?.value
    }

    @Test func aRoundOrAPlaceFreezesTheDeckOfNowNotAStaleCopy() async throws {
        let plays: [(String, (inout GameEvent) -> Void)] = [
            ("round", { $0.rounds = [EventRound(id: "r", result: .won)] }), ("place", { $0.place = 1 }),
        ]
        for (name, play) in plays {
            let (lib, deck, event, stale) = try await staleLibrary(), now = live(lib, deck)
            lib.changeEvent(game: Self.rift, id: event) { var event = $0; play(&event); return event }
            #expect(copy(lib, event) == now, "\(name)")
            #expect(undoName(lib) == (name == "round" ? "Round 1 of Nexus Night" : "Change Nexus Night"))
            setAnger(5, lib, in: deck)
            #expect(copy(lib, event) == now, "\(name): a played deck changed")
            // Taken back the next day, the event is still the one played with that deck.
            clock.nextDay()
            #expect(undo(lib) && undo(lib) && copy(lib, event) == now && now != stale, "\(name)")
        }
    }

    @Test func anyChangeBringsAStaleCopyUpToDate() async throws {
        let (lib, deck, event, stale) = try await staleLibrary()
        lib.setCount(1, game: Self.rift, key: Self.key, name: "Anger")
        #expect(copy(lib, event) == live(lib, deck))
        #expect(undoName(lib) == "Add Anger")
        clock.nextDay()
        #expect(undo(lib) && copy(lib, event) == live(lib, deck) && copy(lib, event) != stale)
    }

    /// The deck goes in the very change that would bring the copy up to date.
    @Test func aDeletedDeckLeavesTheCopyOfItsLastState() async throws {
        let (lib, deck, event, _) = try await staleLibrary(), now = live(lib, deck)
        lib.removeDeck(game: Self.rift, id: deck)
        #expect(copy(lib, event) == now)
    }

    @Test func aChangeOfNothingLeavesAStaleCopy() async throws {
        let (lib, _, event, stale) = try await staleLibrary()
        let file = try #require(lib.folder).appending(path: "riftbound.json"), bytes = try Data(contentsOf: file), version = lib.version
        lib.setCount(0, game: Self.rift, key: Self.key, name: "Anger")
        #expect(lib.changeEvent(game: Self.rift, id: event) { $0 })
        await lib.flush()
        #expect(lib.version == version && copy(lib, event) == stale)
        #expect(try Data(contentsOf: file) == bytes)
    }

    /// "Change deck…", also to the deck the stale copy is of.
    @Test func aChosenDeckWinsOverTheDeckOfNow() async throws {
        for chooses in ["live", "other", "none"] {
            let (lib, deck, event, stale) = try await staleLibrary()
            let other = EventDeck(id: "d9", name: "Cheap", format: "standard", cards: [Self.calm])
            let chosen = chooses == "live" ? live(lib, deck) : chooses == "other" ? other : nil
            lib.changeEvent(game: Self.rift, id: event) { var event = $0; event.deck = chosen; return event }
            #expect(copy(lib, event) == chosen, "\(chooses)")
            #expect(undo(lib) && copy(lib, event) == stale, "\(chooses)")
        }
    }

    /// Played before the old build changed the deck.
    @Test func aPlayedCopyIsNotStale() async throws {
        let (lib, deck, event) = await library()
        addRound(lib, to: event)
        let played = copy(lib, event)
        try await Self.oldBuildAddsCalm(to: deck, lib)
        lib.setCount(1, game: Self.rift, key: Self.key, name: "Anger")
        #expect(copy(lib, event) == played && live(lib, deck) != played)
    }

    // MARK: Undo once the event is played

    @Test func anUndoTheNextDayLeavesThePlayedDeck() async {
        let (lib, deck, event) = await library()
        let first = live(lib, deck)
        addCalm(lib, to: deck)
        let played = copy(lib, event)
        clock.nextDay()
        #expect(undo(lib))
        #expect(live(lib, deck) == first && copy(lib, event) == played)
        #expect(redo(lib))
        #expect(live(lib, deck) == played && copy(lib, event) == played)
    }

    /// Undone before the event, made again after it: what was played is the deck without the change.
    @Test func aRedoTheNextDayLeavesThePlayedDeck() async {
        let (lib, deck, event) = await library()
        let played = copy(lib, event)
        addCalm(lib, to: deck)
        #expect(undo(lib))
        clock.nextDay()
        #expect(redo(lib))
        #expect(live(lib, deck) != played && copy(lib, event) == played)
    }

    @Test func changeDeckOnAPlayedEventCanBeUndone() async {
        let (lib, _, event) = await library()
        addRound(lib, to: event)
        let played = copy(lib, event)
        let other = EventDeck(id: "d9", name: "Cheap", format: "standard", cards: [Self.calm])
        #expect(lib.changeEvent(game: Self.rift, id: event) { var event = $0; event.deck = other; return event })
        #expect(copy(lib, event) == other)
        #expect(undo(lib) && copy(lib, event) == played)
        #expect(redo(lib) && copy(lib, event) == other)
    }

    /// The steps around a deck's change hold the copy of their moment. They are not about the deck, so they must not bring
    /// that copy back once the event is played.
    @Test func otherStepsUndoneTheNextDayLeaveThePlayedDeck() async {
        let (lib, deck, event) = await library()
        lib.setCount(1, game: Self.rift, key: Self.key, name: "Anger")
        addCalm(lib, to: deck)
        let played = copy(lib, event)
        clock.nextDay()
        #expect(undo(lib) && undo(lib))
        #expect(lib.count(game: Self.rift, key: Self.key) == 0)
        #expect(copy(lib, event) == played)
        #expect(redo(lib) && copy(lib, event) == played)
        #expect(redo(lib) && copy(lib, event) == played)
    }

    @Test func otherStepsRedoneTheNextDayLeaveThePlayedDeck() async {
        let (lib, deck, event) = await library()
        let played = copy(lib, event)
        addCalm(lib, to: deck)
        lib.setCount(1, game: Self.rift, key: Self.key, name: "Anger")
        #expect(undo(lib) && undo(lib))
        clock.nextDay()
        #expect(redo(lib) && copy(lib, event) == played)
        #expect(redo(lib) && copy(lib, event) == played)
        #expect(lib.count(game: Self.rift, key: Self.key) == 1)
    }

    /// "Change deck…" before the deck's change: its own undo still brings back the deck chosen first.
    @Test func changeDeckUnderAKeptCopyCanStillBeUndone() async {
        let (lib, deck, event) = await library()
        let first = EventDeck(id: "d9", name: "Cheap", format: "standard", cards: [Self.calm])
        let second = copy(lib, event)
        lib.changeEvent(game: Self.rift, id: event) { var event = $0; event.deck = first; return event }
        lib.changeEvent(game: Self.rift, id: event) { var event = $0; event.deck = second; return event }
        addCalm(lib, to: deck)
        let played = copy(lib, event)
        clock.nextDay()
        #expect(undo(lib) && copy(lib, event) == played)
        #expect(undo(lib) && copy(lib, event) == first)
        #expect(redo(lib) && copy(lib, event) == played)
    }

    /// A step that only put the copy to what is kept now does nothing any more; the ones under it can still be undone.
    @Test func aStepTheKeptCopyEmptiedDoesNotBlockTheOthers() async throws {
        let (lib, deck, event) = await library()
        let first = try #require(copy(lib, event))
        var second = first
        second.cards.append(Self.calm)
        for chosen in [second, first] {
            lib.changeEvent(game: Self.rift, id: event) { var event = $0; event.deck = chosen; return event }
        }
        addCalm(lib, to: deck)
        clock.nextDay()
        #expect(undo(lib) && copy(lib, event) == second)
        #expect(undo(lib) && copy(lib, event) == second)
        #expect(undo(lib) && copy(lib, event) == first)
        #expect(undoName(lib) == "Add Nexus Night")
    }

    /// Deleted after the deck's change, both undone once its day is over: it comes back and stays with what it was
    /// deleted with, also under the older step about something else.
    @Test func anEventDeletedAfterTheDeckChangeComesBackAsPlayed() async {
        let (lib, deck, event) = await library()
        let first = live(lib, deck)
        lib.setCount(1, game: Self.rift, key: Self.key, name: "Anger")
        addCalm(lib, to: deck)
        let played = copy(lib, event)
        lib.removeEvent(game: Self.rift, id: event)
        clock.nextDay()
        #expect(undo(lib) && copy(lib, event) == played)
        #expect(undo(lib) && live(lib, deck) == first && copy(lib, event) == played)
        #expect(undo(lib) && copy(lib, event) == played)
        #expect(lib.count(game: Self.rift, key: Self.key) == 0)
        #expect(redo(lib) && redo(lib) && copy(lib, event) == played)
        #expect(redo(lib) && lib.event(game: Self.rift, id: event) == nil)
        #expect(undo(lib) && copy(lib, event) == played)
    }

    // MARK: Random sequences

    private struct State: Equatable {
        var decks: [Deck]
        var rows: [CollectionRow]
    }

    /// The simple model: what was there before each step, and the event whose deck the step may change though it was
    /// played: chosen ("Change deck…"), or upcoming again.
    private struct ModelStep {
        var state: State
        var chosen: String?
    }

    /// One seeded sequence of changes, days, undos and redos; its first broken rule, with what led to it.
    private static func brokenRule(seed: UInt64) async -> String? {
        var random = SeededGenerator(state: seed), log: [String] = []
        let clock = EventsClock(), zone = TimeZone(identifier: "Europe/Istanbul")!
        var made = 0
        let folder = tempDir()
        defer { try? FileManager.default.removeItem(at: folder) }
        let lib = UserLibrary(folder: folder, watcher: nil, now: { clock.date }, timeZone: zone,
                              newID: { made += 1; return "id\(made)" })
        await lib.load()

        var undoable: [ModelStep] = [], redoable: [ModelStep] = []
        var gone: [String: EventDeck?] = [:]
        func state() -> State { State(decks: lib.decks(game: rift), rows: lib.rows(game: rift)) }
        func broken(_ rule: String) -> String { "seed \(seed), \(rule): \(log.joined(separator: " | "))" }

        // Changes, then a day that ends, then mostly undoing and redoing across it.
        let dayEnds = Int.random(in: 6..<16, using: &random)
        for turn in 0..<28 {
            clock.date += 2                                                  // no two changes are joined into one step
            // Mostly deck changes, steps about something else and undos; with no deck or no event, one is made first.
            var kind = Int.random(in: turn < dayEnds ? 0..<22 : 8..<34, using: &random)
            // A build without events changes a deck on another device: the copies stay behind, and the steps end.
            if turn > 2, turn < dayEnds, Int.random(in: 0..<6, using: &random) == 0, let deck = lib.decks(game: rift).randomElement(using: &random) {
                let events = lib.events(game: rift)
                do { try await oldBuildAddsCalm(to: deck.id, lib) } catch { return broken("\(error)") }
                log.append("old build \(deck.id)")
                if lib.events(game: rift) != events { return broken("a read changed an event") }
                (undoable, redoable) = ([], [])
            }
            if turn == dayEnds { kind = 18 }
            if lib.events(game: rift).isEmpty, kind < 20 { kind = 9 }
            if lib.decks(game: rift).isEmpty, kind < 20 { kind = 0 }
            let number = Int.random(in: 0...3, using: &random)
            let card = ["anger", "calm"].randomElement(using: &random)!
            let deck = lib.decks(game: rift).randomElement(using: &random)
            let event = lib.events(game: rift).randomElement(using: &random)
            let before = state(), events = lib.events(game: rift), version = lib.version
            func edit(_ change: (inout GameEvent) -> Void) {
                guard let event else { return }
                lib.changeEvent(game: rift, id: event.id) { var event = $0; change(&event); return event }
            }
            var chosen: String?
            var took: ModelStep?
            switch kind {
            case 0: lib.addDeck(game: rift, name: "Deck", format: "standard", cards: [anger])
            case 1..<6:
                if let deck {
                    lib.changeDeck(game: rift, id: deck.id) {
                        DeckRules.setting($0, count: number + 1, cardKey: card, name: card, section: "main")
                    }
                }
            case 6:
                if let deck, number == 0 { lib.removeDeck(game: rift, id: deck.id) }
            case 7, 8: lib.setCount(number, game: rift, key: key, name: "Anger")
            case 9:
                lib.addEvent(GameEvent(id: "draft", name: "Night", date: clock.date + Double(number) * 21_600,
                                       deck: deck.map { EventDeck($0) }, rounds: []), game: rift)
            case 10:
                if let event, number < 2 { lib.removeEvent(game: rift, id: event.id) }
            case 11: edit { $0 = EventRules.setting($0, round: EventRound(id: "r\(number)", result: .won)) }
            case 12: edit { $0.rounds = Array($0.rounds.dropLast()) }
            case 13: edit { $0.place = number == 0 ? nil : number }
            case 14, 15:
                chosen = event?.id
                edit { $0.deck = deck.map { EventDeck($0) } }
            case 16: edit { $0.name = "Night \(number)" }
            case 17: edit { $0.date = clock.date + Double(number - 1) * 86_400 }
            case 18:
                clock.nextDay()
            case 19..<28:
                guard lib.undoName(game: rift) != nil else { break }
                guard lib.undo(game: rift) else { return broken("an undo with a name failed") }
                guard let step = undoable.popLast() else { return broken("an undo the model lacks") }
                redoable.append(ModelStep(state: before, chosen: step.chosen))
                took = step
            default:
                guard lib.redoName(game: rift) != nil else { break }
                guard lib.redo(game: rift) else { return broken("a redo with a name failed") }
                guard let step = redoable.popLast() else { return broken("a redo the model lacks") }
                undoable.append(ModelStep(state: before, chosen: step.chosen))
                took = step
            }
            log.append("\(kind) \(number) \(card) \(deck?.id ?? "-") \(event?.id ?? "-")")

            if let took {
                chosen = took.chosen
                if state() != took.state { return broken("decks or owned rows are not the model's") }
            } else if lib.version != version {
                undoable.append(ModelStep(state: before, chosen: chosen))
                redoable = []
            }

            let after = lib.events(game: rift)
            func isPlayed(_ event: GameEvent) -> Bool { !EventRules.followsDeck(event, today: lib.today, in: zone) }
            if [11, 12, 13, 17].contains(kind), let event, isPlayed(event), let new = after.first(where: { $0.id == event.id }),
               !isPlayed(new), let live = lib.decks(game: rift).first(where: { $0.id == event.deck?.id }) {
                if new.deck != EventDeck(live) { return broken("\(event.id) is upcoming again with an old deck") }
                chosen = event.id
                if lib.version != version { undoable[undoable.count - 1].chosen = chosen }
            }
            for old in events {
                // What an upcoming event is played with if this change ends its following.
                let live = before.decks.first { $0.id == old.deck?.id }.map { EventDeck($0) }
                guard let new = after.first(where: { $0.id == old.id }) else {
                    gone[old.id] = isPlayed(old) ? old.deck : live ?? old.deck
                    continue
                }
                if took == nil, lib.version != version, chosen != old.id, !isPlayed(old), let live {
                    let now = lib.decks(game: rift).first { $0.id == old.deck?.id }.map { EventDeck($0) }
                    if new.deck != (isPlayed(new) ? live : now ?? live) { return broken("\(old.id) has a stale copy") }
                }
                if isPlayed(old), old.deck != new.deck, chosen != old.id { return broken("\(old.id)'s played deck changed") }
            }
            for new in after where !events.contains(where: { $0.id == new.id }) {
                if let had = gone[new.id], isPlayed(new), new.deck != had {
                    return broken("\(new.id) came back with another deck")
                }
            }
        }
        await lib.flush()
        return nil
    }

    /// `TEST_RUNNER_TCG_UNDO_SEQUENCES=<n>` runs more of them.
    @Test func randomChangesUndosAndDaysLeavePlayedDecks() async {
        let sequences = ProcessInfo.processInfo.environment["TCG_UNDO_SEQUENCES"].flatMap(UInt64.init) ?? 300
        var found: [String] = []
        for seed in 0..<sequences {
            if let broken = await Self.brokenRule(seed: seed) { found.append(broken) }
        }
        #expect(found.isEmpty, "\(found.count) of \(sequences) sequences; the shortest: \(found.min { $0.count < $1.count } ?? "")")
    }

    // MARK: Midnight

    /// An app left open: what reads the day is drawn again once it is another one, and nothing is written.
    @Test func aNewDayIsSeen() async throws {
        let (lib, _, event) = await library()
        await lib.flush()
        let file = try #require(lib.folder).appending(path: "riftbound.json"), before = try Data(contentsOf: file), version = lib.version
        nonisolated(unsafe) var drawn = 0
        func isPlayed() -> Bool {
            withObservationTracking {
                lib.event(game: Self.rift, id: event).map { EventRules.isPlayed($0, today: lib.today, in: lib.timeZone) } ?? false
            } onChange: { drawn += 1 }
        }
        #expect(!isPlayed())
        lib.noteDay()
        #expect(drawn == 0, "drawn again on the same day")
        clock.nextDay()
        lib.noteDay()
        #expect(drawn == 1, "the day changed and nothing was drawn")
        #expect(isPlayed())
        await lib.flush()
        #expect(try Data(contentsOf: file) == before); #expect(lib.version == version)
    }

    // MARK: The profile

    @Test func theShownNameComesFromTheOtherGames() async {
        let (lib, _, _) = await library()
        #expect(lib.shownName(game: Self.rift) == nil)
        lib.setMe(Me(name: "Alp", picture: 7, playerID: "123"), game: "yu-gi-oh")
        lib.setMe(Me(name: "Late"), game: "cyberpunk")
        lib.setMe(Me(name: "  "), game: "magic-the-gathering")
        #expect(lib.shownName(game: Self.rift) == "Alp")
        #expect(lib.me(game: Self.rift) == Me())
        lib.setMe(Me(name: "Eren"), game: Self.rift)
        #expect(lib.shownName(game: Self.rift) == "Eren")
        // Never its own: the hint of an empty name in "Edit".
        #expect(lib.otherName(game: Self.rift) == "Alp")
        #expect(lib.otherName(game: "yu-gi-oh") == "Eren")
        #expect(undoName(lib) == "Change Profile")
        #expect(undo(lib) && lib.shownName(game: Self.rift) == "Alp")
    }
}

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
        #expect(undoName(lib) == "Change Profile")
        #expect(undo(lib) && lib.shownName(game: Self.rift) == "Alp")
    }
}

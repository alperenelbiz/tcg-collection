import Foundation
import Testing
@testable import TCGCollection2

/// What a profile shows of a game, and what its "Edit" writes.
struct ProfileTests {
    private static let zone = TimeZone(identifier: "UTC")!
    private static let today = "2026-12-28"

    private static func legend(_ name: String) -> Legend {
        let record = product(name: name, cardType: "Legend")
        return Legend(id: record.searchKey, name: record.cardName, domains: [], product: record)
    }

    private static let jinx = legend("Jinx, Loose Cannon")
    private static let burn = Deck(id: "burn", name: "Kai'Sa Burn", format: "standard", active: true, cards: [])

    private static func event(_ id: String, daysFromToday days: Int, deck: Deck? = burn, place: Int? = nil, players: Int? = nil,
                              _ rounds: [EventRound] = []) -> GameEvent {
        // 2026-12-28 15:00 UTC.
        GameEvent(id: id, name: id, date: Date(timeIntervalSince1970: 1_798_470_000 + Double(days) * 86_400), place: place,
                  players: players, deck: deck.map { EventDeck($0) }, rounds: rounds)
    }

    private static func round(_ id: String, _ result: RoundResult, against legend: Legend? = nil) -> EventRound {
        EventRound(id: id, result: result, opponent: legend.map { Opponent(cardKey: $0.id, name: $0.name) })
    }

    private static let gone = Deck(id: "gone", name: "Viktor Control", format: "standard", active: false, cards: [])
    private static let events = [
        event("Later", daysFromToday: 20), event("Next", daysFromToday: 12),
        event("Nexus Night", daysFromToday: -1, place: 4, players: 16,
              [round("1", .won, against: jinx), round("2", .lost, against: jinx), round("3", .bye)]),
        event("Skirmish", daysFromToday: -9, deck: gone, place: 3, players: 22, [round("4", .draw, against: jinx)]),
    ]

    private static func facts(_ game: String, profile: GameProfile = .all, me: Me = .init(), name: String? = "Sam",
                              events: [GameEvent] = events, decks: [Deck] = [burn], legends: [Legend] = [jinx], cards: Int = 0,
                              missing: [String: Int] = [:], locked: String? = nil) -> ProfileFacts {
        ProfileFacts(game: Games.game(game)!, profile: profile, me: me, name: name, events: events, decks: decks, legends: legends,
                     cards: cards, missing: missing, today: today, zone: zone, locked: locked)
    }

    @Test func aPlayersRiftboundHasItsEvents() {
        let facts = Self.facts("riftbound")
        #expect(facts.name == "Sam")
        #expect(facts.record?.text == "2–1–1")
        #expect(facts.events == 2)
        #expect(facts.best?.place == 3); #expect(facts.best?.players == 22)
        #expect(facts.next?.id == "Next")
        #expect(facts.upcoming.map(\.id) == ["Next", "Later"] && facts.played.map(\.id) == ["Nexus Night", "Skirmish"])
        #expect(facts.matchups.map(\.title) == ["Jinx"])
        #expect(facts.matchups.first?.record.text == "1–1–1")
        #expect(facts.playedDecks.map(\.id) == ["burn", "gone"])
        #expect(facts.playedDecks.map(\.isGone) == [false, true])
        #expect(facts.ownDecks.isEmpty)
        #expect(facts.line.map(\.text) == ["2–1–1 record", "2 events", "best 3rd of 22"])
        #expect(!facts.saysNoEvents)
    }

    /// "Deck Kai'Sa Burn": only the rounds played with it.
    @Test func theMatchupsOfOneDeck() {
        let facts = Self.facts("riftbound")
        #expect(facts.matchups(deck: "burn").map(\.record.text) == ["1–1–0"])
        #expect(facts.matchups(deck: "gone").map(\.record.text) == ["0–0–1"])
        #expect(facts.matchups(deck: "never").isEmpty)
    }

    @Test func withoutThePlayerRoleOnlyTheName() {
        let facts = Self.facts("riftbound", profile: GameProfile(player: false), cards: 312)
        #expect(facts.name == "Sam")
        #expect(facts.record == nil); #expect(facts.best == nil); #expect(facts.next == nil); #expect(facts.events == 0)
        #expect(facts.matchups.isEmpty); #expect(facts.playedDecks.isEmpty); #expect(facts.ownDecks.isEmpty)
        #expect(facts.line.isEmpty)
        #expect(!facts.saysNoEvents)
    }

    /// Before the catalog has given its legends, a name would be half made.
    @Test func noMatchupBeforeTheLegends() {
        let facts = Self.facts("riftbound", legends: [])
        #expect(facts.matchups.isEmpty)
        #expect(facts.record?.text == "2–1–1")
    }

    @Test func anotherGameHasItsCardsAndDecks() {
        let mix = Deck(id: "mix", name: "Mix", format: "standard", active: true, cards: [
            DeckCard(cardKey: "a", name: "A", section: "main", count: 61), DeckCard(cardKey: "b", name: "B", section: "extra", count: 3)])
        // Its file may hold events: they are Riftbound's only.
        let facts = Self.facts("yu-gi-oh", decks: [mix], cards: 312, missing: ["mix": 3])
        #expect(facts.line.map(\.text) == ["Yu-Gi-Oh!", "312 cards", "1 deck"])
        #expect(facts.ownDecks.map(\.countText) == ["64 cards"])
        #expect(facts.ownDecks.map(\.missingText) == ["3 missing"])
        #expect(facts.record == nil); #expect(facts.next == nil); #expect(facts.matchups.isEmpty); #expect(facts.playedDecks.isEmpty)
        #expect(!facts.saysNoEvents)
        let one = Self.facts("yu-gi-oh", decks: [mix, mix], cards: 1)
        #expect(one.line.map(\.text) == ["Yu-Gi-Oh!", "1 card", "2 decks"])
        #expect(one.ownDecks.map(\.missingText) == [nil, nil])
        #expect(Self.facts("magic-the-gathering", decks: [], cards: 1284).line.map(\.text) == ["Magic: The Gathering", "1,284 cards", "0 decks"])
        // Without the Player role no word of decks.
        let collector = Self.facts("yu-gi-oh", profile: GameProfile(player: false), decks: [mix], cards: 312)
        #expect(collector.line.map(\.text) == ["Yu-Gi-Oh!", "312 cards"])
        #expect(collector.ownDecks.isEmpty)
    }

    /// Its counts are not known: "0 cards" would not be true.
    @Test func aLockedGameHasNoNumbers() {
        let locked = Self.facts("yu-gi-oh", locked: "Reading your collection…")
        #expect(locked.line.map(\.text) == ["Yu-Gi-Oh!"])
        #expect(locked.ownDecks.isEmpty)
        #expect(locked.locked == "Reading your collection…")
        #expect(Self.facts("yu-gi-oh").locked == nil)
        // Riftbound says it in place of "No events yet."
        let riftbound = Self.facts("riftbound", events: [], locked: "Reading your collection…")
        #expect(riftbound.locked == nil && riftbound.saysNoEvents)
    }

    /// Another game or no Player role: an open matchup is gone, a page of Settings stays.
    @Test func whatStaysOpenInTheProfile() {
        #expect(ProfileRoute.kept([.matchup(MatchupRoute(id: "jinx", deck: nil))]).isEmpty)
        #expect(ProfileRoute.kept([.settings(.games)]) == [.settings(.games)])
        #expect(ProfileRoute.kept([]).isEmpty)
    }

    @Test func withoutANameItSaysProfile() {
        #expect(Self.facts("riftbound", name: nil).name == "Profile")
        #expect(Self.facts("cyberpunk", name: nil).name == "Profile")
    }

    @Test func aProfileWithoutEventsSaysSo() {
        let empty = Self.facts("riftbound", name: nil, events: [])
        #expect(empty.saysNoEvents && empty.asksForMe)
        #expect(empty.line.isEmpty)
        #expect(!Self.facts("riftbound", name: "Sam", events: []).asksForMe)
        #expect(!Self.facts("riftbound", me: Me(playerID: "Sam#0000"), name: nil, events: []).asksForMe)
        // One to come is an event, but there is nothing to count yet.
        let upcoming = Self.facts("riftbound", events: [Self.event("Next", daysFromToday: 0)])
        #expect(!upcoming.saysNoEvents && upcoming.next?.id == "Next" && upcoming.record == nil && upcoming.line.isEmpty)
    }

    @Test func thePlayerIDsLabels() {
        #expect(ProfileFacts.idLabel(game: "riftbound", inForm: false) == "Riot ID")
        #expect(ProfileFacts.idLabel(game: "yu-gi-oh", inForm: false) == "ID")
        #expect(ProfileFacts.idLabel(game: "yu-gi-oh", inForm: true) == "Player ID")
    }

    @Test func theSquaresAreSpoken() {
        #expect(ResultSquares.spoken([.won, .lost, .draw]) == "won, lost, draw")
    }

    @Test func theNextEventsDay() {
        #expect(EventTexts.weekday(Self.event("Next", daysFromToday: 12).date, in: Self.zone) == "Saturday 15:00")
    }

    @Test func theFoldersPlace() {
        let drive = UserFolder.place("/private/var/mobile/Library/Mobile Documents/com~apple~CloudDocs/Games/TCG Collection")
        #expect(drive?.short == "iCloud Drive"); #expect(drive?.long == "iCloud Drive / Games / TCG Collection")
        let other = UserFolder.place("/tmp/cards/user")
        #expect(other?.short == "user"); #expect(other?.long == "/tmp/cards/user")
        #expect(UserFolder.place(nil) == nil)
    }

    // MARK: Edit

    @Test func onlyChangedFieldsAreWritten() {
        let opened = MeDraft(Me(name: "Sam", picture: 7, playerID: "Sam#0000"))
        var draft = opened
        draft.name = " Robin "
        // Meanwhile another device changed the rest.
        let now = Me(name: "Sam", picture: 9, playerID: "Sam#1111")
        #expect(draft.changing(now, from: opened) == Me(name: "Robin", picture: 9, playerID: "Sam#1111"))
        #expect(opened.changing(now, from: opened) == now)
        draft = opened
        draft.name = "  "; draft.picture = nil; draft.playerID = ""
        #expect(draft.changing(now, from: opened) == Me())
    }

    @Test func aNameAndAnIDEndAfterThirtyCharacters() {
        #expect(MeDraft.limited(String(repeating: "é", count: 31)) == String(repeating: "é", count: 30))
        #expect(MeDraft.limited("Sam") == "Sam")
    }
}

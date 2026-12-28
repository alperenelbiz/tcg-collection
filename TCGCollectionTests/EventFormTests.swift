import Foundation
import Testing
@testable import TCGCollection2

struct EventFormTests {
    private static let zone = TimeZone(identifier: "Europe/Istanbul")!
    private func date(_ text: String) throws -> Date { try Date(text, strategy: .iso8601) }

    private func draft() throws -> EventDraft {
        var draft = EventDraft()
        draft.name = "  Nexus Night \n"
        draft.date = try date("2026-12-28T17:00:42Z")
        return draft
    }

    @Test func anEventNeedsANameAndADate() throws {
        var draft = try draft()
        #expect(draft.event(id: "e", deck: nil) != nil)
        draft.name = " \n"
        #expect(draft.event(id: "e", deck: nil) == nil)
        draft.name = "A"
        draft.date = nil
        #expect(draft.event(id: "e", deck: nil) == nil)
    }

    @Test func textsAreTrimmedAndBlankOnesAreNone() throws {
        var draft = try draft()
        draft.store = " Demo Cards "
        draft.address = "  "
        draft.format = "Constructed, 1v1"
        draft.fee = ""
        draft.bestOf = 3
        draft.plannedRounds = 4
        draft.linkID = "117"
        draft.deck = .deck("d")
        let deck = Deck(id: "d", name: "Wind", format: "standard", active: true, cards: [])
        let event = try #require(draft.event(id: "e", deck: deck))
        #expect(event == GameEvent(id: "e", name: "Nexus Night", date: try date("2026-12-28T17:00:00Z"), store: "Demo Cards",
                                   format: "Constructed, 1v1", linkID: "117", bestOf: 3, plannedRounds: 4, deck: EventDeck(deck), rounds: []))
    }

    @Test func plannedRoundsAreOneToTwenty() throws {
        var draft = try draft()
        for (rounds, taken) in [(0, nil), (1, 1), (20, 20), (21, nil)] as [(Int, Int?)] {
            draft.plannedRounds = rounds
            #expect(draft.event(id: "e", deck: nil)?.plannedRounds == taken)
        }
        #expect(EventDraft.number("4 rounds", most: 20, else: nil) == 4)
        #expect(EventDraft.number("", most: 20, else: 4) == nil)
        #expect(EventDraft.number("21", most: 20, else: 2) == 2)
        #expect(EventDraft.number("0", most: 20, else: nil) == nil)
    }

    /// An edit keeps what the form does not show, and the deck's copy while its choice is untouched.
    @Test func anEditKeepsTheRest() throws {
        let copy = EventDeck(id: "d", name: "As played", format: "standard", cards: [])
        let event = GameEvent(id: "e", name: "Old", date: try date("2026-12-28T17:00:42Z"), type: "Nexus Night", linkID: "9", notes: "N",
                              place: 4, players: 16, deck: copy, rounds: [EventRound(id: "r", result: .won)])
        let opened = EventDraft(event)
        var draft = opened
        #expect(draft.deck == .kept)
        #expect(draft.changing(event, from: opened, deck: nil) == event, "nothing changed, not even the seconds")
        draft.name = "New"
        var renamed = event
        renamed.name = "New"
        #expect(draft.changing(event, from: opened, deck: nil) == renamed)
        draft.deck = .none
        #expect(draft.changing(event, from: opened, deck: nil)?.deck == nil)
        let live = Deck(id: "d", name: "Live", format: "standard", active: true, cards: [])
        draft.deck = .deck("d")
        #expect(draft.changing(event, from: opened, deck: live)?.deck == EventDeck(live))
        #expect(draft.changing(event, from: opened, deck: nil)?.deck == copy, "the chosen deck is gone")
    }

    /// What another device wrote while the form was open stays, but for the fields changed here.
    @Test func anEditWritesOnlyWhatWasChanged() throws {
        var event = GameEvent(id: "e", name: "Night", date: try date("2026-12-28T17:00:00Z"), plannedRounds: 30, rounds: [])
        let opened = EventDraft(event)
        var draft = opened
        draft.fee = "€7"
        event.deck = EventDeck(id: "d", name: "Theirs", format: "standard", cards: [])
        event.address = "Musterdorf"
        event.date += 3_600
        var paid = event
        paid.fee = "€7"
        #expect(draft.changing(event, from: opened, deck: nil) == paid)
        draft.fee = ""
        draft.plannedRounds = nil
        #expect(draft.changing(paid, from: EventDraft(paid), deck: nil)?.fee == nil)
        #expect(draft.changing(event, from: opened, deck: nil)?.plannedRounds == nil)
    }

    @Test func theNextFullHourIsToday() throws {
        #expect(EventDraft.nextHour(try date("2026-12-28T12:10:00Z"), in: Self.zone) == (try date("2026-12-28T13:00:00Z")))
        #expect(EventDraft.nextHour(try date("2026-12-28T12:00:00Z"), in: Self.zone) == (try date("2026-12-28T13:00:00Z")))
        // 23:30 in Istanbul.
        #expect(EventDraft.nextHour(try date("2026-12-28T20:30:00Z"), in: Self.zone) == (try date("2026-12-28T20:00:00Z")))
    }

    @Test func aPlaceIsWithinTheNumberOfPlayers() {
        #expect(PlaceDraft(place: 4, players: 16).isValid)
        #expect(PlaceDraft(place: 16, players: 16).isValid)
        #expect(!PlaceDraft(place: 17, players: 16).isValid)
        #expect(PlaceDraft(place: 17, players: nil).isValid)
        #expect(PlaceDraft(place: nil, players: 16).isValid && PlaceDraft(place: nil, players: nil).isValid)
    }

    // MARK: Texts

    @Test func swissStandsAtTheRounds() {
        #expect(EventTexts.format("Constructed, 1v1, Swiss") == ("Constructed, 1v1", "Swiss"))
        #expect(EventTexts.format("swiss") == (nil, "swiss"))
        #expect(EventTexts.format("Swiss, 1v1") == ("Swiss, 1v1", nil))
        #expect(EventTexts.format(nil) == (nil, nil))
        #expect(EventTexts.roundsKind(format: "1v1, Swiss", bestOf: 1) == "Swiss, best of 1")
        #expect(EventTexts.roundsKind(format: "1v1", bestOf: 3) == "Best of 3")
        #expect(EventTexts.roundsKind(format: nil, bestOf: nil) == nil)
    }

    @Test func daysAndTimes() throws {
        let day = try date("2027-01-09T12:00:00Z")
        #expect(EventTexts.day(day, today: "2026-12-28", in: Self.zone) == "Jan 9")
        #expect(EventTexts.day(day, today: "2028-01-01", in: Self.zone) == "Jan 9, 2027")
        #expect(EventTexts.fullDay(day, in: Self.zone) == "Jan 9, 2027")
        #expect(EventTexts.time(day, in: Self.zone) == "15:00")
        #expect(EventTexts.month(day, in: Self.zone) == "JAN" && EventTexts.dayNumber(day, in: Self.zone) == "9")
    }

    @Test func countsInWords() {
        #expect(EventTexts.rounds(2, of: 3) == "2 of 3")
        #expect(EventTexts.rounds(2, of: nil) == "2")
        #expect(EventTexts.cards(1) == "1 card" && EventTexts.cards(66) == "66 cards")
        #expect(EventTexts.unreadable(0) == nil && EventTexts.unreadable(1) == "1 event cannot be read.")
        #expect(EventTexts.unreadable(2) == "2 events cannot be read.")
    }

    /// A round shows the legend once the catalog knows it, else the name as saved.
    @Test func anOpponentIsShownAsTheLegend() {
        let plain = product(id: 1, name: "Viktor, Herald of the Arcane")
        let viktor = Legend(id: "viktor herald of the arcane", name: "Viktor, Herald of the Arcane", domains: [.mind, .order], product: plain)
        func shown(_ opponent: Opponent?, _ legends: [Legend], result: RoundResult = .won) -> (name: String?, domains: [Domain]) {
            EventTexts.opponent(EventRound(id: "r", result: result, opponent: opponent), legends: legends)
        }
        let saved = Opponent(cardKey: viktor.id, name: viktor.name)
        #expect(shown(saved, [viktor]) == ("Viktor", [.mind, .order]))
        #expect(shown(saved, []) == (viktor.name, []))
        #expect(shown(Opponent(name: "viktor"), [viktor]) == ("Viktor", [.mind, .order]))
        #expect(shown(Opponent(name: "Somebody"), [viktor]) == ("Somebody", []))
        #expect(shown(nil, [viktor]) == (nil, []))
        #expect(shown(saved, [viktor], result: .bye) == ("Bye", []))
    }

    /// The round button is the page's main action while rounds are still to come.
    @Test func addRoundIsMainWhileRoundsAreMissing() {
        #expect(EventTexts.wantsRound(2, of: 3) && EventTexts.wantsRound(5, of: nil))
        #expect(!EventTexts.wantsRound(3, of: 3) && !EventTexts.wantsRound(4, of: 3))
    }
}

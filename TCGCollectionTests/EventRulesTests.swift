import Foundation
import Testing
@testable import TCGCollection2

struct EventRulesTests {
    private static let today = "2026-12-28"
    private static let zone = TimeZone(identifier: "Europe/Istanbul")!

    private func date(_ text: String) throws -> Date { try Date(text, strategy: .iso8601) }

    private func event(id: String = "e", _ text: String, place: Int? = nil, rounds: [EventRound] = []) throws -> GameEvent {
        GameEvent(id: id, name: "Nexus Night", date: try date(text), place: place, rounds: rounds)
    }

    private func isPlayed(_ event: GameEvent) -> Bool { EventRules.isPlayed(event, today: Self.today, in: Self.zone) }
    private func follows(_ event: GameEvent) -> Bool { EventRules.followsDeck(event, today: Self.today, in: Self.zone) }

    @Test func theDayIsTheDevicesDay() throws {
        let late = try date("2026-12-27T22:30:00Z")
        #expect(EventRules.day(late, in: Self.zone) == "2026-12-28")
        #expect(EventRules.day(late, in: .gmt) == "2026-12-27")
    }

    /// The strings the `DateFormatter` this replaced gave.
    @Test(arguments: ["Europe/Istanbul", "America/New_York", "Pacific/Kiritimati", "Asia/Kathmandu", "GMT"])
    func theDayIsTheOneADateFormatterGives(_ name: String) throws {
        let zone = try #require(TimeZone(identifier: name))
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = zone
        formatter.dateFormat = "yyyy-MM-dd"
        let instants = try ["2026-12-27T20:59:59Z", "2026-12-27T21:00:00Z", "2026-12-31T23:59:59Z",
                            "2027-01-01T04:59:59Z", "2026-03-08T07:00:00Z", "2028-02-29T12:00:00Z"].map(date)
        for instant in instants + [instants[0] + 0.999, .distantPast, .distantFuture] {
            #expect(EventRules.day(instant, in: zone) == formatter.string(from: instant), "\(instant) in \(name)")
        }
    }

    @Test func shortlyBeforeMidnightInIstanbulIsStillThatDay() throws {
        #expect(EventRules.day(try date("2026-12-28T20:59:59Z"), in: Self.zone) == "2026-12-28")
        #expect(EventRules.day(try date("2026-12-28T21:00:00Z"), in: Self.zone) == "2026-12-29")
    }

    @Test func anEventIsPlayedWithARoundOrOnceItsDayIsOver() throws {
        // Half past one in the night of the 28th in Istanbul.
        let night = try event("2026-12-27T22:30:00Z")
        #expect(!isPlayed(night) && follows(night))
        #expect(EventRules.isPlayed(night, today: "2026-12-29", in: Self.zone))
        #expect(!EventRules.followsDeck(night, today: "2026-12-29", in: Self.zone))

        let withRound = try event("2026-12-28T17:00:00Z", rounds: [EventRound(id: "r", result: .bye)])
        #expect(isPlayed(withRound) && !follows(withRound))
        let withPlace = try event("2026-12-28T17:00:00Z", place: 3)
        #expect(!isPlayed(withPlace) && !follows(withPlace))
    }

    /// Upcoming again: the copy is the deck of today, unless the edit chose one or the deck is gone.
    @Test func anEventThatFollowsAgainGetsTheDeckOfNow() throws {
        let old = EventDeck(id: "d", name: "Old", format: "standard", cards: [])
        let live = Deck(id: "d", name: "Now", format: "standard", active: true, cards: [])
        func again(_ before: GameEvent, _ after: GameEvent, live: Deck?) -> EventDeck? {
            EventRules.followingAgain(after, from: before, live: live, today: Self.today, in: Self.zone).deck
        }
        var upcoming = try event("2026-12-28T17:00:00Z")
        upcoming.deck = old
        var (over, placed, withRound) = (upcoming, upcoming, upcoming)
        over.date = try date("2026-12-20T17:00:00Z")
        placed.place = 1
        withRound.rounds = [EventRound(id: "r", result: .won)]
        for before in [over, placed, withRound] {
            #expect(again(before, upcoming, live: live) == EventDeck(live))
            #expect(again(before, upcoming, live: nil) == old)
            #expect(again(before, before, live: live) == old)
            var other = upcoming
            other.deck = EventDeck(id: "x", name: "Other", format: "standard", cards: [])
            #expect(again(before, other, live: Deck(id: "x", name: "Now", format: "standard", active: true, cards: [])) == other.deck)
            other.deck = nil
            #expect(again(before, other, live: live) == nil)
        }
        #expect(again(upcoming, upcoming, live: live) == old, "it followed before too")
    }

    @Test func upcomingIsSoonestFirstAndPlayedNewestFirst() throws {
        let round = [EventRound(id: "r", result: .won)]
        let events = [
            try event(id: "u3", "2027-01-05T17:00:00Z"), try event(id: "p1", "2026-12-01T17:00:00Z"),
            try event(id: "u2", "2026-12-28T17:00:00Z"), try event(id: "p3", "2026-12-20T17:00:00Z"),
            try event(id: "u1", "2026-12-28T17:00:00Z"), try event(id: "p2", "2026-12-20T17:00:00Z"),
            try event(id: "p4", "2026-12-28T17:00:00Z", rounds: round),
        ]
        let sorted = EventRules.sorted(events, today: Self.today, in: Self.zone)
        #expect(sorted.upcoming.map(\.id) == ["u1", "u2", "u3"])
        #expect(sorted.played.map(\.id) == ["p4", "p2", "p3", "p1"])
    }

    @Test func aRoundIsReplacedByItsIdElseAppended() throws {
        let start = try event("2026-12-28T17:00:00Z")
        let two = EventRules.setting(EventRules.setting(start, round: EventRound(id: "a", result: .won)),
                                     round: EventRound(id: "b", result: .lost))
        #expect(two.rounds.map(\.id) == ["a", "b"])
        let changed = EventRules.setting(two, round: EventRound(id: "a", result: .draw))
        #expect(changed.rounds == [EventRound(id: "a", result: .draw), EventRound(id: "b", result: .lost)])
        #expect(EventRules.removing(changed, round: "a").rounds.map(\.id) == ["b"])
        #expect(EventRules.removing(changed, round: "gone") == changed)
    }
}

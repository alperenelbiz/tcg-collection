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

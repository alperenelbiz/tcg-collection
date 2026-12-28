import Foundation
import Testing
@testable import TCGCollection2

struct EventStatsTests {
    private static func legend(_ name: String) -> Legend {
        let record = product(name: name, cardType: "Legend")
        return Legend(id: record.searchKey, name: record.cardName, domains: [], product: record)
    }

    private let jinx = legend("Jinx, Loose Cannon")
    private let darius = legend("Darius, Hand of Noxus")
    private var legends: [Legend] { [jinx, darius] }

    private func day(_ day: Int) -> Date {
        Date(timeIntervalSince1970: 1_796_601_600 + Double(day - 7) * 86_400)     // 2026-12-07
    }

    private func round(_ id: Int, _ result: RoundResult, _ opponent: String? = nil, key: String? = nil,
                       first: Bool? = nil) -> EventRound {
        EventRound(id: "r\(id)", result: result, opponent: opponent.map { Opponent(cardKey: key, name: $0) },
                   wentFirst: first)
    }

    private func deck(_ id: String, _ name: String) -> EventDeck {
        EventDeck(id: id, name: name, format: "standard", cards: [])
    }

    private func event(_ id: String, _ date: Int, deck: EventDeck? = nil, place: Int? = nil, players: Int? = nil,
                       _ rounds: [EventRound] = []) -> GameEvent {
        GameEvent(id: id, name: id, date: day(date), place: place, players: players, deck: deck, rounds: rounds)
    }

    /// The numbers of the pictures: four events, `9–5–1`.
    private var season: [GameEvent] {
        let burn = deck("burn", "Kai'Sa Burn"), control = deck("control", "Viktor Control")
        let j = jinx.name, jk = jinx.id, d = darius.name, dk = darius.id
        return [
            event("a", 7, deck: control, place: 11, players: 16, [
                round(1, .won, d, key: dk), round(2, .lost, j, key: jk, first: false), round(3, .lost),
            ]),
            event("b", 12, deck: burn, place: 4, players: 16, [
                round(1, .won, j, key: jk, first: true), round(2, .won, d, key: dk), round(3, .lost),
                round(4, .draw, d, key: dk),
            ]),
            event("c", 21, deck: burn, place: 3, players: 22, [
                round(1, .won), round(2, .won), round(3, .won), round(4, .lost, j, key: jk, first: false),
            ]),
            event("d", 28, deck: burn, place: 3, players: 18, [
                round(1, .won, "Azir"), round(2, .won, "azír"), round(3, .lost, j, key: jk, first: false),
                round(4, .bye),
            ]),
        ]
    }

    @Test func aRecordIsAlwaysThreeNumbersAndAByeIsAWin() {
        #expect(EventRecord([]).text == "0–0–0")
        #expect(EventRecord([round(1, .won), round(2, .bye), round(3, .lost)]).text == "2–1–0")
        #expect(EventRecord([round(1, .draw)]).drawn == 1)
        #expect(EventRecord([round(1, .won), round(2, .draw)]).rounds == 2)
        #expect(EventRecord(season.flatMap(\.rounds)).text == "9–5–1")
    }

    @Test func decksOfTheSeason() {
        let decks = EventStats.decks(season, live: [Deck(id: "burn", name: "Kai'Sa Burn", format: "standard", active: true, cards: [])])
        #expect(decks.map(\.name) == ["Kai'Sa Burn", "Viktor Control"])
        #expect(decks.map(\.record.text) == ["8–3–1", "1–2–0"])
        #expect(decks.map(\.events) == [3, 1])
        #expect(decks.map(\.isGone) == [false, true])
    }

    @Test func aDeckGoesByItsLiveNameElseItsNewestAndKeepsTheNewestCopy() {
        let old = deck("x", "Old"), new = deck("x", "New")
        let events = [event("late", 28, deck: new, [round(1, .won)]), event("early", 7, deck: old, [round(1, .won)])]
        let gone = EventStats.decks(events, live: [])
        #expect(gone.map(\.name) == ["New"])
        #expect(gone.first?.newest == new)
        #expect(gone.first?.isGone == true)
        let live = [Deck(id: "x", name: "Now", format: "standard", active: false, cards: [])]
        #expect(EventStats.decks(events, live: live).map(\.name) == ["Now"])
    }

    @Test func decksWithEqualRoundsGoByName() {
        let events = [event("a", 7, deck: deck("1", "Zed"), [round(1, .won)]),
                      event("b", 12, deck: deck("2", "ahri"), [round(1, .won)]),
                      event("c", 21, [round(1, .won)])]
        #expect(EventStats.decks(events, live: []).map(\.name) == ["ahri", "Zed"])
    }

    @Test func matchupsOfTheSeason() throws {
        let all = EventStats.matchups(season, legends: legends)
        for matchup in all {
            let one = EventStats.matchups(season, legends: legends, only: matchup.id)
            #expect(one.map(\.id) == [matchup.id] && one.first?.record == matchup.record && one.first?.title == matchup.title)
        }
        #expect(all.map(\.title) == ["Jinx", "Darius", "azír"])
        let against = try #require(all.first)
        #expect(against.id == "card:\(jinx.id)")
        #expect(against.legend == jinx)
        #expect(against.record.text == "1–3–0")
        #expect(against.first.text == "1–0–0")
        #expect(against.second.text == "0–3–0")
        #expect(against.last == [.lost, .won, .lost, .lost])
        #expect(against.rounds.map(\.event.id) == ["d", "c", "b", "a"])
        #expect(all[1].record.text == "2–0–1")
        #expect(all[1].first.rounds == 0 && all[1].second.rounds == 0)
    }

    @Test func aByeAndARoundWithoutAnOpponentAreInNoMatchup() {
        let events = [event("a", 7, [round(1, .bye, jinx.name, key: jinx.id), round(2, .won), round(3, .won, "  ")])]
        #expect(EventStats.matchups(events, legends: legends).isEmpty)
        #expect(EventRecord(events[0].rounds).text == "3–0–0")
    }

    @Test func aDeckCountsOnlyItsRounds() {
        let all = EventStats.matchups(season, legends: legends, deck: "control")
        #expect(all.map(\.title) == ["Darius", "Jinx"])
        #expect(all.map(\.record.text) == ["1–0–0", "0–1–0"])
    }

    @Test func theLastEightResultsOldestFirstAndTheLaterRoundIsNewer() throws {
        let rounds = (1...9).map { round($0, $0 == 9 ? .won : $0 == 1 ? .draw : .lost, jinx.name, key: jinx.id) }
        let matchup = try #require(EventStats.matchups([event("a", 7, rounds)], legends: legends).first)
        #expect(matchup.last == Array(repeating: .lost, count: 7) + [.won])
        #expect(matchup.rounds.first?.round.id == "r9")
        #expect(matchup.record.text == "1–7–1")
    }

    @Test func mostRoundsFirstThenByName() {
        let events = [event("a", 7, [round(1, .won, "Zed"), round(2, .won, "ahri"), round(3, .won, "Viktor"),
                                     round(4, .won, "Viktor")])]
        #expect(EventStats.matchups(events, legends: []).map(\.title) == ["Viktor", "ahri", "Zed"])
    }

    @Test(arguments: ["jinx", "Jinx, Loose Cannon", " JÍNX "])
    func aTypedOpponentJoinsTheOneLegend(_ typed: String) throws {
        let events = [event("a", 7, [round(1, .won, typed), round(2, .lost, jinx.name, key: jinx.id)])]
        let all = EventStats.matchups(events, legends: legends)
        #expect(all.count == 1)
        #expect(all.first?.id == "card:\(jinx.id)")
        #expect(all.first?.title == "Jinx")
    }

    @Test func withTwoLegendsOfAChampionTheNameStandsAloneAndTheTwoShowWholeNames() {
        let other = Self.legend("Jinx, Rebel")
        let events = [event("a", 7, [round(1, .won, "jinx"), round(2, .won, jinx.name, key: jinx.id),
                                     round(3, .won, other.name, key: other.id)])]
        let all = EventStats.matchups(events, legends: [jinx, other])
        #expect(Set(all.map(\.title)) == ["jinx", "Jinx, Loose Cannon", "Jinx, Rebel"])
        #expect(all.first { $0.title == "jinx" }?.id == "text:jinx")
        #expect(all.first { $0.title == "jinx" }?.legend == nil)
    }

    @Test func typedNamesGroupWithoutCaseAndAccents() {
        let events = [event("a", 7, [round(1, .won, "Azir"), round(2, .lost, "azír")])]
        let all = EventStats.matchups(events, legends: legends)
        #expect(all.map(\.id) == ["text:azir"])
        #expect(all.map(\.record.text) == ["1–1–0"])
    }

    @Test func aCardKeyTheCatalogLacksGroupsUnderItsSavedName() {
        let events = [event("a", 7, [round(1, .won, "Azir, Emperor", key: "azir emperor"),
                                     round(2, .lost, "Azir, Emperor", key: "azir emperor")])]
        let all = EventStats.matchups(events, legends: legends)
        #expect(all.map(\.id) == ["card:azir emperor"])
        #expect(all.map(\.title) == ["Azir, Emperor"])
        #expect(all.first?.legend == nil)
    }

    @Test func aCardKeyTheCatalogLacksWithoutASavedNameGoesByItsKey() {
        let events = [event("a", 7, [round(1, .won, "  ", key: "azir emperor")])]
        #expect(EventStats.matchups(events, legends: legends).map(\.title) == ["azir emperor"])
    }

    @Test func ofOneDateTheLaterInTheFileIsNewer() throws {
        let events = [event("z", 7, deck: deck("x", "Old"), [round(1, .won, jinx.name, key: jinx.id)]),
                      event("a", 7, deck: deck("x", "New"), [round(2, .lost, jinx.name, key: jinx.id)])]
        let matchup = try #require(EventStats.matchups(events, legends: legends).first)
        #expect(matchup.last == [.won, .lost])
        #expect(EventStats.decks(events, live: []).first?.newest == deck("x", "New"))
    }

    @Test func theBestPlaceGoesToMorePlayersOnATie() {
        #expect(EventStats.best(season)?.place == 3)
        #expect(EventStats.best(season)?.players == 22)
        let unknown = [event("a", 7, place: 3), event("b", 12, place: 3, players: 4), event("c", 21, place: 3)]
        #expect(EventStats.best(unknown)?.players == 4)
        #expect(EventStats.best([event("a", 7, place: 2)])?.players == nil)
        #expect(EventStats.best([event("a", 7)]) == nil)
    }

    @Test(arguments: [(1, "1st"), (2, "2nd"), (3, "3rd"), (4, "4th"), (11, "11th"), (12, "12th"), (13, "13th"),
                      (21, "21st"), (112, "112th")])
    func ordinals(_ place: Int, _ text: String) {
        #expect(EventStats.placeText(place: place, players: nil) == text)
    }

    @Test func aPlaceWithPlayers() {
        #expect(EventStats.placeText(place: 4, players: 16) == "4th of 16")
        #expect(EventStats.placeText(place: 21, players: 30) == "21st of 30")
    }

    @Test func recentOpponentsAreSixAtMostNewestFirstAndOnceEach() {
        let events = [
            event("late", 28, [round(1, .won, "jinx"), round(2, .won, "Azir"), round(3, .bye), round(4, .won)]),
            event("early", 7, [round(1, .won, "A"), round(2, .won, "B"), round(3, .won, "C"), round(4, .won, "D"),
                               round(5, .won, "E"), round(6, .won, jinx.name, key: jinx.id), round(7, .won, "azír")]),
        ]
        let recent = EventStats.recentOpponents(events, legends: legends)
        #expect(recent.map(\.name) == ["Azir", jinx.name, "E", "D", "C", "B"])
        #expect(recent[1].cardKey == jinx.id)
        #expect(recent[0].cardKey == nil)
    }
}

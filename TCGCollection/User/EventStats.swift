import Foundation

/// Won, lost and drawn rounds; a bye is a win.
nonisolated struct EventRecord: Sendable, Equatable {
    var won = 0, lost = 0, drawn = 0

    init(_ rounds: [EventRound]) {
        for round in rounds {
            switch round.result {
            case .won, .bye: won += 1
            case .lost: lost += 1
            case .draw: drawn += 1
            }
        }
    }

    var text: String { "\(won)–\(lost)–\(drawn)" }
    var rounds: Int { won + lost + drawn }
}

/// Every round against one opponent.
nonisolated struct Matchup: Sendable, Identifiable {
    /// `card:<cardKey>`, or `text:<folded text>` for a typed opponent that joins no legend.
    let id: String
    let title: String
    let legend: Legend?
    let record, first, second: EventRecord
    /// Oldest first, 8 at most.
    let last: [RoundResult]
    /// Newest first.
    let rounds: [(event: GameEvent, round: EventRound)]
}

/// The events played with one deck.
nonisolated struct PlayedDeck: Sendable, Identifiable {
    let id: String
    let name: String
    let events: Int
    let record: EventRecord
    /// The copy of the newest event.
    let newest: EventDeck
    let isGone: Bool
}

/// What the events add up to. Every function takes the events it counts: the caller chooses them.
nonisolated enum EventStats {
    /// `only`: the id of the one matchup asked for.
    static func matchups(_ played: [GameEvent], legends: [Legend], deck: String? = nil, only: String? = nil) -> [Matchup] {
        let folded = Legends.Folded(legends)
        var order: [String] = []
        var groups: [String: (opponent: Met, rounds: [(event: GameEvent, round: EventRound)])] = [:]
        for event in newestFirst(played) where deck == nil || event.deck?.id == deck {
            for round in event.rounds.reversed() {
                guard let met = met(round, legends: legends, folded: folded), only == nil || met.id == only else { continue }
                if groups[met.id] == nil {
                    order.append(met.id)
                    groups[met.id] = (met, [])
                }
                groups[met.id]?.rounds.append((event, round))
            }
        }
        return order.compactMap { id in
            groups[id].map { group in
                let rounds = group.rounds.map(\.round)
                let saved = group.opponent.opponent
                // A card the catalog lacks, saved without a name: its key.
                let unnamed = saved.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                return Matchup(id: id,
                               title: group.opponent.legend.map(folded.shortName)
                                   ?? (unnamed ? saved.cardKey ?? saved.name : saved.name),
                               legend: group.opponent.legend, record: EventRecord(rounds),
                               first: EventRecord(rounds.filter { $0.wentFirst == true }),
                               second: EventRecord(rounds.filter { $0.wentFirst == false }),
                               last: rounds.prefix(8).reversed().map(\.result), rounds: group.rounds)
            }
        }.sorted {
            before(($0.record.rounds, $0.title, $0.id), ($1.record.rounds, $1.title, $1.id))
        }
    }

    static func decks(_ played: [GameEvent], live: [Deck]) -> [PlayedDeck] {
        var events: [String: [GameEvent]] = [:]
        for event in newestFirst(played) {
            if let deck = event.deck { events[deck.id, default: []].append(event) }
        }
        return events.compactMap { id, events -> PlayedDeck? in
            guard let newest = events.first?.deck else { return nil }
            let deck = live.first { $0.id == id }
            return PlayedDeck(id: id, name: deck?.name ?? newest.name, events: events.count,
                              record: EventRecord(events.flatMap(\.rounds)), newest: newest, isGone: deck == nil)
        }.sorted {
            before(($0.record.rounds, $0.name, $0.id), ($1.record.rounds, $1.name, $1.id))
        }
    }

    /// The lowest place; on a tie the one with more players, an unknown number last.
    static func best(_ played: [GameEvent]) -> (place: Int, players: Int?)? {
        played.compactMap { event in event.place.map { (place: $0, players: event.players) } }
            .min { ($0.place, -($0.players ?? 0)) < ($1.place, -($1.players ?? 0)) }
    }

    /// The opponents met, most recent first, 6 at most; one that joins a legend carries its key and name.
    static func recentOpponents(_ events: [GameEvent], legends: [Legend]) -> [Opponent] {
        let folded = Legends.Folded(legends)
        var seen: Set<String> = []
        var recent: [Opponent] = []
        for event in newestFirst(events) {
            for round in event.rounds.reversed() {
                guard let met = met(round, legends: legends, folded: folded), seen.insert(met.id).inserted else { continue }
                recent.append(met.legend.map { Opponent(cardKey: $0.id, name: $0.name) } ?? met.opponent)
                if recent.count == 6 { return recent }
            }
        }
        return recent
    }

    static func placeText(place: Int, players: Int?) -> String {
        let suffix = switch (place % 100, place % 10) {
        case (11...13, _): "th"
        case (_, 1): "st"
        case (_, 2): "nd"
        case (_, 3): "rd"
        default: "th"
        }
        return "\(place)\(suffix)" + (players.map { " of \($0)" } ?? "")
    }

    private typealias Met = (id: String, opponent: Opponent, legend: Legend?)

    /// Whom a round counts against; nil for a bye and for a round without an opponent.
    private static func met(_ round: EventRound, legends: [Legend], folded: Legends.Folded) -> Met? {
        guard round.result != .bye, let opponent = round.opponent else { return nil }
        if let key = opponent.cardKey {
            return ("card:\(key)", opponent, legends.first { $0.id == key })
        }
        let name = opponent.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        if let legend = folded.match(name) { return ("card:\(legend.id)", opponent, legend) }
        // A name of signs only folds to nothing; it stands as typed.
        let key = CardName.searchKey(name)
        return ("text:\(key.isEmpty ? name : key)", Opponent(name: name), nil)
    }

    /// By date; of one date the later in the file first.
    private static func newestFirst(_ events: [GameEvent]) -> [GameEvent] {
        events.enumerated().sorted { ($0.element.date, $0.offset) > ($1.element.date, $1.offset) }.map(\.element)
    }

    /// Most rounds first, then by name without case and accents; the id settles the rest.
    private static func before(_ a: (rounds: Int, name: String, id: String),
                               _ b: (rounds: Int, name: String, id: String)) -> Bool {
        (-a.rounds, CardName.searchKey(a.name), a.id) < (-b.rounds, CardName.searchKey(b.name), b.id)
    }
}

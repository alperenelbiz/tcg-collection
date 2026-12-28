import Foundation

nonisolated enum RoundResult: String, Codable, Sendable { case won, lost, draw, bye }

/// Whom a round was played against: `cardKey` when it is a legend of the catalog, else only the text typed.
nonisolated struct Opponent: Codable, Sendable, Equatable {
    var cardKey: String?
    var name: String

    enum CodingKeys: String, CodingKey, CaseIterable { case cardKey, name }
    /// The JSON keys this type writes; the game file takes them out of the object it read before writing them.
    static let storedKeys = Set(CodingKeys.allCases.map(\.rawValue))
}

/// One round of an event. The order of an event's rounds is their number.
nonisolated struct EventRound: Codable, Sendable, Equatable, Identifiable {
    var id: String
    var result: RoundResult
    var opponent: Opponent?
    var gamesWon: Int?
    var gamesLost: Int?
    var wentFirst: Bool?
    var note: String?

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, result, opponent, gamesWon, gamesLost, wentFirst, note
    }
    /// The JSON keys this type writes; the game file takes them out of the object it read before writing them.
    static let storedKeys = Set(CodingKeys.allCases.map(\.rawValue))
}

/// An event's own copy of the deck it is played with.
nonisolated struct EventDeck: Codable, Sendable, Equatable {
    var id: String
    var name: String
    var format: String
    var cards: [DeckCard]

    enum CodingKeys: String, CodingKey, CaseIterable { case id, name, format, cards }
    /// The JSON keys this type writes; the game file takes them out of the object it read before writing them.
    static let storedKeys = Set(CodingKeys.allCases.map(\.rawValue))
}

extension EventDeck {
    nonisolated init(_ deck: Deck) {
        self.init(id: deck.id, name: deck.name, format: deck.format, cards: deck.cards)
    }
}

/// An event the user plays or played. Its decoder is the game file's reader and is strict: whatever it does not take is
/// kept as written and not shown.
nonisolated struct GameEvent: Codable, Sendable, Equatable, Identifiable {
    var id: String
    var name: String
    /// Stored in whole seconds, `2026-12-28T17:00:00Z`.
    var date: Date
    var store: String?
    var address: String?
    var type: String?
    var format: String?
    var fee: String?
    /// The number in the event's link: a string, because it has 18 digits.
    var linkID: String?
    var notes: String?
    var bestOf: Int?
    var plannedRounds: Int?
    var place: Int?
    var players: Int?
    var deck: EventDeck?
    var rounds: [EventRound]

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, name, date, store, address, type, format, fee, linkID, notes, bestOf, plannedRounds, place, players
        case deck, rounds
    }
    /// The JSON keys this type writes; the game file takes them out of the object it read before writing them.
    static let storedKeys = Set(CodingKeys.allCases.map(\.rawValue))
}

nonisolated extension GameEvent {
    /// Throws for a date of another form, two rounds of one id, and deck cards the app never writes (two of one key, a
    /// count under 1), besides what `Codable` refuses. Missing or null `rounds` are none.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let text = try c.decode(String.self, forKey: .date)
        // The parser takes other forms too (an offset, a day that does not exist): only the form written is a date.
        guard let date = try? Date(text, strategy: .iso8601), Self.text(date) == text else {
            throw DecodingError.dataCorruptedError(forKey: .date, in: c, debugDescription: "not a date: \(text)")
        }
        let rounds = try c.decodeIfPresent([EventRound].self, forKey: .rounds) ?? []
        guard Set(rounds.map(\.id)).count == rounds.count else {
            throw DecodingError.dataCorruptedError(forKey: .rounds, in: c, debugDescription: "two rounds of one id")
        }
        let deck = try c.decodeIfPresent(EventDeck.self, forKey: .deck)
        if let cards = deck?.cards {
            guard Set(cards.map(\.key)).count == cards.count, cards.allSatisfy({ $0.count >= 1 }) else {
                throw DecodingError.dataCorruptedError(forKey: .deck, in: c, debugDescription: "cards of one key, or none")
            }
        }
        self.init(id: try c.decode(String.self, forKey: .id), name: try c.decode(String.self, forKey: .name), date: date,
                  store: try c.decodeIfPresent(String.self, forKey: .store),
                  address: try c.decodeIfPresent(String.self, forKey: .address),
                  type: try c.decodeIfPresent(String.self, forKey: .type),
                  format: try c.decodeIfPresent(String.self, forKey: .format),
                  fee: try c.decodeIfPresent(String.self, forKey: .fee),
                  linkID: try c.decodeIfPresent(String.self, forKey: .linkID),
                  notes: try c.decodeIfPresent(String.self, forKey: .notes),
                  bestOf: try c.decodeIfPresent(Int.self, forKey: .bestOf),
                  plannedRounds: try c.decodeIfPresent(Int.self, forKey: .plannedRounds),
                  place: try c.decodeIfPresent(Int.self, forKey: .place),
                  players: try c.decodeIfPresent(Int.self, forKey: .players), deck: deck, rounds: rounds)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(Self.text(date), forKey: .date)
        try c.encodeIfPresent(store, forKey: .store)
        try c.encodeIfPresent(address, forKey: .address)
        try c.encodeIfPresent(type, forKey: .type)
        try c.encodeIfPresent(format, forKey: .format)
        try c.encodeIfPresent(fee, forKey: .fee)
        try c.encodeIfPresent(linkID, forKey: .linkID)
        try c.encodeIfPresent(notes, forKey: .notes)
        try c.encodeIfPresent(bestOf, forKey: .bestOf)
        try c.encodeIfPresent(plannedRounds, forKey: .plannedRounds)
        try c.encodeIfPresent(place, forKey: .place)
        try c.encodeIfPresent(players, forKey: .players)
        try c.encodeIfPresent(deck, forKey: .deck)
        try c.encode(rounds, forKey: .rounds)
    }

    private static func text(_ date: Date) -> String {
        Date(timeIntervalSinceReferenceDate: date.timeIntervalSinceReferenceDate.rounded(.down)).formatted(.iso8601)
    }
}

/// How the user shows himself in one game, kept as `me` in the game's file.
nonisolated struct Me: Sendable, Equatable {
    var name: String?
    /// A product id of the game.
    var picture: Int?
    var playerID: String?

    /// The members this build owns in the file's `me` object; any other key there is kept.
    static let storedKeys: Set<String> = ["name", "picture", "playerID"]
}

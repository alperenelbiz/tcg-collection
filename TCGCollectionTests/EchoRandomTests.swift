import Foundation
import Testing
@testable import TCGCollection2

/// SplitMix64: the same numbers for the same seed on every run.
private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Our own write read back (its echo) may leave the file in memory (`GameUserFile.isSame(readBack:)`). Random changes and
/// echoes: what is written must be what a file read afresh at every echo writes, byte for byte. This found what a list
/// of cases did not: an object of the read file handed to another line of its card much later.
struct EchoRandomTests {
    /// Unknown keys at every level, an unreadable pin and picture, and doubles; the second file also has an unreadable printing.
    private static let files = [#""productID":3"#, #""productID":"y""#].map { printing in
        Data(#"""
            {"version":1,"later":1,"profile":{"player":true,"theme":"x"},
             "collection":[{"productID":1,"finish":"Normal","count":3,"condition":"","name":"A","grade":9},{"odd":1}],
             "wanted":[{"cardKey":"a","name":"A","count":2,"pinProductID":"x","note":"soon"},
                       {"cardKey":"b","name":"B","count":1,"note":"later"}],
             "forSale":[{"productID":1,"finish":"Normal","count":2,"name":"A","where":"box"}],
             "decks":[{"id":"d1","name":"Wind","format":"f","active":true,"colour":"red",
                       "cards":[{"cardKey":"a","name":"A","section":"main","count":2,\#(printing),"foil":true},
                                {"cardKey":"b","name":"B","section":"side","count":1,"foil":false},{"odd":2}]},
                      {"id":"d1","name":"Second"},{"id":"d2","name":"Cheap","tag":1}],
             "sharing":[{"cardKey":"a","shared":true,"by":"me"},{"cardKey":"a","shared":false}],
             "me":{"name":"Al","picture":"x","since":2026},
             "events":[{"id":"e1","name":"N","date":"2026-12-28T17:00:00Z","place":2,"judge":"J",
                        "deck":{"id":"d1","name":"Wind","format":"f","colour":"red",
                                "cards":[{"cardKey":"a","name":"A","section":"main","count":2,"foil":true},
                                         {"cardKey":"b","name":"B","section":"side","count":1,"foil":false}]},
                        "rounds":[{"id":"a","result":"won","opponent":{"name":"X","seat":1},"table":1},
                                  {"id":"b","result":"lost","table":2}]},
                       {"id":"e1","name":"Second","date":"2026-12-28T17:00:00Z"},{"id":"e2","date":5}]}
            """#.utf8)
    }

    /// One change as the library's methods make them, on every file of `files` at once.
    private static func change(_ files: inout [GameUserFile], using random: inout SeededGenerator) -> String {
        let card = ["a", "b"].randomElement(using: &random)!, name = card.uppercased()
        let section = ["main", "side"].randomElement(using: &random)!, other = section == "main" ? "side" : "main"
        let printing = [nil, 5].randomElement(using: &random)!, count = Int.random(in: 0...3, using: &random)
        let key = PrintingKey(productID: card == "a" ? 1 : 2, finish: "Normal")
        let id = ["d1", "d1", "d2", "new"].randomElement(using: &random)!, flag = Bool.random(using: &random)
        let kind = Int.random(in: 0..<24, using: &random)
        for f in files.indices {
            func deck(_ edit: (Deck) -> Deck) {
                guard let i = files[f].decks.firstIndex(where: { $0.id == id }) else { return }
                files[f].decks[i] = edit(files[f].decks[i])
            }
            switch kind {
            case 0, 1: files[f].collection = CollectionRules.setting(files[f].collection, count: count, for: key, name: name)
            case 2, 3: files[f].wanted = ListRules.settingWanted(files[f].wanted, count: count, cardKey: card, name: name)
            case 4: files[f].setPin(flag ? key : nil, cardKey: card)
            case 5:
                files[f].forSale = ListRules.settingForSale(files[f].forSale, count: count, key: key, name: name,
                                                            owned: CollectionRules.count(files[f].collection, for: key))
            case 6:
                files[f] = ListRules.selling(files[f], key: key, count: 1, day: "2026-12-23", price: nil) ?? files[f]
            case 7, 8: deck { DeckRules.moving($0, cardKey: card, from: section, to: other) }
            case 9: deck { DeckRules.movingOne($0, cardKey: card, from: section, to: other) }
            case 10, 11:
                deck { DeckRules.addingOne($0, cardKey: card, name: name, section: section, productID: printing) }
            case 12, 13: deck { DeckRules.setting($0, count: 0, cardKey: card, name: name, section: section) }
            case 14: files[f].setPrinting(printing, deck: id, key: DeckCardKey(cardKey: card, section: section))
            case 15:
                if let i = files[f].decks.firstIndex(where: { $0.id == id }) {
                    if count == 0 { files[f].decks.remove(at: i) } else { files[f].decks.swapAt(i, 0) }
                } else {
                    files[f].decks.append(DeckRules.new(name: "New", format: "f", id: id))
                }
            case 16:
                let i = files[f].sharing.firstIndex { $0.cardKey == card }
                if let i, count == 0 {
                    files[f].sharing.remove(at: i)
                } else if let i {
                    files[f].sharing[i].shared = flag
                } else {
                    files[f].sharing.append(SharingEntry(cardKey: card, shared: flag))
                }
            case 17: files[f].setProfile(GameProfile(player: flag))
            case 18:
                let event = flag ? "e1" : "e3"
                if let i = files[f].events.firstIndex(where: { $0.id == event }) {
                    if count == 0 { files[f].events.remove(at: i) } else { files[f].events[i].place = count }
                } else {
                    files[f].events.append(GameEvent(id: event, name: name, date: .distantPast, rounds: []))
                }
            case 19:                                                            // add a round, or change it
                guard !files[f].events.isEmpty else { break }
                let round = EventRound(id: card, result: flag ? .won : .bye,
                                       opponent: flag ? Opponent(name: count == 0 ? "X" : name) : nil)
                if let i = files[f].events[0].rounds.firstIndex(where: { $0.id == card }) {
                    files[f].events[0].rounds[i] = round
                } else {
                    files[f].events[0].rounds.append(round)
                }
            case 20:
                guard !files[f].events.isEmpty else { break }
                files[f].events[0].rounds.removeAll { $0.id == card }
            case 21, 22:                                                        // another deck, none, or the deck as it is now
                guard !files[f].events.isEmpty else { break }
                files[f].events[0].deck = files[f].decks.first { $0.id == id }.map(EventDeck.init)
            default:
                files[f].me = Me(name: flag ? name : nil, picture: printing, playerID: files[f].me.playerID)
            }
            files[f].forSale = ListRules.clamped(files[f].forSale, to: files[f].collection).list
        }
        return "\(kind) \(card) \(section) \(id) \(count) \(printing ?? 0) \(flag)"
    }

    /// The first difference of one sequence, with the changes that led to it; nil when there is none.
    private static func difference(seed: UInt64) throws -> String? {
        var random = SeededGenerator(state: seed), log: [String] = []
        let read = try GameUserFile(data: files[Int(seed % 2)])
        var pair = [read, read]                                                 // as the library keeps it; always fresh
        for _ in 0..<14 {
            log.append(change(&pair, using: &random))
            guard Int.random(in: 0..<3, using: &random) == 0 else { continue }
            let written = try pair[0].data()
            guard try written == pair[1].data() else { return "seed \(seed): \(log.joined(separator: " | "))" }
            log.append("echo")
            let echo = try GameUserFile(data: written)
            if !pair[0].isSame(readBack: echo) { pair[0] = echo }               // `UserLibrary.apply`'s rule
            pair[1] = echo
        }
        return try pair[0].data() == pair[1].data() ? nil : "seed \(seed): \(log.joined(separator: " | "))"
    }

    /// `TEST_RUNNER_TCG_ECHO_SEQUENCES=<n>` runs more of them.
    @Test func randomChangesAndEchoesWriteWhatAFreshReadWrites() throws {
        let sequences = ProcessInfo.processInfo.environment["TCG_ECHO_SEQUENCES"].flatMap(UInt64.init) ?? 500
        let found = try (0..<sequences).compactMap { try Self.difference(seed: $0) }
        #expect(found.isEmpty, "\(found.count) of \(sequences) sequences; the shortest: \(found.min { $0.count < $1.count } ?? "")")
    }
}

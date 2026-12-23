import Foundation
import Testing
@testable import TCGCollection2

/// The bulk actions as one change of the library: one write, one step with a name, everything back with Undo.
@MainActor struct BulkChangeTests {
    private static let game = "riftbound"
    private static let anger = PrintingKey(productID: 7, finish: "Normal"), foil = PrintingKey(productID: 7, finish: "Foil")
    private static let calm = PrintingKey(productID: 8, finish: "Normal")
    private static let all = [anger, foil, calm]

    private static let full = Data(#"""
        {"version":1,"later":{"a":[1,2]},
         "collection":[{"productID":7,"finish":"Normal","count":3,"condition":"Mint","name":"Anger","grade":"PSA 9"},
                       {"productID":7,"finish":"Foil","count":1,"condition":"","name":"Anger"},
                       {"productID":8,"finish":"Normal","count":1,"condition":"","name":"Calm"},
                       {"productID":9,"finish":"Normal","count":5,"condition":"","name":"Other"}, {"odd":1}],
         "forSale":[{"productID":7,"finish":"Normal","count":2,"name":"Anger","where":"box"},
                    {"productID":8,"finish":"Normal","count":1,"name":"Calm"}],
         "decks":[{"id":"d1","name":"Wind","format":"standard","active":true,"colour":"red",
                   "cards":[{"cardKey":"anger","name":"Anger","section":"main","count":2,"foil":true}]}]}
        """#.utf8)

    private func library() async throws -> (lib: UserLibrary, file: URL) {
        let dir = tempDir(), file = dir.appending(path: "riftbound.json")
        try Self.full.write(to: file)
        let lib = UserLibrary(folder: dir, watcher: nil)
        await lib.load()
        return (lib, file)
    }

    private func counts(_ lib: UserLibrary) -> [Int] { (Self.all + [PrintingKey(productID: 9, finish: "Normal")]).map { lib.count(game: Self.game, key: $0) } }
    private func sale(_ lib: UserLibrary) -> [Int] { Self.all.map { lib.forSaleCount(game: Self.game, key: $0) } }

    /// One write is one version; Undo gives the bytes of a file the app wrote unchanged.
    private func check(_ action: BulkAction, _ menu: String, _ done: String, then expected: (UserLibrary) -> Void) async throws {
        let (lib, file) = try await library()
        let before = lib.version
        #expect(lib.change(action, keys: Self.all, game: Self.game))
        #expect(lib.version == before + 1)
        #expect(lib.undoName(game: Self.game)?.menu == menu)
        #expect(lib.lastChange?.text == done)
        expected(lib)
        await lib.flush()
        let written = try Data(contentsOf: file)
        #expect(String(decoding: written, as: UTF8.self).contains("PSA 9") == (action != .remove))
        #expect(lib.undo(game: Self.game)); await lib.flush()
        #expect(try Data(contentsOf: file) == GameUserFile(data: Self.full).data())
        #expect(lib.undoName(game: Self.game) == nil, "more than one step")
        #expect(lib.redo(game: Self.game)); await lib.flush()
        #expect(try Data(contentsOf: file) == written)
    }

    @Test func oneMoreOfEach() async throws {
        try await check(.addOne, "Add One Each of 3 Cards", "Added one each of 3 cards") {
            #expect(counts($0) == [4, 2, 2, 5]); #expect(sale($0) == [2, 0, 1])
        }
    }

    /// The last copies leave the collection, and what was for sale of them (C8).
    @Test func oneLessOfEach() async throws {
        try await check(.removeOne, "Remove One Each of 3 Cards", "Removed one each of 3 cards") {
            #expect(counts($0) == [2, 0, 0, 5]); #expect($0.rows(game: Self.game).count == 2); #expect(sale($0) == [2, 0, 0])
        }
    }

    /// Calm's one copy is for sale already.
    @Test func markSkipsWhatIsAllForSale() async throws {
        try await check(.markForSale, "Mark 2 Cards for Sale", "Marked 2 of 3 cards for sale") {
            #expect(counts($0) == [3, 1, 1, 5]); #expect(sale($0) == [3, 1, 1])
        }
        let (lib, _) = try await library()
        #expect(!lib.change(.markForSale, keys: [Self.calm], game: Self.game))
        #expect(lib.undoName(game: Self.game) == nil)
    }

    @Test func removeTakesEveryCopy() async throws {
        try await check(.remove, "Remove 3 Cards", "Removed 3 cards") {
            #expect(counts($0) == [0, 0, 0, 5]); #expect($0.forSale(game: Self.game).isEmpty)
        }
    }

    /// Two printings of one card are two copies; the line keeps its place and has no printing of its own before or after.
    @Test func oneOfEachToADeck() async throws {
        let cards = [DeckCard(cardKey: "anger", name: "Anger", section: "main", count: 1, productID: 7),
                     DeckCard(cardKey: "anger", name: "Anger", section: "main", count: 1, productID: 7),
                     DeckCard(cardKey: "calm", name: "Calm", section: "runes", count: 1, productID: 8)]
        try await check(.addToDeck(id: "d1", cards: cards), "Add 3 Cards to Wind", "Added 3 cards to Wind") {
            let deck = $0.deck(game: Self.game, id: "d1")
            #expect(deck?.cards.map(\.count) == [4, 1]); #expect(deck?.cards.map(\.productID) == [nil, 8])
            #expect(counts($0) == [3, 1, 1, 5])
        }
        let (lib, _) = try await library()
        #expect(lib.change(.addToDeck(id: "d1", cards: [cards[2]]), keys: Self.all, game: Self.game))
        #expect(lib.lastChange?.text == "Added 1 of 3 cards to Wind")
        #expect(!lib.change(.addToDeck(id: "gone", cards: cards), keys: Self.all, game: Self.game))
    }

    /// The context menu on one card: named as a change by hand.
    @Test func oneCardIsNamedAsByHand() async throws {
        let (lib, _) = try await library()
        #expect(lib.change(.remove, keys: [Self.anger], game: Self.game))
        #expect(lib.undoName(game: Self.game)?.menu == "Remove 3 Anger")
        #expect(!lib.change(.remove, keys: [Self.anger], game: Self.game), "a card that is gone")
    }

    @Test func thousandsOfCardsAtOnce() throws {
        var file = GameUserFile()
        file.collection = (0..<5000).map { CollectionRow(productID: $0, finish: "Normal", count: 2, condition: "", name: "Card \($0)") }
        let keys = file.collection.map(\.key)
        let time = ContinuousClock().measure {
            for action in [BulkAction.addOne, .markForSale, .removeOne, .remove] {
                guard let result = BulkChange.applied(action, to: keys, in: file) else { Issue.record("\(action)"); return }
                file = result.file
                file.forSale = ListRules.clamped(file.forSale, to: file.collection).list
            }
        }
        #expect(file.collection.isEmpty && file.forSale.isEmpty)
        #expect(time < .seconds(5), "\(time)")
        print("bulk: 4 actions on 5000 cards in \(time)")
    }
}

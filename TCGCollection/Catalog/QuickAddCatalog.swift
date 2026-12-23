import Foundation
import SwiftData

/// The cards of the set chosen in Quick Add, found by number without a read of the catalog.
nonisolated struct QuickAddCards: Sendable {
    /// In card-number order.
    let products: [ProductRecord]
    private let byDigits: [String: [(number: CardNumber, index: Int)]]

    init(_ products: [ProductRecord]) {
        self.products = products
        var byDigits: [String: [(number: CardNumber, index: Int)]] = [:]
        for (index, product) in products.enumerated() {
            if let number = CardNumber(product.number) { byDigits[number.digits, default: []].append((number, index)) }
        }
        self.byDigits = byDigits
    }

    /// The best first; the set's order among equals.
    func matches(_ typed: String) -> [(product: ProductRecord, match: CardNumber.Match)] {
        guard let typed = CardNumber(typed) else { return [] }
        return (byDigits[typed.digits] ?? [])
            .compactMap { card in typed.match(card.number).map { (index: card.index, match: $0) } }
            .sorted { ($0.match, $0.index) < ($1.match, $1.index) }
            .map { (products[$0.index], $0.match) }
    }

    @concurrent static func read(set groupID: Int, game: String, reader: CatalogStore) async throws -> QuickAddCards {
        QuickAddCards(try await reader.products(set: groupID, game: game))
    }
}

/// Finds cards by name among every card of a game (`QuickAddNames.best`), off the main thread. The names of the game asked
/// for last stay in memory until its catalog changes.
actor QuickAddSearch {
    static let limit = 25

    private struct Key: Equatable {
        let game: String
        let version: Int
    }

    private let reader: CatalogStore
    private var names: (key: Key, keys: [String])?

    init(reader: CatalogStore) { self.reader = reader }

    /// Each found card's printings, newest set first. Throws `CancellationError` once its task is cancelled.
    func cards(_ text: String, game: String, version: Int) async throws -> [[ProductRecord]] {
        let key = Key(game: game, version: version), keys: [String]
        if let names, names.key == key {
            keys = names.keys
        } else {
            keys = try await CatalogStore.cardNames(game: game, container: reader.modelContainer).map(\.cardKey)
            names = (key, keys)
        }
        let best = try QuickAddNames.best(text, in: keys, limit: Self.limit)
        try Task.checkCancellation()
        let printings = try await reader.printings(game: game, cardKeys: best)
        try Task.checkCancellation()
        return best.compactMap { printings[$0] }
    }
}

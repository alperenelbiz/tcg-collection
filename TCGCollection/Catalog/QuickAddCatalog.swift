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
    /// In a task of its own: a newer text cancels a search, not the read of the names it waits for. Nor does a newer catalog:
    /// Quick Add and a deck's search share this, and the other one may still wait for the older read.
    private var names: (key: Key, keys: Task<[String], any Error>)?

    init(reader: CatalogStore) { self.reader = reader }

    /// Each found card's printings, in the catalog's order. Throws `CancellationError` once its task is cancelled.
    func cards(_ text: String, game: String, version: Int) async throws -> [[ProductRecord]] {
        let key = Key(game: game, version: version), keys: [String]
        do {
            keys = try await read(key).value
        } catch {
            // Another search may have begun a new read meanwhile.
            if names?.key == key { names = nil }
            throw error
        }
        try Task.checkCancellation()
        let best = try QuickAddNames.best(text, in: keys, limit: Self.limit)
        try Task.checkCancellation()
        let printings = try await reader.printings(game: game, cardKeys: best)
        try Task.checkCancellation()
        return best.compactMap { printings[$0] }
    }

    /// Begins to read the game's names, so that the first search does not wait for all of it.
    nonisolated func warm(game: String, version: Int) {
        Task { await read(Key(game: game, version: version)) }
    }

    @discardableResult private func read(_ key: Key) -> Task<[String], any Error> {
        if let names, names.key == key { return names.keys }
        let container = reader.modelContainer
        let task = Task { try await CatalogStore.cardNames(game: key.game, container: container).map(\.cardKey) }
        names = (key, task)
        #if DEBUG
        reads += 1
        #endif
        return task
    }

    #if DEBUG
    /// Test only: how often a game's names were read.
    private(set) var reads = 0
    #endif
}

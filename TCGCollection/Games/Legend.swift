import Foundation

/// A legend of the catalog: what a round's opponent can be. `id` is the card key.
nonisolated struct Legend: Sendable, Equatable, Identifiable {
    let id: String
    let name: String
    let domains: [Domain]
    /// The plain printing.
    let product: ProductRecord
}

nonisolated enum Legends {
    static func champion(_ name: String) -> String {
        String(name.prefix { $0 != "," }).trimmingCharacters(in: .whitespaces)
    }

    static func shortName(_ legend: Legend, among all: [Legend]) -> String {
        let champion = champion(legend.name)
        let key = CardName.searchKey(champion)
        return all.filter { championKey($0) == key }.count > 1 ? legend.name : champion
    }

    /// The legend a typed text means: its whole name, or its champion's when only one legend has that champion.
    static func match(_ text: String, in all: [Legend]) -> Legend? {
        let key = CardName.searchKey(text)
        guard !key.isEmpty else { return nil }
        if let whole = all.first(where: { CardName.searchKey($0.name) == key }) { return whole }
        let champions = all.filter { championKey($0) == key }
        return champions.count == 1 ? champions[0] : nil
    }

    static func found(_ text: String, in all: [Legend]) -> [Legend] {
        let words = CardName.searchKey(text).split(separator: " ")
        return all.filter { legend in
            let name = CardName.searchKey(legend.name)
            return words.allSatisfy { name.contains($0) }
        }
    }

    /// The game's legends by name.
    static func read(game: GameDefinition, store: CatalogStore) async throws -> [Legend] {
        // `Legend` is the type line the filter list has for them.
        let cards = try await store.search(game: game.id, text: "", filter: CardFilter(typeFacet: "Legend"), limit: .max)
        let printings = try await store.printings(game: game.id, cardKeys: cards.map(\.id))
        return cards.compactMap { card -> Legend? in
            guard let plain = printings[card.id]?.first,
                  game.kind(cardType: card.cover.cardType, ygoType: nil).flags.contains(CardKind.legend) else { return nil }
            return Legend(id: card.id, name: card.name, domains: Domain.of(plain), product: plain)
        }.sorted { $0.id < $1.id }
    }

    private static func championKey(_ legend: Legend) -> String { CardName.searchKey(champion(legend.name)) }
}

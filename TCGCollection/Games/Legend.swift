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
        Folded(all).shortName(legend)
    }

    /// The legend a typed text means: its whole name, or its champion's when only one legend has that champion.
    static func match(_ text: String, in all: [Legend]) -> Legend? {
        Folded(all).match(text)
    }

    /// The legends with their names folded once, for asking about many of them.
    struct Folded {
        private let all: [(legend: Legend, name: String, champion: String)]

        init(_ legends: [Legend]) {
            all = legends.map { ($0, CardName.searchKey($0.name), CardName.searchKey(Legends.champion($0.name))) }
        }

        func shortName(_ legend: Legend) -> String {
            let champion = Legends.champion(legend.name)
            let key = CardName.searchKey(champion)
            return all.count { $0.champion == key } > 1 ? legend.name : champion
        }

        func match(_ text: String) -> Legend? {
            let key = CardName.searchKey(text)
            guard !key.isEmpty else { return nil }
            if let whole = all.first(where: { $0.name == key }) { return whole.legend }
            let champions = all.filter { $0.champion == key }
            return champions.count == 1 ? champions[0].legend : nil
        }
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
}

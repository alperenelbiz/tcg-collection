/// What the Collection does with several cards at once.
nonisolated enum BulkAction: Equatable, Sendable {
    case addOne, removeOne, markForSale, remove
    /// One of each, already put into their sections. `cards` may be fewer than the cards asked for: a printing that left
    /// the catalog has no card a deck could hold.
    case addToDeck(id: String, cards: [DeckCard])
}

/// The bulk actions as pure rules: a game's file and the printings in, the file and the step's name out. Built for
/// thousands of cards: one pass over a list each.
nonisolated enum BulkChange {
    /// Nil when nothing changes. The name is nil for one card: the step is then named as a change by hand is.
    static func applied(_ action: BulkAction, to keys: [PrintingKey], in file: GameUserFile) -> (file: GameUserFile, name: ChangeName?)? {
        let wanted = Set(keys)
        var file = file
        let changed: Int
        switch action {
        case .addOne, .removeOne:
            var rows = file.collection
            var count = 0
            for i in rows.indices where wanted.contains(rows[i].key) {
                rows[i].count += action == .addOne ? 1 : -1
                count += 1
            }
            rows.removeAll { $0.count <= 0 }
            file.collection = rows
            changed = count
        case .remove:
            let rows = file.collection.filter { !wanted.contains($0.key) }
            changed = file.collection.count - rows.count
            file.collection = rows
        case .markForSale:
            changed = markOne(of: keys, in: &file)
        case .addToDeck(let id, let cards):
            guard let i = file.decks.firstIndex(where: { $0.id == id }) else { return nil }
            let deck = DeckRules.adding(file.decks[i], cards)
            func copies(_ deck: Deck) -> Int { deck.cards.reduce(0) { $0 + $1.count } }
            changed = copies(deck) - copies(file.decks[i])
            file.decks[i] = deck
        }
        guard changed > 0 else { return nil }
        guard wanted.count > 1 else { return (file, nil) }
        return (file, name(action, changed: changed, of: wanted.count, in: file))
    }

    /// One more of each for sale, where a copy is not for sale yet. Returns how many cards that were.
    private static func markOne(of keys: [PrintingKey], in file: inout GameUserFile) -> Int {
        let rows = Dictionary(file.collection.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        var sale = file.forSale
        var places = Dictionary(sale.enumerated().map { ($0.element.key, $0.offset) }, uniquingKeysWith: { first, _ in first })
        var marked = 0
        for key in keys {
            guard let row = rows[key] else { continue }
            if let i = places[key] {
                guard sale[i].count < row.count else { continue }
                sale[i].count += 1
            } else {
                places[key] = sale.count
                sale.append(SaleEntry(productID: key.productID, finish: key.finish, count: 1, name: row.name))
            }
            marked += 1
        }
        file.forSale = sale
        return marked
    }

    private static func name(_ action: BulkAction, changed: Int, of all: Int, in file: GameUserFile) -> ChangeName {
        let title = "\(changed) Card\(changed == 1 ? "" : "s")"
        let text = changed == all ? "\(all) cards" : "\(changed) of \(all) cards"
        switch action {
        case .addOne: return ChangeName(menu: "Add One Each of \(title)", done: "Added one each of \(text)")
        case .removeOne: return ChangeName(menu: "Remove One Each of \(title)", done: "Removed one each of \(text)")
        case .markForSale: return ChangeName(menu: "Mark \(title) for Sale", done: "Marked \(text) for sale")
        case .remove: return ChangeName(menu: "Remove \(title)", done: "Removed \(text)")
        case .addToDeck(let id, _):
            let deck = file.decks.first { $0.id == id }?.name ?? ""
            return ChangeName(menu: "Add \(title) to \(deck)", done: "Added \(text) to \(deck)")
        }
    }
}

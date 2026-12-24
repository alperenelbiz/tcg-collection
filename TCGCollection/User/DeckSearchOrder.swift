/// The order of a deck's search, and with it what Enter adds: the first card. The catalog gives its cards by name; a person
/// who types "anger" and Enter means Anger, not Angelic Anger. Pure.
nonisolated enum DeckSearchOrder {
    /// The card of that very name, then the names that start with the text, then those with a word that does, then the rest;
    /// within each, the order given. All of them as given for a text without a word.
    static func ranked(_ cards: [CardSummary], text: String) -> [CardSummary] {
        let typed = CardName.searchKey(text)
        guard !typed.isEmpty else { return cards }
        var ranks: [[CardSummary]] = [[], [], [], []]
        for card in cards {
            let rank = card.id == typed ? 0 : card.id.hasPrefix(typed) ? 1 : card.id.contains(" " + typed) ? 2 : 3
            ranks[rank].append(card)
        }
        return Array(ranks.joined())
    }

    /// `best`: the printings of the best names among all of the game (`QuickAddNames`), in the catalog's order; the rest after them.
    static func merged(best: [[ProductRecord]], rest: [CardSummary]) -> [CardSummary] {
        let first = best.compactMap { printings in
            printings.first.map { CardSummary(id: $0.searchKey, name: $0.cardName, cover: $0, productIDs: printings.map(\.productID)) }
        }
        let ids = Set(first.map(\.id))
        return first + rest.filter { !ids.contains($0.id) }
    }
}

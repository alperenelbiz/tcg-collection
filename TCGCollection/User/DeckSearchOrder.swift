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

    /// A card of the text's very name that the search's limit cut off goes first. `printings`: the catalog's of that key,
    /// newest set first; only for a search without a filter.
    static func with(exact printings: [ProductRecord], in cards: [CardSummary]) -> [CardSummary] {
        guard let cover = printings.first, !cards.contains(where: { $0.id == cover.searchKey }) else { return cards }
        return [CardSummary(id: cover.searchKey, name: cover.cardName, cover: cover, productIDs: printings.map(\.productID))] + cards
    }
}

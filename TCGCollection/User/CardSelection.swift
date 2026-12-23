/// The page a selection opens.
nonisolated enum CardPage: Hashable, Sendable {
    case card(CardTarget)
    case unknownPrinting(UnknownPrinting)
    case unknownCard(UnknownCard)
}

/// The card a list has selected: what the panel beside the list needs to show and change its counts. It is kept with the
/// list's state, and outlives its cell: `−` to 0 takes a card out of the Collection, and the panel's `+` brings it back.
nonisolated struct CardSelection: Hashable, Sendable {
    /// The list's own id of the cell. A cell is the selected one when its id is this, whatever else changed since the click
    /// (a new pin shows another printing in a Wanted cell).
    let id: String
    let gameID: String
    /// "" for a printing that left the catalog.
    let cardKey: String
    /// The cell's name: what the panel shows until the catalog has answered, and for a card that left the catalog.
    let name: String
    /// Nil for a wanted card that left the catalog.
    let productID: Int?
    /// The cell's finish; nil where a cell is a card.
    let finish: String?
    /// The cell stands for a card, not for one printing (All cards, Wanted, a deck's search): the panel has a menu of the
    /// card's other printings.
    let offersPrintings: Bool
    let page: CardPage

    /// The same cell on another printing of its card, chosen in the panel: the counts, the keys and the card page then mean
    /// that printing.
    func showing(printing productID: Int) -> CardSelection {
        CardSelection(id: id, gameID: gameID, cardKey: cardKey, name: name, productID: productID, finish: nil,
                      offersPrintings: offersPrintings,
                      page: .card(CardTarget(gameID: gameID, cardKey: cardKey, startProductID: productID)))
    }
}

/// One "For sale" row of the panel: its title, and the finish whose for-sale count it changes.
nonisolated struct ForSaleRow: Equatable, Sendable {
    let title: String
    let finish: String
}

nonisolated enum CardPanelRules {
    /// The user folder counts for-sale copies per finish. With one owned finish (or none: then the first line's) the row is
    /// just "For sale"; with several, one row per owned finish, named by it. A finish with copies for sale always has its
    /// row, also when its owned copies are gone.
    static func forSaleRows(finishes: [String], owned: [String: Int], forSale: [String: Int]) -> [ForSaleRow] {
        let shown = finishes.filter { owned[$0, default: 0] > 0 || forSale[$0, default: 0] > 0 }
        if shown.count > 1 { return shown.map { ForSaleRow(title: "For sale · \($0)", finish: $0) } }
        guard let only = shown.first ?? finishes.first else { return [] }
        return [ForSaleRow(title: "For sale", finish: only)]
    }
}

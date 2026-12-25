/// The page a selection opens.
nonisolated enum CardPage: Hashable, Sendable {
    case card(CardTarget)
    case unknownPrinting(UnknownPrinting)
    case unknownCard(UnknownCard)
}

/// The card a list has selected: what the panel beside the list needs to show and change its counts. It is kept with the
/// list's state, and outlives its cell: `−` to 0 takes a card out of the Collection, and the panel's `+` brings it back.
nonisolated struct CardSelection: Hashable, Sendable {
    /// The list's own id of the cell. A cell is the selected one when its id is this, whatever else changed since the click;
    /// the selection then follows the cell (`following`).
    let id: String
    let gameID: String
    /// "" for a printing that left the catalog.
    let cardKey: String
    /// The cell's name: what the panel shows until the catalog has answered, and for a card that left the catalog.
    let name: String
    /// The printing shown; nil for a wanted card that left the catalog.
    let productID: Int?
    /// The printing as the cell had it, so the panel shows it at once; nil when it left the catalog.
    let product: ProductRecord?
    /// The cell's finish; nil where a cell is a card.
    let finish: String?
    /// The cell stands for a card, not for one printing (All cards, Wanted, a deck's search): the panel has a menu of the
    /// card's other printings.
    let offersPrintings: Bool
    let page: CardPage
    /// The printing was chosen in the panel's menu; it is not the cell's.
    let isPicked: Bool
    /// The printing a deck's row was given (A18), not only shows: a row that is taken to 0 gets it back with `+`.
    let deckPrinting: Int?

    /// A cell of a printing or a card that the catalog has.
    init(id: String, product: ProductRecord, cardKey: String, name: String, finish: String?, offersPrintings: Bool,
         deckPrinting: Int? = nil) {
        self.init(id: id, gameID: product.gameID, cardKey: cardKey, name: name, productID: product.productID, product: product,
                  finish: finish, offersPrintings: offersPrintings,
                  page: .card(CardTarget(gameID: product.gameID, cardKey: cardKey, startProductID: product.productID)),
                  deckPrinting: deckPrinting)
    }

    init(id: String, unknownPrinting printing: UnknownPrinting) {
        self.init(id: id, gameID: printing.gameID, cardKey: "", name: printing.name, productID: printing.key.productID,
                  product: nil, finish: printing.key.finish, offersPrintings: false, page: .unknownPrinting(printing))
    }

    init(id: String, unknownCard card: UnknownCard) {
        self.init(id: id, gameID: card.gameID, cardKey: card.cardKey, name: card.name, productID: nil, product: nil,
                  finish: nil, offersPrintings: false, page: .unknownCard(card))
    }

    private init(id: String, gameID: String, cardKey: String, name: String, productID: Int?, product: ProductRecord?,
                 finish: String?, offersPrintings: Bool, page: CardPage, isPicked: Bool = false, deckPrinting: Int? = nil) {
        self.id = id
        self.gameID = gameID
        self.cardKey = cardKey
        self.name = name
        self.productID = productID
        self.product = product
        self.finish = finish
        self.offersPrintings = offersPrintings
        self.page = page
        self.isPicked = isPicked
        self.deckPrinting = deckPrinting
    }

    /// What a new row in the user's file is named: the printing's own name, with its bracket.
    var savedName: String { product?.name ?? name }

    /// The same cell on another printing of its card, chosen in the panel: the counts, the keys and the card page then mean
    /// that printing.
    func showing(_ printing: ProductRecord) -> CardSelection {
        CardSelection(id: id, gameID: gameID, cardKey: cardKey, name: name, productID: printing.productID, product: printing,
                      finish: nil, offersPrintings: offersPrintings,
                      page: .card(CardTarget(gameID: gameID, cardKey: cardKey, startProductID: printing.productID)), isPicked: true)
    }

    /// The selection once its cell gives `cell`: the ring is on what the cell shows (a filter, a pin or a deck's line may
    /// show another printing by now), so the panel and the keys must mean the same. A printing picked in the panel stays,
    /// and so does a card whose cell is gone (nil).
    func following(_ cell: CardSelection?) -> CardSelection {
        guard let cell, cell.id == id, !isPicked else { return self }
        return cell
    }

    /// What a press on `cell` selects: on the selected cell a printing picked in the panel stays.
    static func pressing(_ cell: CardSelection, selected: CardSelection?) -> CardSelection {
        guard let selected, selected.id == cell.id else { return cell }
        return selected.following(cell)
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

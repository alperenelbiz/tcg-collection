import CoreGraphics

/// The card whose art stands in the deck page's header, and which part of its picture the art is. Pure.
nonisolated enum DeckCover {
    /// The sections a deck is named after, the most telling first.
    private static let leads = ["commander", "legend", "champion", "legends"]
    /// Cut off the art's sides, so that no frame edge stands in the band.
    private static let sideInset: CGFloat = 0.03
    /// Width to height.
    private static let cardShape: CGFloat = 63.0 / 88.0

    /// The first card with a printing in the first of `leads` that has one; else the deck's dearest card. Without any
    /// price the deck's first card.
    static func product(_ sections: [DeckSectionView]) -> ProductRecord? {
        for lead in leads {
            if let shown = sections.first(where: { $0.id == lead })?.groups.flatMap(\.lines).lazy.compactMap(\.shown).first { return shown }
        }
        var best: (product: ProductRecord, amount: Double)?
        for line in sections.flatMap(\.groups).flatMap(\.lines) {
            guard let shown = line.shown else { continue }
            let amount = line.shownPrice?.amount ?? -1
            if best.map({ amount > $0.amount }) ?? true { best = (shown, amount) }
        }
        return best?.product
    }

    /// Where the art is on a card of `game`, in parts of the card.
    static func art(game: String) -> CGRect {
        switch game {
        case "yu-gi-oh": CGRect(x: 0.12, y: 0.185, width: 0.76, height: 0.515)
        case "riftbound": CGRect(x: 0.05, y: 0.05, width: 0.90, height: 0.50)
        case "cyberpunk": CGRect(x: 0.04, y: 0.08, width: 0.92, height: 0.50)
        default: CGRect(x: 0.07, y: 0.11, width: 0.86, height: 0.44)
        }
    }

    /// The height on the card, in parts of it, that the band is centred on: where faces usually are.
    private static func faces(game: String) -> CGFloat {
        switch game {
        case "yu-gi-oh": 0.32
        case "riftbound": 0.22
        case "cyberpunk": 0.31
        default: 0.235
        }
    }

    /// The whole card's frame in a band's space, so that the art's width fills the band and its faces are in it.
    static func card(game: String, band: CGSize) -> CGRect {
        let art = art(game: game).insetBy(dx: sideInset, dy: 0), width = band.width / art.width, height = width / cardShape
        let top = max(art.minY * height, min(faces(game: game) * height - band.height / 2, art.maxY * height - band.height))
        return CGRect(x: -art.minX * width, y: -top, width: width, height: height)
    }
}

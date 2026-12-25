import Foundation

/// A deck as one picture: everything the drawing needs but the pictures' bytes. Taken when "Export…" is pressed.
nonisolated struct DeckImage: Sendable, Equatable {
    let name: String
    /// "Commander".
    let format: String
    let gameID: String
    /// All cards of the deck under their headings, by name.
    let headings: [DeckHeading]
    /// The picture of each card (`DeckLine.id`); one without a printing has none, and shows its name.
    let pictures: [String: URL]
    /// The card whose art stands behind the name.
    let cover: URL?

    var cards: Int { headings.reduce(0) { $0 + $1.count } }

    /// Nil for a deck without cards. The headings are the page's with its cards by type and by name, whatever is chosen there.
    init?(_ deck: Deck, content: DeckContent, game: GameDefinition, ygo: YGOPictureIndex?) {
        let format = game.format(deck.format)
        let headings = DeckArrange.headings(content.sections, game: game, format: format, grouping: .type, sort: .name)
        guard !headings.isEmpty else { return nil }
        self.init(name: deck.name, format: format.name, gameID: game.id, headings: headings,
                  pictures: Dictionary(headings.flatMap(\.lines).compactMap { line in
                      line.shown.flatMap { PictureSource.url(for: $0, game: game, ygo: ygo) }.map { (line.id, $0) }
                  }, uniquingKeysWith: { first, _ in first }),
                  cover: DeckCover.product(content.sections).flatMap { PictureSource.url(for: $0, game: game, ygo: ygo) })
    }

    init(name: String, format: String, gameID: String, headings: [DeckHeading], pictures: [String: URL], cover: URL?) {
        self.name = name
        self.format = format
        self.gameID = gameID
        self.headings = headings
        self.pictures = pictures
        self.cover = cover
    }
}

/// Picked cards of a list as one picture.
nonisolated struct CardsImage: Sendable, Equatable {
    struct Card: Sendable, Equatable {
        let name: String
        /// "222/219 · Foil"; a wanted card without a pin: "Any printing".
        let detail: String
        let count: Int
        let price: ShownPrice?
        let picture: URL?
    }

    /// "For Sale".
    let title: String
    let cards: [Card]

    /// "12 cards", "$706.85", "+ 1 without a price"; the prices only when they are shown.
    func facts(prices: Bool) -> (cards: Int, sum: String?, note: String?) {
        let copies = cards.reduce(0) { $0 + $1.count }
        guard prices else { return (copies, nil, nil) }
        let priced = cards.filter { $0.price != nil }
        let sum = priced.reduce(0.0) { $0 + ($1.price?.amount ?? 0) * Double($1.count) }
        let without = cards.count - priced.count
        return (copies, priced.isEmpty ? nil : CardFacts.priceText(ShownPrice(amount: sum, isLow: false)),
                without == 0 ? nil : priced.isEmpty ? "\(without) without a price" : "+ \(without) without a price")
    }

    static func forSale(_ entries: [CollectionEntry], game: GameDefinition, ygo: YGOPictureIndex?) -> CardsImage {
        CardsImage(title: PDFList.forSale.title, cards: entries.map { entry in
            Card(name: entry.name, detail: detail(entry.product, finish: entry.row.finish), count: entry.row.count, price: entry.price,
                 picture: entry.product.flatMap { PictureSource.url(for: $0, game: game, ygo: ygo) })
        })
    }

    static func wanted(_ cards: [WantedCard], game: GameDefinition, ygo: YGOPictureIndex?) -> CardsImage {
        CardsImage(title: PDFList.wanted.title, cards: cards.map { card in
            Card(name: card.name, detail: card.showsPin ? detail(card.shown, finish: card.entry.pin?.finish ?? "") : "Any printing",
                 count: card.total, price: card.price,
                 picture: card.shown.flatMap { PictureSource.url(for: $0, game: game, ygo: ygo) })
        })
    }

    private static func detail(_ product: ProductRecord?, finish: String) -> String {
        let isNormal = finish.isEmpty || finish.caseInsensitiveCompare("Normal") == .orderedSame
        return [product?.number ?? "", isNormal ? "" : finish].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// What one image export makes.
nonisolated struct ImageJob: Sendable, Equatable {
    enum Subject: Sendable, Equatable {
        case deck(DeckImage)
        case cards(CardsImage)
    }

    let subject: Subject
    let fileName: String

    init(_ deck: DeckImage) {
        subject = .deck(deck)
        fileName = Self.fileName(deck.name)
    }

    /// `riftbound-for-sale-2026-12-25.png`, as the list's PDF.
    init(_ cards: CardsImage, list: PDFList, gameID: String, date: Date, timeZone: TimeZone) {
        subject = .cards(cards)
        fileName = String(ListPDF.fileName(gameID: gameID, list: list, date: date, timeZone: timeZone).dropLast(3)) + "png"
    }

    /// Every picture it needs, each once.
    var pictures: [URL] {
        let all: [URL?] = switch subject {
        case .deck(let deck): [deck.cover] + deck.headings.flatMap(\.lines).map { deck.pictures[$0.id] }
        case .cards(let image): image.cards.map(\.picture)
        }
        var seen: Set<URL> = []
        return all.compactMap { $0 }.filter { seen.insert($0).inserted }
    }

    var hasPrices: Bool {
        if case .cards(let image) = subject { image.cards.contains { $0.price != nil } } else { false }
    }

    /// A deck's name as a file name: no character a file system or a mail program minds.
    private static func fileName(_ name: String) -> String {
        let kept = name.map { character in
            character.isLetter || character.isNumber || " -_'".contains(character) ? character : " "
        }
        let words = String(kept).split(separator: " ").joined(separator: " ")
        return (words.isEmpty ? "Deck" : String(words.prefix(80))) + ".png"
    }
}

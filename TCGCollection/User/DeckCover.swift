import CoreGraphics
import CoreImage

/// The card whose art stands in the deck page's header, and which part of its picture the art is. Pure.
nonisolated enum DeckCover {
    /// The sections a deck is named after, the most telling first.
    private static let leads = ["commander", "legend", "champion", "legends"]
    /// Cut off the art's sides, so that no frame edge stands in the band.
    private static let sideInset: CGFloat = 0.03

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

    /// The most the picture is enlarged, in pixels of the screen to one of its own: past that it looks soft. The sources have
    /// no larger one than about 716 × 1000. Only a band too high for that (the iPhone's) enlarges it more.
    static let mostEnlarged: CGFloat = 1

    /// The picture with its edges a little stronger, for a band: the sources are soft JPEGs, and a high band enlarges them.
    static func sharpened(_ picture: CGImage) -> CGImage {
        let source = CIImage(cgImage: picture)
        let sharp = source.clampedToExtent().applyingFilter("CIUnsharpMask", parameters: [kCIInputRadiusKey: 1.2, kCIInputIntensityKey: 0.6])
        return sharpener.createCGImage(sharp, from: source.extent) ?? picture
    }

    /// One for all: making one is slow.
    private static let sharpener = CIContext(options: [.cacheIntermediates: false])

    /// How wide the art stands in a band, at its right: the whole band where the picture has the pixels for it, else as much as
    /// it can fill sharply, but never lower than the band.
    static func sharpWidth(game: String, picture: CGSize, band: CGSize, displayScale: CGFloat) -> CGFloat {
        let art = art(game: game).insetBy(dx: sideInset, dy: 0)
        let sharp = art.width * picture.width * mostEnlarged / max(displayScale, 1)
        // A little more than the art's height: some frames (Magic's planeswalkers) begin their type line higher.
        let covering = band.height * 1.13 * art.width * picture.width / (art.height * max(picture.height, 1))
        return min(band.width, max(sharp, covering).rounded(.up))
    }

    /// How the art's left runs out over the blurred part of a wide band, slowly at both ends: how much of it shows, and where in its width.
    static let fade: [(shows: Double, at: Double)] = [(0, 0), (0.1, 0.1), (0.5, 0.26), (0.9, 0.42), (1, 0.52)]

    /// How many times the art, every second time mirrored, stands side by side to fill a band from its right.
    static func mirrors(art: CGFloat, band: CGFloat) -> Int { art > 0 ? max(1, Int((band / art).rounded(.up))) : 1 }

    /// The whole card's frame in a band's space, so that the art's width fills the band and its faces are in it.
    static func card(game: String, band: CGSize) -> CGRect {
        let art = art(game: game).insetBy(dx: sideInset, dy: 0), width = band.width / art.width, height = width / CGFloat((Games.game(game) ?? Games.all[0]).cardShape)
        let top = max(art.minY * height, min(faces(game: game) * height - band.height / 2, art.maxY * height - band.height))
        return CGRect(x: -art.minX * width, y: -top, width: width, height: height)
    }
}

import ImageIO
import SwiftUI

/// How large a picture is decoded: the source is always the full size (`PictureSource`), and the decode caps its long
/// side, so a cell's memory does not grow with the source.
nonisolated enum PictureSize: Sendable {
    case cell, page
    /// The art in a band (`CoverPicture`): the whole source, sharpened.
    case cover
    /// A list row's small picture (the iPhone's deck list, A57): 40 pt tall.
    case row
    /// The deck gallery: a card of a pile, up to 201 pt wide, and one of the grid, up to 118 pt.
    case pile, tile

    /// The long side of the decoded picture. A cell: 960 px, enough for the widest gallery cell (316 pt, a picture 461 pt
    /// tall, 922 px at 2×; `CardImageTests`). A page: 1200 px (280 pt wide, 817 px at 2×).
    var maxPixels: Int {
        switch self {
        case .cell: 960
        case .page, .cover: 1200
        // 40 pt at 3×.
        case .row: 128
        #if os(iOS)
        // 250 and 165 pt tall at 3×.
        case .pile: 750
        case .tile: 495
        #else
        case .pile: 576
        case .tile: 344
        #endif
        }
    }

    /// The picture's proportion: the gallery's and the page's 59 : 86; a row's the card's 63 : 88 (the look of A57).
    var aspectRatio: CGFloat {
        self == .row ? 63.0 / 88.0 : 59.0 / 86.0
    }

    var cornerRadius: CGFloat {
        switch self {
        case .cell, .pile, .tile: Theme.pictureRadius
        case .page, .cover: Theme.largePictureRadius
        case .row: Theme.deckRowPictureRadius
        }
    }
}

/// The picture of one printing. Downloaded once by `PictureStore`, decoded off the main actor, kept in memory.
/// While it loads: a flat `raised` block of the final size with a thin edge, no shimmer. With no picture: that block with
/// the card name.
struct CardImage: View {
    let product: ProductRecord?
    let size: PictureSize

    @Environment(AppModel.self) private var model
    @State private var picture: CGImage?
    @State private var missing = false

    private final class Entry {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }
    /// Decoded pictures kept in memory, by picture address and size. An NSCache without a cost limit only gives way under
    /// memory pressure, which macOS signals late: a gallery scrolled end to end held gigabytes (a cell's picture is about
    /// 2.6 MB decoded). Over the limit the cache drops entries; a dropped picture is decoded again from its file on disk.
    static let memoryLimit = 300 * 1024 * 1024
    nonisolated static func cost(of image: CGImage) -> Int { image.bytesPerRow * image.height }
    private static let cache: NSCache<NSString, Entry> = {
        let cache = NSCache<NSString, Entry>()
        cache.totalCostLimit = memoryLimit
        return cache
    }()

    var body: some View {
        Theme.raised
            .aspectRatio(size.aspectRatio, contentMode: .fit)
            .overlay {
                if let picture {
                    Image(decorative: picture, scale: 1).resizable().scaledToFill()
                } else if missing, size != .row, let product {
                    Text(product.cardName)
                        .font(size == .cell ? Theme.lineFont : Theme.bodyFont)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                        .padding(8)
                }
            }
            .overlay {
                if picture == nil { RoundedRectangle(cornerRadius: size.cornerRadius).strokeBorder(Theme.pictureEdge) }
            }
            .clipShape(RoundedRectangle(cornerRadius: size.cornerRadius))
            .task(id: url) { await load() }
    }

    private var url: URL? { product.flatMap { Self.url(for: $0, model: model) } }

    static func url(for product: ProductRecord, model: AppModel) -> URL? {
        guard let game = Games.game(product.gameID) else { return nil }
        return PictureSource.url(for: product, game: game, ygo: model.ygoIndex)
    }

    private func load() async {
        picture = nil
        missing = false
        guard let url else {
            missing = true
            return
        }
        let loaded = await Self.picture(at: url, size: size, model: model)
        guard !Task.isCancelled else { return }
        picture = loaded
        missing = loaded == nil
    }

    /// From memory, else from `PictureStore`, decoded; nil when there is none.
    static func picture(at url: URL, size: PictureSize, model: AppModel) async -> CGImage? {
        if let hit = cached(at: url, size: size) { return hit }
        guard let data = await model.pictures.data(for: url), let decoded = await decode(data, size: size) else { return nil }
        cache.setObject(Entry(decoded.image), forKey: key(url, size), cost: cost(of: decoded.image))
        return decoded.image
    }

    /// Only from memory: for a view's first frame.
    static func cached(at url: URL, size: PictureSize) -> CGImage? { cache.object(forKey: key(url, size))?.image }

    #if DEBUG
    static func forgetPictures() { cache.removeAllObjects() }
    #endif

    private static func key(_ url: URL, _ size: PictureSize) -> NSString { "\(url.absoluteString)@\(size)" as NSString }

    /// Off the main actor and off the `PictureStore` actor.
    @concurrent private nonisolated static func decode(_ data: Data, size: PictureSize) async -> DecodedPicture? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: size.maxPixels]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return DecodedPicture(image: size == .cover ? DeckCover.sharpened(image) : image)
    }
}

/// A `CGImage` does not change once made; the box carries it from the decoding task to the view.
private nonisolated struct DecodedPicture: @unchecked Sendable {
    let image: CGImage
}

import SwiftUI

/// The art of a card (`CoverPicture`), fading into the ground at its left.
struct CoverArt: View {
    let product: ProductRecord
    let band: CGSize

    var body: some View {
        CoverPicture(product: product, band: band)
            .overlay {
                // The facts may end over its first quarter: there they still read (4.5:1 on white art).
                LinearGradient(stops: [.init(color: Theme.ground, location: 0),
                                       .init(color: Theme.ground.opacity(0.87), location: 0.27),
                                       .init(color: Theme.ground.opacity(0.1), location: 0.7),
                                       .init(color: Theme.ground.opacity(0.1), location: 1)],
                               startPoint: .leading, endPoint: .trailing)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The art of a card, cut out of its picture to fill `band`. Where the picture has too few pixels for that, the art stands at the
/// right, as large as it is sharp (`DeckCover.sharpWidth`), and runs out into itself blurred. Nothing while the picture loads or when there is none.
struct CoverPicture: View {
    let product: ProductRecord
    let band: CGSize
    /// The art always fills `band`: a small round or square picture, where a blurred part would show.
    var fills = false
    @Environment(AppModel.self) private var model
    @Environment(\.displayScale) private var displayScale
    @State private var loaded: (url: URL, picture: CGImage)?

    var body: some View {
        let url = CardImage.url(for: product, model: model)
        // From memory in the first frame: scrolled back into sight it is a new view.
        let picture = url.flatMap { loaded?.url == $0 ? loaded?.picture : CardImage.cached(at: $0, size: .cover) }
        ZStack(alignment: .topTrailing) {
            if let picture {
                let width = fills ? band.width : DeckCover.sharpWidth(game: product.gameID, picture: CGSize(width: picture.width, height: picture.height),
                                                                              band: band, displayScale: displayScale)
                if width < band.width {
                    let sharp = CGSize(width: width, height: band.height)
                    #if os(iOS)
                    // Nearly as wide as the band: the art enlarged to the band has the same colours behind it.
                    art(picture, band).blur(radius: 24, opaque: true).clipped()
                    art(picture, sharp)
                        .mask { LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: UnitPoint(x: 0.4, y: 0.5)) }
                    #else
                    // Much wider than the art: it goes on mirrored, so that the colours meet where the sharp part ends.
                    mirrored(picture, sharp).blur(radius: 24, opaque: true).clipped()
                    art(picture, sharp)
                        .mask { LinearGradient(stops: DeckCover.fade.map { .init(color: .black.opacity($0.shows), location: $0.at) },
                                               startPoint: .leading, endPoint: .trailing) }
                    #endif
                } else {
                    art(picture, band)
                }
            }
        }
        .frame(width: band.width, height: band.height, alignment: .topTrailing)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: url) {
            guard let url, let picture = await CardImage.picture(at: url, size: .cover, model: model), !Task.isCancelled else { return }
            loaded = (url, picture)
        }
    }

    #if os(macOS)
    /// The art at the band's right, and from there to its left again and again, every second one mirrored.
    private func mirrored(_ picture: CGImage, _ size: CGSize) -> some View {
        HStack(spacing: 0) {
            ForEach((0..<DeckCover.mirrors(art: size.width, band: band.width)).reversed(), id: \.self) { index in
                art(picture, size).scaleEffect(x: index.isMultiple(of: 2) ? 1 : -1)
            }
        }
        .frame(width: band.width, height: band.height, alignment: .trailing)
        .clipped()
    }
    #endif

    private func art(_ picture: CGImage, _ band: CGSize) -> some View {
        let card = DeckCover.card(game: product.gameID, band: band)
        return Image(decorative: picture, scale: 1)
            .resizable()
            .interpolation(.high)
            .scaledToFill()
            .frame(width: card.width, height: card.height)
            .offset(x: card.minX, y: card.minY)
            .frame(width: band.width, height: band.height, alignment: .topLeading)
            .clipped()
    }
}

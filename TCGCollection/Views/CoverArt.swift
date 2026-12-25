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

/// The art of a card, cut out of its picture to fill `band`. Nothing while the picture loads or when there is none.
struct CoverPicture: View {
    let product: ProductRecord
    let band: CGSize
    @Environment(AppModel.self) private var model
    @State private var loaded: (url: URL, picture: CGImage)?

    var body: some View {
        let url = CardImage.url(for: product, model: model), card = DeckCover.card(game: product.gameID, band: band)
        // From memory in the first frame: scrolled back into sight it is a new view.
        let picture = url.flatMap { loaded?.url == $0 ? loaded?.picture : CardImage.cached(at: $0, size: .page) }
        ZStack(alignment: .topLeading) {
            if let picture {
                Image(decorative: picture, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: card.width, height: card.height)
                    .offset(x: card.minX, y: card.minY)
                    .frame(width: band.width, height: band.height, alignment: .topLeading)
                    .clipped()
            }
        }
        .frame(width: band.width, height: band.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: url) {
            guard let url, let picture = await CardImage.picture(at: url, size: .page, model: model), !Task.isCancelled else { return }
            loaded = (url, picture)
        }
    }
}

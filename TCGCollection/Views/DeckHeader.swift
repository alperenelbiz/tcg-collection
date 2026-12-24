#if os(macOS)
import SwiftUI

/// The top of the Mac's deck page, up to the window's top edge: the deck's name, one line of facts, and the art of its cover
/// card fading into the ground. In a narrow page the name is cut, then the art goes, never the facts.
struct DeckHeader: View {
    let name: String
    let format: String
    /// Nil until the deck is read.
    let summary: DeckSummary?
    let cover: ProductRecord?
    @Binding var focus: DeckFocus?

    @Environment(AppModel.self) private var model
    @State private var factsWidth: CGFloat = 0

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let leading = max(Theme.deckMargin, Theme.windowButtonsWidth - geometry.frame(in: .global).minX)
            let room = width - leading - Theme.deckMargin
            let besideArt = width * Theme.deckHeaderTextPart - leading
            let showsArt = cover != nil && factsWidth <= besideArt
            VStack(alignment: .leading, spacing: 0) {
                Text(name)
                    .font(Theme.deckTitleFont)
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(name)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("deck-header-name")
                    .frame(maxWidth: max(showsArt ? besideArt : room, 0), alignment: .leading)
                if let summary {
                    DeckFacts(format: format, summary: summary, focus: $focus)
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { factsWidth = $0 }
                        // One line or two, about the same middle.
                        .frame(maxWidth: max(room, 0), minHeight: Theme.deckFactsHeight, alignment: .leading)
                }
            }
            .padding(.leading, leading)
            .padding(.top, Theme.deckHeaderTop)
            .frame(width: width, height: Theme.deckHeaderHeight, alignment: .topLeading)
            .background(alignment: .trailing) {
                if showsArt, let cover {
                    CoverArt(product: cover, band: CGSize(width: width * Theme.deckHeaderArtPart, height: Theme.deckHeaderHeight))
                        // Else the art of the deck before stands behind this one's name until its own is loaded.
                        .id(CardImage.url(for: cover, model: model))
                }
            }
        }
        .frame(height: Theme.deckHeaderHeight)
        .background(Theme.ground)
        .overlay(alignment: .bottom) { Theme.rule.frame(height: 1).accessibilityHidden(true) }
        .contentShape(Rectangle())
        // It stands where a title bar would.
        .gesture(WindowDragGesture())
        .allowsWindowActivationEvents(true)
        // Else the next missing card would find the page faded.
        .onChange(of: summary?.missing) { _, missing in if missing == 0, focus == .missing { focus = nil } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("deck-header")
    }
}

/// "Commander   100 cards   $257.65   5 missing $88.63". A press on the missing ones fades the other cards.
private struct DeckFacts: View {
    let format: String
    let summary: DeckSummary
    @Binding var focus: DeckFocus?
    @Environment(AppModel.self) private var model

    var body: some View {
        // Closer together, then on two lines, before anything is cut.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.deckFactSpacing) { facts(spacing: Theme.deckFactSpacing) }
            HStack(spacing: Theme.deckFactNarrowSpacing) { facts(spacing: Theme.deckFactNarrowSpacing) }
            FlowLayout(spacing: Theme.deckFactNarrowSpacing, lineSpacing: 0) { facts(spacing: Theme.deckFactNarrowSpacing) }
        }
        .font(Theme.bodyFont)
        .monospacedDigit()
        .lineLimit(1)
    }

    @ViewBuilder private func facts(spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            Text(format).foregroundStyle(Theme.muted)
            Text("\(Text("\(summary.cards)").fontWeight(.semibold).foregroundStyle(Theme.text)) \(Text(summary.cards == 1 ? "card" : "cards").foregroundStyle(Theme.muted))")
            if let price = summary.price {
                Text(price)
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.text)
                    .help(summary.priceNote.map { "\(price) \($0)" } ?? "")
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary.sentence)
        .accessibilityValue(format)
        .accessibilityIdentifier("deck-summary")
        if summary.missing > 0 { missing }
    }

    @ViewBuilder private var missing: some View {
        // Under the card search there is no card to fade.
        if model.deckSearch.isOver {
            missingText
                .fixedSize()
                .accessibilityLabel(summary.missingText ?? "")
                .accessibilityIdentifier("deck-header-missing")
        } else {
            missingButton
        }
    }

    private var missingText: some View {
        Text("\(Text("\(summary.missing) missing").fontWeight(.semibold))\(summary.missingCost.map { " \($0)" } ?? "")")
            .foregroundStyle(Theme.riskText)
    }

    private var missingButton: some View {
        let isOn = summary.valid(focus) == .missing
        return Button { focus = isOn ? nil : .missing } label: {
            missingText
                .padding(Theme.deckFactPadding)
                .background(isOn ? Theme.raised : .clear, in: RoundedRectangle(cornerRadius: Theme.pictureRadius))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        // The fill reaches past the text, which stands where the other facts do.
        .padding(.horizontal, -Theme.deckFactPadding.leading)
        .padding(.vertical, -Theme.deckFactPadding.top)
        .help(isOn ? "Show all cards alike" : "Fade the other cards")
        .accessibilityLabel(summary.missingText ?? "")
        .accessibilityHint(isOn ? "Shows all cards alike" : "Fades the other cards")
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("deck-header-missing")
    }
}

/// The art of a card, cut out of its picture, fading into the ground at its left. Nothing while the picture loads or when
/// there is none.
private struct CoverArt: View {
    let product: ProductRecord
    let band: CGSize
    @Environment(AppModel.self) private var model
    @State private var picture: CGImage?

    var body: some View {
        let url = CardImage.url(for: product, model: model), card = DeckCover.card(game: product.gameID, band: band)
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
                    .overlay {
                        // The facts may end over its first quarter: there they still read (4.5:1 on white art).
                        LinearGradient(stops: [.init(color: Theme.ground, location: 0),
                                               .init(color: Theme.ground.opacity(0.87), location: 0.27),
                                               .init(color: Theme.ground.opacity(0.1), location: 0.7),
                                               .init(color: Theme.ground.opacity(0.1), location: 1)],
                                       startPoint: .leading, endPoint: .trailing)
                    }
            }
        }
        .frame(width: band.width, height: band.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: url) {
            picture = nil
            guard let url, let loaded = await CardImage.picture(at: url, size: .page, model: model), !Task.isCancelled else { return }
            picture = loaded
        }
    }
}

extension View {
    /// The page under the deck's header, which draws under the title bar. The window keeps its buttons, its toolbar and its
    /// title (Mission Control, the Window menu), without the bar's own ground and text. No header: an ordinary page.
    func deckHeader(_ header: DeckHeader?) -> some View {
        VStack(spacing: 0) {
            if let header { header }
            self
        }
        .ignoresSafeArea(.container, edges: header == nil ? [] : .top)
        .toolbar(removing: header == nil ? nil : .title)
        .toolbarBackgroundVisibility(header == nil ? .automatic : .hidden, for: .windowToolbar)
    }
}
#endif

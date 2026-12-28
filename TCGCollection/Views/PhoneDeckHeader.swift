#if os(iOS)
import SwiftUI

/// The iPhone's deck page: the header, then `content` in the same scroll view.
struct PhoneDeckPage<Content: View>: View {
    let name: String
    let format: String
    /// Nil until the deck is read.
    let summary: DeckSummary?
    let isActive: Bool
    let cover: ProductRecord?
    @Binding var focus: DeckFocus?
    @ViewBuilder let content: Content

    var body: some View {
        PhoneArtPage(name: name, cover: cover, identifier: "deck") {
            if let summary { PhoneDeckFacts(format: format, summary: summary, isActive: isActive, focus: $focus) }
        } content: {
            content
        }
        // Else the next missing card would find the page faded.
        .onChange(of: summary?.missing) { _, missing in if missing == 0, focus == .missing { focus = nil } }
    }
}

/// A page under a card's art: its name and `facts` over the art, then `content` in the same scroll view. The art lies behind the
/// status bar and the navigation bar; when the name reaches the bar, the bar takes the name and a ground of its own.
struct PhoneArtPage<Facts: View, Content: View>: View {
    let name: String
    let cover: ProductRecord?
    /// Of the page's parts: `<identifier>-header`, `-header-name`, `-bar-name`.
    let identifier: String
    /// False: a page that never has art keeps no room for it.
    var keepsArtRoom = true
    /// After the name.
    var marks: [CardMark] = []
    /// A person's page: one without art shows a person over the name.
    var isPerson = false
    @ViewBuilder let facts: Facts
    @ViewBuilder let content: Content

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var scroll = Scroll()

    private struct Scroll: Equatable {
        /// The bars' height, how far the page is pulled down past its top, and whether the name is under the bar.
        var bars: CGFloat = 0
        var pulled: CGFloat = 0
        var passed = false
    }

    var body: some View {
        let artHeight = typeSize.isAccessibilitySize || !keepsArtRoom ? Theme.deckHeaderArtLargeText : Theme.deckHeaderArt
        ScrollView {
            // A lazy stack: a deck has a hundred rows.
            LazyVStack(alignment: .leading, spacing: 0) {
                PhoneArtHeader(name: name, cover: cover, identifier: identifier, marks: marks, isPerson: isPerson, artHeight: artHeight,
                               above: scroll.bars + scroll.pulled) { facts }
                content
            }
            .padding(.bottom, Theme.margin)
        }
        .onScrollGeometryChange(for: Scroll.self) { geometry in
            let y = geometry.contentOffset.y + geometry.contentInsets.top
            return Scroll(bars: geometry.contentInsets.top, pulled: max(0, -y), passed: y >= artHeight)
        } action: { _, now in scroll = now }
        .overlay(alignment: .top) {
            // Fixed to the screen, not to the art: the clock and the buttons read wherever the art stands.
            if cover != nil, !scroll.passed {
                LinearGradient(stops: [.init(color: Theme.ground.opacity(Theme.deckArtBarShade), location: 0),
                                       .init(color: Theme.ground.opacity(Theme.deckArtBarShade), location: 0.8),
                                       .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)
                    .frame(height: scroll.bars + 24)
                    .ignoresSafeArea(edges: .top)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .toolbar {
            // In the place of the title, which also names the button back to this page.
            ToolbarItem(placement: .principal) {
                if scroll.passed {
                    Text(name)
                        .font(.headline)
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                        .accessibilityIdentifier("\(identifier)-bar-name")
                } else {
                    Color.clear.frame(width: 1, height: 1).accessibilityHidden(true)
                }
            }
        }
        .toolbarBackground(Theme.ground, for: .navigationBar)
        .toolbarBackgroundVisibility(scroll.passed ? .visible : .hidden, for: .navigationBar)
        .scrollEdgeEffectHidden(!scroll.passed, for: .top)
    }
}

/// The page's name and its facts over the art of its cover card, which fades into the ground. Without a cover the ground alone.
private struct PhoneArtHeader<Facts: View>: View {
    let name: String
    let cover: ProductRecord?
    let identifier: String
    let marks: [CardMark]
    let isPerson: Bool
    let artHeight: CGFloat
    /// How far the art goes on above the header, to the screen's top.
    let above: CGFloat
    @ViewBuilder let facts: Facts

    var body: some View {
        texts
            // The cards need the room at the largest text sizes.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .padding(.horizontal, Theme.margin)
            .padding(.top, artHeight)
            .padding(.bottom, 12)
            // Before the art, which is as wide as this.
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { if cover != nil { shade } }
            .background {
                if let cover {
                    GeometryReader { area in CoverPicture(product: cover, band: area.size) }
                        .overlay(Theme.ground.opacity(Theme.deckArtShade))
                        .padding(.top, -above)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("\(identifier)-header")
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: 4) {
            if isPerson, cover == nil { AvatarPicture(product: nil, size: Theme.profilePersonSize).padding(.bottom, 8) }
            HStack(spacing: Theme.profileRowGap) {
                HeaderName(name: name, identifier: "\(identifier)-header-name")
                if !marks.isEmpty { CardMarksView(marks: marks) }
            }
            facts
        }
    }

    private var shade: some View {
        let dark = Theme.ground.opacity(Theme.deckArtTextShade)
        return VStack(spacing: 0) {
            LinearGradient(colors: [.clear, dark], startPoint: .top, endPoint: .bottom).frame(height: Theme.deckHeaderArt)
            LinearGradient(stops: [.init(color: dark, location: 0), .init(color: dark, location: 0.6), .init(color: Theme.ground, location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
        // With little art above the name the fade begins behind the bar: in that little it would be an edge.
        .padding(.top, artHeight - Theme.deckHeaderArt)
        .accessibilityHidden(true)
    }
}

/// A view of its own: the size follows the text size it is given, which the header limits.
private struct HeaderName: View {
    let name: String
    let identifier: String
    @ScaledMetric(relativeTo: .title2) private var size = Theme.deckNameSize

    var body: some View {
        Text(name)
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(Theme.text)
            .lineLimit(2)
            .truncationMode(.tail)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(identifier)
    }
}

/// "Commander  **100** cards  **$257.65**  **5 missing** $88.63", on more lines where they do not fit. A tap on the missing ones
/// fades the other cards.
private struct PhoneDeckFacts: View {
    let format: String
    let summary: DeckSummary
    let isActive: Bool
    @Binding var focus: DeckFocus?

    var body: some View {
        // Closer together before the last one goes to a line of its own.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 18) { facts }
            HStack(spacing: 11) { facts }
            FlowLayout(spacing: 18, lineSpacing: 2) { facts }
        }
        .font(Theme.panelFont)
        .monospacedDigit()
    }

    @ViewBuilder private var facts: some View {
        Text(format)
            .foregroundStyle(Theme.muted)
            // This one says it all.
            .accessibilityLabel(summary.sentence)
            .accessibilityValue(format)
            .accessibilityIdentifier("deck-summary")
        Text("\(Text("\(summary.cards)").fontWeight(.semibold).foregroundStyle(Theme.text)) \(Text(summary.cards == 1 ? "card" : "cards").foregroundStyle(Theme.muted))")
            .accessibilityHidden(true)
        if let price = summary.price {
            Text(price)
                .fontWeight(.semibold)
                .foregroundStyle(Theme.text)
                .accessibilityHidden(true)
        }
        if let text = summary.missingText { missing(text) }
        if !isActive {
            Text("not active")
                .foregroundStyle(Theme.muted)
                .accessibilityIdentifier("deck-header-inactive")
        }
    }

    private func missing(_ spoken: String) -> some View {
        let isOn = summary.valid(focus) == .missing
        let text = Text("\(Text("\(summary.missing) missing").fontWeight(.semibold))\(summary.missingCost.map { " \($0)" } ?? "")")
        // The text alone has a place in the line; the touch target reaches past it.
        return text.hidden()
            .fixedSize()
            .accessibilityHidden(true)
            .overlay {
                Button { focus = isOn ? nil : .missing } label: {
                    text
                        .foregroundStyle(Theme.riskText)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(isOn ? Theme.raised : .clear, in: RoundedRectangle(cornerRadius: Theme.pictureRadius))
                        .frame(minHeight: Theme.toolHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .fixedSize()
                .accessibilityLabel(spoken)
                .accessibilityHint(isOn ? "Shows all cards alike" : "Fades the other cards")
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityIdentifier("deck-header-missing")
            }
    }
}
#endif

import SwiftUI

#if os(iOS)
/// The page scrolls through a hundred cards: only the headings in sight are made.
private typealias PageStack = LazyVStack
#else
private typealias PageStack = VStack
#endif

/// The deck as pictures: piles in a game whose cards are known by their title strip, else a grid. A press selects a card: the
/// card panel (the iPhone's card sheet) shows it large. The counts change there, on the Mac with `+` and `-`, and in the
/// context menu. The iPhone's stands in `PhoneDeckPage`'s scroll view, which also follows the selection.
struct DeckGallery: View {
    let headings: [DeckHeading]
    let game: GameDefinition
    @Bindable var state: DeckScreenState
    #if os(macOS)
    let canChange: Bool
    #endif
    /// The header looks at other cards.
    let isFaded: (DeckLine) -> Bool

    @Environment(AppModel.self) private var model

    #if os(iOS)
    @State private var width: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: 0).accessibilityHidden(true)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            if width > 0 {
                if let strip = game.titleStrip {
                    piles(DeckPiles.columns(headings, width: width, shape: game.cardShape, strip: strip, minStrip: Theme.deckPileMinStrip))
                } else {
                    grid(DeckGrid.layout(headings, width: width, shape: game.cardShape))
                }
            }
        }
        .padding(.horizontal, Theme.margin)
        .padding(.top, 8)
    }
    #else
    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width - 2 * Theme.deckMargin
            if let strip = game.titleStrip {
                let layout = DeckPiles.columns(headings, width: width, shape: game.cardShape, strip: strip)
                page(next: layout.next(from:_:canSelect:)) { piles(layout) }
            } else {
                let layout = DeckGrid.layout(headings, width: width, shape: game.cardShape)
                page(next: layout.next(from:_:canSelect:)) { grid(layout) }
            }
        }
    }

    private func page(next: @escaping (Int, GridMove.Direction, (Int) -> Bool) -> Int, @ViewBuilder _ cards: () -> some View) -> some View {
        ScrollView {
            cards()
                .padding(.leading, Theme.deckMargin)
                .padding(.vertical, Theme.deckGalleryGap)
                .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .accessibilityIdentifier("deck-gallery")
        // `+` and `-` are the deck's here (`DeckWorkspace`).
        .followsSelection(headings.flatMap(\.lines), selected: $state.selected, changesOwned: false, next: next) { $0.selection }
    }
    #endif

    private func piles(_ layout: DeckPiles.Layout) -> some View {
        HStack(alignment: .top, spacing: Theme.deckPileColumnGap) {
            ForEach(layout.columns.indices, id: \.self) { column in
                PageStack(alignment: .leading, spacing: Theme.deckPileGap) {
                    ForEach(layout.columns[column]) { pile in
                        VStack(alignment: .leading, spacing: 0) {
                            title(pile)
                                .frame(width: layout.columnWidth, height: Theme.deckGalleryHeading, alignment: .top)
                            // Each card over the lower end of the one before it.
                            ForEach(pile.heading.lines[pile.lines]) { line in
                                card(line, size: layout.card, title: layout.title,
                                     seen: line.id == pile.heading.lines[pile.lines].last?.id ? nil : layout.strip)
                            }
                        }
                        // Over the cards beside it, which it touches; the card itself stays under the next one.
                        .overlay(alignment: .topLeading) {
                            if let index = pile.heading.lines[pile.lines].firstIndex(where: isSelected).map({ $0 - pile.lines.lowerBound }) {
                                DeckGalleryRing(cardWidth: layout.columnWidth)
                                    .frame(width: layout.columnWidth, height: index == pile.lines.count - 1 ? layout.card.height : layout.strip)
                                    .offset(y: layout.top(of: index, in: pile) - pile.top)
                            }
                        }
                    }
                }
                .frame(width: layout.columnWidth, height: layout.height(of: column), alignment: .topLeading)
            }
        }
    }

    @ViewBuilder private func title(_ pile: DeckPiles.Pile) -> some View {
        if !pile.isContinued {
            DeckGalleryTitle(heading: pile.heading, isSpread: true)
        } else if pile.isNamed {
            Text("\(pile.heading.name), continued")
                #if os(iOS)
                .font(Theme.panelFont)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                #else
                .font(Theme.sectionFont)
                #endif
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Color.clear
        }
    }

    private func grid(_ layout: DeckGrid.Layout) -> some View {
        PageStack(alignment: .leading, spacing: Theme.deckGalleryGap) {
            ForEach(layout.bands, id: \.first?.heading.id) { band in
                HStack(alignment: .top, spacing: Theme.deckTileHeadingGap) {
                    ForEach(band, id: \.heading.id) { part in
                        VStack(alignment: .leading, spacing: 0) {
                            DeckGalleryTitle(heading: part.heading, isSpread: false)
                                .frame(height: Theme.deckGalleryHeading, alignment: .top)
                            VStack(alignment: .leading, spacing: Theme.deckGalleryGap) {
                                ForEach(part.rows, id: \.lowerBound) { row in
                                    HStack(alignment: .top, spacing: Theme.deckTileGap) {
                                        ForEach(part.heading.lines[row]) { line in
                                            card(line, size: layout.size(of: line))
                                                .overlay { if isSelected(line) { DeckGalleryRing(cardWidth: layout.card.width) } }
                                        }
                                    }
                                }
                            }
                        }
                        .frame(width: part.width, alignment: .leading)
                    }
                }
            }
        }
    }

    /// `title`: the height of a card's title in a pile; `seen`: of a covered card.
    private func card(_ line: DeckLine, size: CGSize, title: CGFloat? = nil, seen: CGFloat? = nil) -> some View {
        #if os(iOS)
        let edits = DeckLineEdits(model: model, state: state, card: line.card)
        return DeckGalleryCard(line: line, size: size, title: title, seen: seen, isFaded: isFaded(line), selected: $state.selected)
            .accessibilityActions { edits.actions }
            .contextMenu { edits.items }
        #else
        DeckGalleryCard(line: line, size: size, title: title, seen: seen, isFaded: isFaded(line), selected: $state.selected)
            .accessibilityActions {
                if canChange {
                    if line.card.count < DeckRules.maxCount { Button("Add one copy") { step(line.card, by: 1) } }
                    Button("Remove one copy") { step(line.card, by: -1) }
                }
            }
            .contextMenu {
                Group {
                    Button("Add one copy") { step(line.card, by: 1) }
                        .disabled(line.card.count >= DeckRules.maxCount)
                    Button("Remove one copy") { step(line.card, by: -1) }
                    Divider()
                }
                .disabled(!canChange)
                DeckMoveItems(model: model, state: state, card: line.card)
            }
        #endif
    }

    private func isSelected(_ line: DeckLine) -> Bool { line.selection != nil && line.id == state.selected?.id }

    #if os(macOS)
    private func step(_ card: DeckCard, by delta: Int) {
        model.stepDeckCard(card, by: delta, game: state.gameID, deck: state.deckID)
    }
    #endif
}

/// Around what is seen of the selected card.
private struct DeckGalleryRing: View {
    let cardWidth: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: Theme.deckCardRadius(width: cardWidth) + Theme.selectionRing)
            .strokeBorder(Theme.text, lineWidth: Theme.selectionRing)
            .padding(-Theme.selectionRing)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// "Creatures 28": over a pile the count stands at its right end.
private struct DeckGalleryTitle: View {
    let heading: DeckHeading
    let isSpread: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text(heading.name)
                .fontWeight(.semibold)
                .foregroundStyle(Theme.text)
            if isSpread { Spacer(minLength: 0) }
            Text("\(heading.count)")
                .foregroundStyle(Theme.faint)
                .monospacedDigit()
                .layoutPriority(1)
        }
        #if os(iOS)
        .font(Theme.panelFont)
        // Over one card of a grid there is room for little more than "Champion 1".
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .minimumScaleFactor(0.8)
        #else
        .font(Theme.bodyFont)
        #endif
        .lineLimit(1)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("deck-section-\(heading.id)")
    }
}

/// One card of the gallery, one element for VoiceOver. One without a printing (pending, or not in the catalog) cannot be
/// selected; its menu works.
private struct DeckGalleryCard: View {
    let line: DeckLine
    /// Of the whole card.
    let size: CGSize
    /// In a pile: the height of its title.
    let title: CGFloat?
    /// How much is seen of a covered card; nil for a whole one.
    let seen: CGFloat?
    let isFaded: Bool
    @Binding var selected: CardSelection?

    @Environment(AppModel.self) private var model
    @State private var loaded: (url: URL, picture: CGImage)?

    private var url: URL? { line.shown.flatMap { CardImage.url(for: $0, model: model) } }
    private var pictureSize: PictureSize { title == nil ? .tile : .pile }

    /// From memory in the first frame: a card that moves to another pile is a new view.
    private var picture: CGImage? {
        guard let url else { return nil }
        return loaded?.url == url ? loaded?.picture : CardImage.cached(at: url, size: pictureSize)
    }

    var body: some View {
        cell
            #if os(macOS)
            .help(line.name)
            #endif
            .accessibilityLabel(DeckPage.accessibilityText(line))
            .accessibilityIdentifier("deck-cell-\(line.card.cardKey)-\(line.card.section)")
            .task(id: url) {
                guard let url, let picture = await CardImage.picture(at: url, size: pictureSize, model: model), !Task.isCancelled else { return }
                loaded = (url, picture)
            }
    }

    @ViewBuilder private var cell: some View {
        if let selection = line.selection {
            SelectableCell(selection: selection, selected: $selected) { face }
        } else {
            face
                .accessibilityElement(children: .ignore)
        }
    }

    private var isMissing: Bool { DeckPage.missingText(line) != nil }

    private var face: some View {
        let radius = Theme.deckCardRadius(width: min(size.width, size.height))
        let height = seen ?? size.height
        return art
            .frame(width: size.width, height: size.height)
            // A covered card goes on under the round corners of the next one.
            .frame(height: seen.map { $0 + radius } ?? height, alignment: .top)
            .overlay { Theme.ground.opacity(isFaded ? 1 - Theme.fadedOpacity : isMissing && picture != nil ? Theme.missingShade : 0) }
            .clipShape(RoundedRectangle(cornerRadius: radius))
            .frame(width: size.width, height: height, alignment: .top)
            .overlay { labels.opacity(isFaded ? Theme.fadedOpacity : 1) }
            #if os(iOS)
            .contentShape([.interaction, .accessibility, .contextMenuPreview], Rectangle())
            #else
            .contentShape(Rectangle())
            #endif
    }

    @ViewBuilder private var labels: some View {
        let count = line.card.count > 1 ? "×\(line.card.count)" : nil
        if let title {
            // On a whole card the labels are under the strip, so that its cost is seen.
            let name = name(lines: 1, font: Theme.deckLabelFont).frame(maxWidth: .infinity, minHeight: title, alignment: .leading)
            VStack(alignment: .trailing, spacing: 0) {
                if seen == nil { name.frame(height: title) }
                HStack(spacing: 4) {
                    if seen != nil { name } else { Spacer(minLength: 0) }
                    if isMissing { label(line.price.map { CardFacts.priceText($0) } ?? "missing", Theme.riskText) }
                    if let count { label(count, Theme.text) }
                }
                .frame(height: title)
            }
            .padding(.leading, 8)
            .padding(.trailing, Theme.deckLabelInset)
            .frame(maxHeight: .infinity, alignment: .top)
            #if os(iOS)
            // Larger, a price would lie over the card's title.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            #endif
        } else {
            ZStack(alignment: .bottomTrailing) {
                name(lines: 3, font: Theme.labelFont)
                    .padding(Theme.deckLabelInset)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                if let missing = DeckPage.missingText(line) {
                    missingLabel(missing)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                if let count { label(count, Theme.text).padding(Theme.deckLabelInset) }
            }
            #if os(iOS)
            .dynamicTypeSize(...(size.width < 80 ? DynamicTypeSize.xLarge : .xxxLarge))
            #endif
        }
    }

    private func missingLabel(_ text: String) -> some View {
        #if os(iOS)
        // How wide it is follows the text size.
        ViewThatFits(in: .horizontal) {
            label(text, Theme.riskText)
            label("missing", Theme.riskText)
        }
        #else
        label(size.width < 80 ? "missing" : text, Theme.riskText)
        #endif
    }

    private func label(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(Theme.deckLabelFont)
            .monospacedDigit()
            .foregroundStyle(Theme.ground)
            .lineLimit(1)
            .fixedSize()
            .padding(Theme.deckLabelPadding)
            .background(color, in: RoundedRectangle(cornerRadius: Theme.deckLabelRadius))
    }

    /// Only on a card without its picture.
    @ViewBuilder private func name(lines: Int, font: Font) -> some View {
        if picture == nil {
            Text(line.name)
                .font(font)
                .foregroundStyle(Theme.body)
                .lineLimit(lines)
        } else {
            Color.clear
        }
    }

    /// The whole card: its picture, else a flat block.
    @ViewBuilder private var art: some View {
        if let picture {
            let isUpright = picture.height > picture.width
            Image(decorative: picture, scale: 1, orientation: DeckGrid.isTurned(line) && isUpright ? .right : .up)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .grayscale(isMissing ? 1 : 0)
        } else {
            Theme.raised
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.deckCardRadius(width: min(size.width, size.height))).strokeBorder(Theme.pictureEdge)
                }
        }
    }
}

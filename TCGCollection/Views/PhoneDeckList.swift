#if os(iOS)
import SwiftUI

/// The iPhone's deck list: rows under headings that fold. It stands in a lazy stack, `PhoneDeckPage`'s or the deck panel's, which
/// makes the rows one by one.
struct PhoneDeckList: View {
    @Bindable var state: DeckScreenState
    let headings: [DeckHeading]
    /// The worth waits for the catalog, as the header's does.
    let showsWorth: Bool
    let game: GameDefinition
    let summary: DeckSummary
    /// The page's selection; in the panel the search's.
    @Binding var selected: CardSelection?
    var showsStepper = false
    @Environment(AppModel.self) private var model

    var body: some View {
        let widestPrice = DeckArrange.widestPrice(headings, width: PhoneDeckRow.priceWidth)
        ForEach(headings) { heading in
            PhoneDeckHeading(heading: heading, showsWorth: showsWorth, folded: $state.folded)
                .padding(.top, heading.id == headings.first?.id ? 0 : Theme.phoneHeadingGap)
                .padding(.horizontal, Theme.margin)
            if !state.folded.contains(heading.id) {
                ForEach(heading.lines) { line in
                    // A row with a stepper has no room for the marks, and the panel no button that fades.
                    PhoneDeckRow(line: line, marks: showsStepper ? [] : model.marks(of: line, game: game), widestPrice: widestPrice,
                                 isFaded: !showsStepper && summary.fades(line, focus: state.focus), selected: $selected,
                                 edits: DeckLineEdits(model: model, state: state, card: line.card), showsStepper: showsStepper)
                        .padding(.horizontal, Theme.margin)
                }
            }
        }
    }
}

private struct PhoneDeckHeading: View {
    let heading: DeckHeading
    let showsWorth: Bool
    @Binding var folded: Set<String>
    @ScaledMetric(relativeTo: .subheadline) private var arrowWidth = Theme.deckRowCountWidth

    var body: some View {
        let isFolded = folded.contains(heading.id)
        let worth = showsWorth ? heading.worth.map { CardFacts.priceText(ShownPrice(amount: $0, isLow: false)) } : nil
        Button { fold() } label: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.deckRowSpacing) {
                    title(isFolded).lineLimit(1)
                    Spacer(minLength: 0)
                    price(worth)
                }
                VStack(alignment: .leading, spacing: 0) {
                    title(isFolded)
                    price(worth).padding(.leading, arrowWidth + Theme.deckRowSpacing)
                }
            }
            .font(Theme.panelFont)
            .monospacedDigit()
            .frame(maxWidth: .infinity, minHeight: Theme.phoneRowHeight, alignment: .leading)
            .overlay(alignment: .bottom) { Theme.ruleStrong.frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(["\(heading.name), \(heading.count) \(heading.count == 1 ? "card" : "cards")", worth].compactMap { $0 }
            .joined(separator: ", "))
        .accessibilityValue(isFolded ? "folded" : "open")
        .accessibilityAddTraits([.isHeader, .isButton])
        .accessibilityAction { fold() }
        .accessibilityIdentifier("deck-heading-\(heading.id)")
    }

    private func fold() { folded.formSymmetricDifference([heading.id]) }

    private func title(_ isFolded: Bool) -> some View {
        HStack(spacing: Theme.deckRowSpacing) {
            Image(systemName: isFolded ? "chevron.right" : "chevron.down")
                .font(.caption2.weight(.bold))
                .foregroundStyle(Theme.muted)
                .frame(width: arrowWidth, alignment: .leading)
            Text("\(Text(heading.name).fontWeight(.semibold).foregroundStyle(Theme.text))  \(Text("\(heading.count)").foregroundStyle(Theme.faint))")
        }
    }

    @ViewBuilder private func price(_ worth: String?) -> some View {
        if let worth { Text(worth).foregroundStyle(Theme.faint).fixedSize() }
    }
}

/// One card of the iPhone's deck list: its count, its name, "missing", the game's marks and its price. A tap selects it; one without
/// a printing (pending, or not in the catalog) cannot be selected. A long press has `edits`, as VoiceOver's actions do. In the
/// deck panel a stepper takes the place of count, marks and price; it lies over the part that selects.
struct PhoneDeckRow: View {
    let line: DeckLine
    let marks: [CardMark]
    /// The widest price of the list, so that the marks of all rows stand in one column.
    let widestPrice: String
    /// The header looks at other cards.
    let isFaded: Bool
    @Binding var selected: CardSelection?
    let edits: DeckLineEdits
    var showsStepper = false

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var countWidth = Theme.deckRowCountWidth

    /// Only compared with others, so at one size whatever the text's is.
    static func priceWidth(_ text: String) -> Double {
        (text as NSString).size(withAttributes: [.font: UIFont.monospacedDigitSystemFont(ofSize: UIFont.labelFontSize, weight: .semibold)]).width
    }

    private var isSelected: Bool { line.shown != nil && line.id == selected?.id }
    private var missing: String? { DeckPage.missingText(line) }

    var body: some View {
        cell
            .accessibilityActions { edits.actions }
            .overlay(alignment: .bottomTrailing) { if showsStepper { stepper } }
            .overlay(alignment: .bottom) { Theme.rule.frame(height: 1).accessibilityHidden(true) }
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: Theme.pictureRadius).fill(Theme.selectedRow)
                        .padding(.horizontal, -Theme.deckRowInset)
                }
            }
            .contextMenu { edits.items }
    }

    @ViewBuilder private var cell: some View {
        let identifier = "deck-cell-\(line.card.cardKey)-\(line.card.section)"
        if let selection = line.selection {
            SelectableCell(selection: selection, selected: $selected) { texts }
                .accessibilityLabel(DeckPage.accessibilityText(line, marks: marks))
                .accessibilityIdentifier(identifier)
        } else {
            texts
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(DeckPage.accessibilityText(line))
                .accessibilityIdentifier(identifier)
        }
    }

    private var texts: some View {
        Group {
            switch (showsStepper, typeSize.isAccessibilitySize) {
            case (false, false): oneLine
            case (false, true): twoLines
            case (true, let isLarge): besideStepper(isLarge: isLarge)
            }
        }
        .font(Theme.panelFont)
        .monospacedDigit()
        .opacity(isFaded ? Theme.fadedOpacity : 1)
        .frame(maxWidth: .infinity, minHeight: Theme.phoneRowHeight, alignment: .leading)
        .contentShape([.interaction, .accessibility, .contextMenuPreview], Rectangle())
    }

    /// At the accessibility text sizes the name stands over the stepper's line.
    private func besideStepper(isLarge: Bool) -> some View {
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                             : AnyLayout(HStackLayout(spacing: Theme.deckRowSpacing))
        return layout {
            name.lineLimit(isLarge ? 2 : 1).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, isLarge ? 6 : 0)
            HStack(spacing: Theme.deckRowSpacing) {
                missingWord
                if isLarge { Spacer(minLength: 0) }
                Color.clear.frame(width: CountControl.apartWidth, height: Theme.phoneRowHeight)
            }
        }
    }

    private var stepper: some View {
        CountControl(count: line.card.count, label: "\(line.name), \(edits.sectionName)", maximum: DeckRules.maxCount, prefix: "deck-cell",
                     key: "\(line.card.cardKey)-\(line.card.section)", font: Theme.panelFont, isApart: true) { edits.step($0 - line.card.count) }
            .disabled(!edits.canChange)
    }

    /// Where the name does not fit, the marks' words go, then the marks; then it is cut.
    private var oneLine: some View {
        ViewThatFits(in: .horizontal) {
            oneLine(marks)
            if marks.contains(where: \.isNote) { oneLine(marks.filter { !$0.isNote }) }
            oneLine([])
        }
    }

    private func oneLine(_ marks: [CardMark]) -> some View {
        HStack(spacing: Theme.deckRowSpacing) {
            count
            name.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            missingWord
            end(marks)
        }
    }

    /// The accessibility text sizes.
    private var twoLines: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.deckRowSpacing) {
                count
                name.lineLimit(2)
            }
            ViewThatFits(in: .horizontal) {
                rest(marks)
                rest(marks.filter { !$0.isNote })
                rest([])
                VStack(alignment: .leading, spacing: 0) {
                    missingWord
                    price
                }
            }
            .padding(.leading, countWidth + Theme.deckRowSpacing)
        }
        .padding(.vertical, 6)
    }

    private func rest(_ marks: [CardMark]) -> some View {
        HStack(spacing: Theme.deckRowSpacing) {
            missingWord
            Spacer(minLength: 0)
            end(marks)
        }
    }

    private var count: some View {
        Text("\(line.card.count)")
            .foregroundStyle(missing == nil ? Theme.faint : Theme.riskText)
            .fixedSize()
            .frame(minWidth: countWidth, alignment: .leading)
    }

    private var name: some View {
        ZStack(alignment: .leading) {
            // Selected or not, a row keeps its marks. On a line of its own the name has no marks beside it.
            if !typeSize.isAccessibilitySize { Text(line.name).fontWeight(.semibold).hidden() }
            Text(line.name)
                .fontWeight(isSelected ? .semibold : nil)
                .foregroundStyle(missing != nil ? Theme.riskText : isSelected ? Theme.text : Theme.body)
        }
        .truncationMode(.tail)
    }

    @ViewBuilder private var missingWord: some View {
        if let missing {
            Text(missing)
                .font(Theme.panelLineFont)
                .foregroundStyle(Theme.riskText)
                .fixedSize()
        }
    }

    private func end(_ marks: [CardMark]) -> some View {
        HStack(spacing: Theme.deckRowSpacing) {
            if !marks.isEmpty { CardMarksView(marks: marks) }
            Text(widestPrice)
                .fontWeight(.semibold)
                .hidden()
                .overlay(alignment: .trailing) { price }
                .fixedSize()
        }
        .fixedSize()
    }

    private var price: some View {
        let isAtRisk = missing != nil && line.shownPrice != nil
        return Text(DeckPage.columnPrice(line))
            .fontWeight(isAtRisk ? .semibold : nil)
            .foregroundStyle(isAtRisk ? Theme.riskText : Theme.faint)
            .fixedSize()
    }
}

extension AppModel {
    /// What a row of the deck shows of its card besides the name.
    func marks(of line: DeckLine, game: GameDefinition) -> [CardMark] {
        line.shown.map { CardMarks.marks($0, game: game, ygoType: game.pictures == .ygoprodeck ? ygoType(cardName: $0.cardName) : nil) } ?? []
    }
}

private extension CardMark {
    var isNote: Bool { if case .note = self { true } else { false } }
}

/// What a long press on a card of the deck offers, and the same for VoiceOver, whose actions have no submenus.
struct DeckLineEdits {
    let model: AppModel
    let state: DeckScreenState
    let card: DeckCard

    var canChange: Bool { model.library.canChange(game: state.gameID) }

    @ViewBuilder var items: some View {
        Group {
            Button("Add one copy", systemImage: "plus") { step(1) }
                .disabled(card.count >= DeckRules.maxCount)
            Button("Remove one copy", systemImage: "minus") { step(-1) }
        }
        .disabled(!canChange)
        Divider()
        DeckMoveItems(model: model, state: state, card: card)
    }

    @ViewBuilder var actions: some View {
        if canChange {
            let moves = DeckMoves(model: model, state: state, card: card)
            if card.count < DeckRules.maxCount { Button("Add one copy") { step(1) } }
            Button("Remove one copy") { step(-1) }
            ForEach(moves.others) { section in Button("Move to \(section.name)") { moves.move(to: section.id) } }
            if card.count > 1 {
                ForEach(moves.others) { section in Button("Move one to \(section.name)") { moves.moveOne(to: section.id) } }
            }
            ForEach(moves.others) { section in Button("Add one to \(section.name)") { moves.addOne(to: section.id) } }
        }
    }

    var sectionName: String {
        let format = model.library.deck(game: state.gameID, id: state.deckID)?.format ?? ""
        return Games.game(state.gameID)?.format(format).section(card.section)?.name ?? card.section
    }

    func step(_ delta: Int) { model.stepDeckCard(card, by: delta, game: state.gameID, deck: state.deckID) }
}
#endif

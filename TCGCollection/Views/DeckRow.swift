#if os(macOS)
import SwiftUI

/// One card of the deck's list: its count, its name, "missing", the game's marks and its price. A press selects it; one
/// without a printing (pending, or not in the catalog) cannot be selected, but its count control works. The control is
/// always at the row's end for VoiceOver, and is seen, over the marks and the price, with the pointer on the row or with the
/// keyboard focus in it.
struct DeckRow: View, Equatable {
    let line: DeckLine
    let marks: [CardMark]
    /// The longest price of the list, so that the marks of all rows stand in one column.
    let widestPrice: String
    let sectionName: String
    let canChange: Bool
    /// The summary looks at other cards.
    let isFaded: Bool
    /// The page's selection while it is this row's, else nil.
    let selected: CardSelection?
    let select: (CardSelection?) -> Void
    /// One step of the control, +1 or −1: the caller puts it onto the deck's current count.
    let step: (Int) -> Void

    @State private var hovering = false
    @FocusState private var focused: Bool

    /// Without the two closures, which do the same for the same line: an arrow key draws two rows, not a hundred.
    static func == (a: DeckRow, b: DeckRow) -> Bool {
        a.line == b.line && a.selected == b.selected && a.isFaded == b.isFaded && a.canChange == b.canChange && a.marks == b.marks
            && a.widestPrice == b.widestPrice && a.sectionName == b.sectionName
    }

    /// As the row draws a price.
    static func priceWidth(_ text: String) -> Double {
        let font = NSFont.monospacedDigitSystemFont(ofSize: Theme.bodySize, weight: .semibold)
        return (text as NSString).size(withAttributes: [.font: font]).width
    }

    private var suffix: String { "\(line.card.cardKey)-\(line.card.section)" }
    private var isSelected: Bool { selected != nil }
    private var showsControl: Bool { canChange && (hovering || focused) }

    var body: some View {
        cell
            .overlay(alignment: .trailing) {
                CountControl(count: line.card.count, label: "\(line.name), \(sectionName)", maximum: DeckRules.maxCount,
                             prefix: "deck-cell", key: suffix) { step($0 - line.card.count) }
                    .disabled(!canChange)
                    // Not 0: SwiftUI takes a view of no opacity from VoiceOver too. In black it leaves no trace on the ground.
                    .colorMultiply(showsControl ? .white : .black)
                    .opacity(showsControl ? 1 : 0.011)
            }
            .focused($focused)
            .frame(height: Theme.deckRowHeight)
            .background(alignment: .bottom) { Theme.rule.frame(height: 1) }
            .padding(.horizontal, Theme.deckRowInset)
            .background {
                if isSelected || hovering {
                    RoundedRectangle(cornerRadius: Theme.pictureRadius).fill(isSelected ? Theme.selectedRow : Theme.surface)
                }
            }
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .padding(.horizontal, -Theme.deckRowInset)
    }

    @ViewBuilder private var cell: some View {
        if let selection = line.selection {
            SelectableCell(selection: selection, selected: Binding(get: { selected }, set: select)) { texts }
                .accessibilityLabel(DeckPage.accessibilityText(line, marks: marks))
                .accessibilityIdentifier("deck-cell-\(suffix)")
        } else {
            texts
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(DeckPage.accessibilityText(line))
                .accessibilityIdentifier("deck-cell-\(suffix)")
        }
    }

    /// In a narrow column the marks' words go before the name is cut hard, then the marks.
    private var texts: some View {
        ViewThatFits(in: .horizontal) {
            parts(marks)
            if marks.contains(where: \.isNote) { parts(marks.filter { !$0.isNote }) }
            parts([])
        }
        .font(Theme.bodyFont)
        .opacity(isFaded ? Theme.fadedOpacity : 1)
        .frame(maxHeight: .infinity)
        .contentShape([.interaction, .accessibility], Rectangle())
        .help(line.name)
    }

    private func parts(_ marks: [CardMark]) -> some View {
        let missing = DeckPage.missingText(line), risk = missing == nil ? nil : Theme.riskText
        let price = line.shownPrice == nil ? nil : risk
        return HStack(spacing: Theme.deckRowSpacing) {
            Text("\(line.card.count)")
                .foregroundStyle(risk ?? Theme.faint)
                .monospacedDigit()
                .fixedSize()
                .frame(minWidth: Theme.deckRowCountWidth, alignment: .leading)
            NameWidth {
                // Selected or not, a row keeps its marks.
                Text(line.name).fontWeight(.semibold).lineLimit(1).hidden()
                Text(line.name)
                    .fontWeight(isSelected ? .semibold : nil)
                    .foregroundStyle(risk ?? (isSelected ? Theme.text : Theme.body))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let missing {
                Text(missing)
                    .font(Theme.lineFont)
                    .foregroundStyle(Theme.riskText)
                    .fixedSize()
            }
            HStack(spacing: Theme.deckRowSpacing) {
                if !marks.isEmpty { CardMarksView(marks: marks) }
                Text(widestPrice)
                    .fontWeight(.semibold)
                    .hidden()
                    .overlay(alignment: .trailing) {
                        Text(DeckPage.columnPrice(line))
                            .fontWeight(price == nil ? nil : .semibold)
                            .foregroundStyle(price ?? Theme.faint)
                            .fixedSize()
                    }
                    .monospacedDigit()
                    .fixedSize()
            }
            .opacity(showsControl ? 0 : 1)
            // "missing" stands where it stands under the pointer.
            .frame(minWidth: showsControl || missing != nil ? CountControl.width : nil, alignment: .trailing)
            .fixedSize()
        }
    }
}

/// The name's least width: all of a short one, `deckRowNameWidth` of a long one. It takes what it is given. The first
/// subview is the one measured.
private struct NameWidth: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let name = subviews.first else { return .zero }
        let whole = name.sizeThatFits(.unspecified)
        return CGSize(width: min(whole.width, max(proposal.width ?? Theme.deckRowNameWidth, 0)), height: whole.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for name in subviews { name.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size)) }
    }
}

private extension CardMark {
    var isNote: Bool { if case .note = self { true } else { false } }
}

/// The deck page's list: rows under headings that fold.
struct DeckList: View {
    @Bindable var state: DeckScreenState
    let headings: [DeckHeading]
    let layout: DeckLayout.Deck
    /// The worth waits for the catalog, as the header's does.
    let showsWorth: Bool
    let format: DeckFormat
    let game: GameDefinition
    let summary: DeckSummary?
    @Environment(AppModel.self) private var model

    var body: some View {
        let canChange = model.library.canChange(game: state.gameID), widestPrice = DeckArrange.widestPrice(headings, width: DeckRow.priceWidth)
        let selected = state.selected, shown = DeckArrange.shown(headings, folded: state.folded, selected: selected?.id)
        DeckRows(headings: headings, layout: layout, showsWorth: showsWorth, folded: $state.folded) { line in
            DeckRow(line: line, marks: marks(line), widestPrice: widestPrice,
                    sectionName: format.section(line.card.section)?.name ?? line.card.section, canChange: canChange,
                    isFaded: summary?.fades(line, focus: state.focus) ?? false,
                    selected: line.shown != nil && selected?.id == line.id ? selected : nil, select: { state.selected = $0 }) { delta in
                model.stepDeckCard(line.card, by: delta, game: state.gameID, deck: state.deckID)
            }
            .equatable()
            .contextMenu { DeckMoveItems(model: model, state: state, card: line.card) }
        }
        // `+` and `-` are the deck's here (`DeckWorkspace`).
        .followsSelection(shown, selected: $state.selected, changesOwned: false, next: { index, direction, canSelect in
            DeckLayout.next(from: index, direction, shown: shown,
                            runs: DeckLayout.runs(headings, folded: state.folded, columns: layout.columns), canSelect: canSelect)
        }) { $0.selection }
    }

    private func marks(_ line: DeckLine) -> [CardMark] {
        line.shown.map {
            CardMarks.marks($0, game: game, ygoType: game.pictures == .ygoprodeck ? model.ygoType(cardName: $0.cardName) : nil)
        } ?? []
    }
}

/// The deck's headings with their rows in up to three columns. Columns and rows have fixed widths: else a change of one row
/// measures all of them again.
struct DeckRows<Row: View>: View {
    let headings: [DeckHeading]
    let layout: DeckLayout.Deck
    let showsWorth: Bool
    @Binding var folded: Set<String>
    @ViewBuilder let row: (DeckLine) -> Row

    var body: some View {
        let runs = DeckLayout.runs(headings, folded: folded, columns: layout.columns)
        ScrollView {
            HStack(alignment: .top, spacing: DeckLayout.columnGap) {
                ForEach(0..<layout.columns, id: \.self) { column in
                    VStack(alignment: .leading, spacing: 0) {
                        if column < runs.count {
                            ForEach(runs[column]) { run in
                                Group {
                                    if run.isContinued {
                                        DeckHeadingLine { Text("\(run.heading.name), continued").foregroundStyle(Theme.muted) }
                                            .accessibilityAddTraits(.isHeader)
                                    } else {
                                        heading(run.heading)
                                    }
                                }
                                .padding(.top, run.id == runs[column].first?.id ? 0 : Theme.deckHeadingGap)
                                ForEach(run.heading.lines[run.lines]) { line in
                                    row(line).frame(width: layout.columnWidth, height: Theme.deckRowHeight)
                                }
                            }
                        }
                    }
                    .frame(width: layout.columnWidth, alignment: .topLeading)
                }
            }
            // A scroll bar that is always there takes its room from the margin.
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .padding(.leading, Theme.deckMargin)
            .padding(.top, Theme.deckListTop)
            .padding(.bottom, Theme.deckMargin)
        }
        .accessibilityIdentifier("deck-gallery")
    }

    /// A press folds it or opens it.
    private func heading(_ heading: DeckHeading) -> some View {
        let isFolded = folded.contains(heading.id)
        let worth = showsWorth ? heading.worth.map { CardFacts.priceText(ShownPrice(amount: $0, isLow: false)) } : nil
        return Button { folded.formSymmetricDifference([heading.id]) } label: {
            DeckHeadingLine {
                Image(systemName: isFolded ? "chevron.right" : "chevron.down")
                    .font(Theme.markSymbolFont)
                    .foregroundStyle(Theme.muted)
                    .frame(width: Theme.deckRowCountWidth, alignment: .leading)
                Text(heading.name)
                    .font(Theme.sectionFont)
                    .foregroundStyle(Theme.text)
                Text("\(heading.count)")
                    .foregroundStyle(Theme.faint)
                Spacer(minLength: 0)
                if let worth {
                    Text(worth)
                        .foregroundStyle(Theme.faint)
                        .fixedSize()
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(["\(heading.name), \(heading.count) \(heading.count == 1 ? "card" : "cards")", worth].compactMap { $0 }
            .joined(separator: ", "))
        .accessibilityValue(isFolded ? "folded" : "open")
        .accessibilityAddTraits([.isHeader, .isButton])
        .accessibilityAction { folded.formSymmetricDifference([heading.id]) }
        .accessibilityIdentifier("deck-heading-\(heading.id)")
    }
}

private struct DeckHeadingLine<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: Theme.deckRowSpacing) { content }
            .font(Theme.bodyFont)
            .monospacedDigit()
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: Theme.deckHeadingHeight)
            .overlay(alignment: .bottom) { Theme.ruleStrong.frame(height: 1) }
            .contentShape(Rectangle())
    }
}
#endif

extension DeckPage {
    /// A row's red word; a basic card never says it.
    nonisolated static func missingText(_ line: DeckLine) -> String? {
        guard line.missing > 0, !line.isBasic else { return nil }
        return line.missing == 1 && line.card.count == 1 ? "missing" : "\(line.missing) missing"
    }
}

#if os(macOS)
import SwiftUI

/// Which card of the deck the pointer is on, for the large picture. An object of its own: a move of the pointer draws the
/// picture again, not the deck.
@Observable
final class DeckPointer {
    fileprivate(set) var hovered: String?
    /// The picture shown last: it stays when the pointer leaves.
    @ObservationIgnored var last: String?
}

/// One card of the deck's compact list: its count, its name and, in red, "missing". A press selects it; one without a printing
/// (pending, or not in the catalog) cannot be selected, but its count control works. The control is always at the row's end for
/// VoiceOver, and is seen with the pointer on the row, with the keyboard focus in it, or while the row is selected.
struct DeckRow: View {
    let line: DeckLine
    let sectionName: String
    let canChange: Bool
    /// The summary looks at other cards.
    let isFaded: Bool
    let pointer: DeckPointer
    @Binding var selected: CardSelection?
    /// One step of the control, +1 or −1: the caller puts it onto the deck's current count.
    let step: (Int) -> Void

    @State private var hovering = false
    @FocusState private var focused: Bool

    /// The row's fill reaches this far past its texts.
    private static let padding: CGFloat = 6
    private static let controlWidth = CountControl.stepWidth * 2 + 28

    private var suffix: String { "\(line.card.cardKey)-\(line.card.section)" }

    var body: some View {
        let isSelected = line.selection != nil && line.selection?.id == selected?.id
        let showsControl = hovering || focused || isSelected
        cell
            .padding(.trailing, showsControl ? Self.controlWidth + 8 : 0)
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
            .padding(.horizontal, Self.padding)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: Theme.pictureRadius).fill(Theme.selectedRow)
                } else if hovering {
                    RoundedRectangle(cornerRadius: Theme.pictureRadius).fill(Theme.surface)
                }
            }
            .contentShape(Rectangle())
            .onHover { inside in
                hovering = inside
                if inside {
                    pointer.hovered = line.id
                } else if pointer.hovered == line.id {
                    pointer.hovered = nil
                }
            }
            .padding(.horizontal, -Self.padding)
    }

    @ViewBuilder private var cell: some View {
        if let selection = line.selection {
            SelectableCell(selection: selection, selected: $selected) { texts }
                .accessibilityLabel(DeckPage.accessibilityText(line))
                .accessibilityIdentifier("deck-cell-\(suffix)")
        } else {
            texts
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(DeckPage.accessibilityText(line))
                .accessibilityIdentifier("deck-cell-\(suffix)")
        }
    }

    private var texts: some View {
        HStack(spacing: 8) {
            Text("\(line.card.count)")
                .foregroundStyle(line.card.count > 1 ? Theme.text : Theme.faint)
                .fontWeight(line.card.count > 1 ? .semibold : .regular)
                .monospacedDigit()
                .lineLimit(1)
                .frame(minWidth: Theme.deckRowCountWidth, alignment: .trailing)
            Text(line.name)
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let missing = DeckPage.missingText(line) {
                Text(missing)
                    .foregroundStyle(Theme.riskText)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .font(Theme.bodyFont)
        .opacity(isFaded ? Theme.fadedOpacity : 1)
        .frame(maxHeight: .infinity)
        .contentShape([.interaction, .accessibility], Rectangle())
        .help(line.name)
    }
}

extension DeckPage {
    /// A row's red word; a basic card never says it.
    nonisolated static func missingText(_ line: DeckLine) -> String? {
        guard line.missing > 0, !line.isBasic else { return nil }
        return line.missing == 1 && line.card.count == 1 ? "missing" : "\(line.missing) missing"
    }
}

/// The deck's rows in up to three columns, beside the large picture where the search leaves room for it.
struct DeckRows<Row: View>: View {
    let sections: [DeckSectionView]
    /// The rows' width inside the pane's margins and whether the search stands beside them.
    let layout: DeckLayout.Deck
    let pointer: DeckPointer
    let selected: CardSelection?
    /// The copies owned of a card, under the large picture.
    let owned: (DeckLine) -> Int?
    let warning: (DeckSectionView) -> String?
    @ViewBuilder let row: (DeckLine) -> Row

    var body: some View {
        let blocks = DeckBlock.blocks(sections, warning: warning)
        let columns = DeckLayout.split(blocks.map(\.height), columns: layout.columns)
        HStack(alignment: .top, spacing: 0) {
            if layout.showsPicture {
                DeckPicture(lines: sections.flatMap(\.groups).flatMap(\.lines), pointer: pointer, selected: selected?.id, owned: owned)
                    // In a low window the picture gets smaller.
                    .frame(width: DeckLayout.pictureWidth, alignment: .leading)
                    .padding(.leading, Theme.margin)
                    .padding(.top, Theme.margin)
            }
            ScrollView {
                HStack(alignment: .top, spacing: DeckLayout.columnGap) {
                    ForEach(0..<layout.columns, id: \.self) { column in
                        VStack(alignment: .leading, spacing: 0) {
                            if column < columns.count {
                                ForEach(blocks[columns[column]]) { block in
                                    DeckBlockView(block: block, row: row)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                }
                .padding(.vertical, Theme.margin)
                .padding(.trailing, Theme.margin)
                .padding(.leading, layout.showsPicture ? DeckLayout.columnGap : Theme.margin)
            }
            .accessibilityIdentifier("deck-gallery")
        }
    }
}

/// What a column of the deck is made of: one group of cards, the first of a section under the section's title.
nonisolated struct DeckBlock: Identifiable, Equatable {
    let id: String
    let section: DeckSectionView?
    let warning: String?
    let group: DeckGroup?

    static func blocks(_ sections: [DeckSectionView], warning: (DeckSectionView) -> String?) -> [DeckBlock] {
        sections.flatMap { section -> [DeckBlock] in
            guard let first = section.groups.first else {
                return [DeckBlock(id: section.id, section: section, warning: warning(section), group: nil)]
            }
            return [DeckBlock(id: "\(section.id)|\(first.name)", section: section, warning: warning(section), group: first)]
                + section.groups.dropFirst().map { DeckBlock(id: "\(section.id)|\($0.name)", section: nil, warning: nil, group: $0) }
        }
    }

    /// About its height, to share the blocks among the columns.
    var height: CGFloat {
        let title: CGFloat = section == nil ? 0 : warning == nil ? 28 : 46
        return title + (group.map { 24 + CGFloat($0.lines.count) * 26 } ?? (warning == nil ? 20 : 0)) + 16
    }
}

private struct DeckBlockView<Row: View>: View {
    let block: DeckBlock
    @ViewBuilder let row: (DeckLine) -> Row

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let section = block.section {
                Text("\(Text(section.section.name).foregroundStyle(Theme.text))\(Text(" · \(section.count)").foregroundStyle(Theme.muted))")
                    .font(Theme.deckSectionFont)
                    .monospacedDigit()
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("deck-section-\(section.id)")
                    .padding(.bottom, Theme.lineGap)
                if let warning = block.warning {
                    Text(warning)
                        .font(Theme.lineFont)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("deck-warning-\(section.id)")
                        .padding(.bottom, Theme.lineGap)
                }
            }
            if let group = block.group {
                HStack(spacing: 8) {
                    Text(group.name)
                    Spacer(minLength: 0)
                    Text("\(group.lines.reduce(0) { $0 + $1.card.count })")
                        .monospacedDigit()
                }
                .font(Theme.lineFont)
                .foregroundStyle(Theme.muted)
                .padding(.vertical, Theme.lineGap)
                ForEach(group.lines) { row($0) }
            } else if block.warning == nil {
                Text("No cards")
                    .font(Theme.lineFont)
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(.bottom, 16)
    }
}

/// The large picture beside the rows: the card under the pointer or in focus (`DeckLayout.pictured`).
private struct DeckPicture: View {
    let lines: [DeckLine]
    let pointer: DeckPointer
    let selected: String?
    let owned: (DeckLine) -> Int?
    @Environment(AppModel.self) private var model

    var body: some View {
        let id = DeckLayout.pictured(hovered: pointer.hovered, selected: selected, last: pointer.last, in: lines.map(\.id))
        if let line = lines.first(where: { $0.id == id }) {
            VStack(alignment: .leading, spacing: Theme.lineGap) {
                CardImage(product: line.shown, size: .page)
                Text(line.name)
                    .font(Theme.sheetTitleFont)
                    .foregroundStyle(Theme.text)
                    .lineLimit(2)
                    .accessibilityIdentifier("deck-picture-name")
                Text([owned(line).map { "You own \($0)" }, line.shownPrice.map { CardFacts.priceText($0) }].compactMap { $0 }
                    .joined(separator: " · "))
                    .foregroundStyle(Theme.muted)
                    .monospacedDigit()
            }
            .font(Theme.bodyFont)
            .onChange(of: line.id, initial: true) { _, id in pointer.last = id }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("deck-picture")
        }
    }
}
#endif

#if os(macOS)
import SwiftUI

// A list's cells with their controls, on the Mac. `PhoneListCells.swift` has the same names and parameters.

/// C6, A24: a wanted card (its count line the total, `3 · 2 for decks`). Under the pointer the hand-added count can change
/// (`−` at 1 takes the hand entry and its pin off the list; a card the decks miss stays with their part; `−` is off at 0);
/// so it can in the context menu. A pending card (E3, E7) has a row 8 pt under it (`PendingRow`). All off while the game
/// cannot change.
struct WantedListCell: View {
    let card: WantedCard
    let listed: WantedContent
    let game: String
    let canChange: Bool
    @Binding var selected: CardSelection?
    /// Cmd or Shift with a press: cards are picked for an image (the Mac).
    let pick: (CardPick) -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PointerControl(canChange: canChange) {
                WantedCell(card: card, left: listed.countText(for: card), label: listed.accessibilityText(for: card),
                           selection: listed.selection(of: card, game: game), selected: $selected, pick: pick)
                    .accessibilityIdentifier("wanted-cell-\(card.id)")
            } control: {
                CountControl(count: card.entry.count, label: "\(card.name), wanted", prefix: "wanted-cell", key: card.id,
                             spoken: (remove: "Want one fewer \(card.name)", add: "Want one more \(card.name)")) {
                    step($0 - card.entry.count)
                }
            }
            .contextMenu {
                Group {
                    Button("Want One More") { step(1) }
                    Button("Want One Fewer") { step(-1) }
                        .disabled(card.entry.count == 0)
                }
                .disabled(!canChange)
            }
            if card.pending {
                PendingRow(gameID: game, cardKey: card.id)
                    .disabled(!canChange)
            }
        }
    }

    private func step(_ delta: Int) { WantedView.step(by: delta, card: card, game: game, library: model.library) }
}

/// C6: a printing for sale: the Collection's cell. Under the pointer the for-sale count can change (`+` off at the owned
/// count), with "Sold" beside it; so it can in the context menu. All off while the game cannot change.
struct SaleListCell: View {
    let entry: CollectionEntry
    let selection: CardSelection?
    @Binding var selected: CardSelection?
    /// The copies owned: no more can be for sale.
    let owned: Int
    let canChange: Bool
    /// A Sold dialog is open: "Sold" is off.
    let isAsking: Bool
    /// Cmd or Shift with a press: cards are picked for an image (the Mac).
    let pick: (CardPick) -> Void
    /// One step of the control, +1 or −1.
    let step: (Int) -> Void
    let sold: () -> Void

    var body: some View {
        let suffix = "\(entry.row.productID)-\(entry.row.finish)"
        PointerControl(canChange: canChange) {
            PrintingCell(entry: entry, selection: selection, selected: $selected, pick: pick)
                .accessibilityIdentifier("for-sale-cell-\(suffix)")
        } control: {
            HStack(spacing: 8) {
                CountControl(count: entry.row.count, label: "\(entry.name), \(entry.row.finish), for sale", maximum: owned,
                             prefix: "for-sale", key: suffix) { step($0 - entry.row.count) }
                Spacer(minLength: 0)
                Button("Sold", action: sold)
                    .buttonStyle(FieldButtonStyle())
                    .disabled(isAsking)
                    .accessibilityLabel("Sold \(entry.name), \(entry.row.finish)")
                    .accessibilityIdentifier("for-sale-sold-\(suffix)")
            }
        }
        .contextMenu {
            Group {
                Button("Mark One More for Sale") { step(1) }
                    .disabled(entry.row.count >= owned)
                Button("Mark One Fewer") { step(-1) }
                Divider()
                Button("Sold…", action: sold)
                    .disabled(isAsking)
            }
            .disabled(!canChange)
        }
    }
}

/// F8: a target of a set's page (faded while missing), with its owned count control under the pointer, which is never faded.
struct SetTargetCell: View {
    let cell: SetCell
    let count: Int
    let price: ShownPrice?
    let canChange: Bool
    @Binding var selected: CardSelection?
    /// One step of the control, +1 or −1.
    let step: (Int) -> Void

    var body: some View {
        let product = cell.product, suffix = "\(product.productID)-\(cell.finish)"
        let content = CellContent(product: product, name: product.name,
                                  left: SetMaths.leftText(count: count, finish: cell.finish), price: price, isCount: count > 0)
        let selection = cell.selection, isSelected = selection.id == selected?.id
        PointerControl(canChange: canChange) {
            SelectableCell(selection: selection, selected: $selected) {
                CardCell(content: content, faded: SetPage.isFaded(count: count), selected: isSelected)
            }
            .accessibilityLabel(SetPage.label(name: product.name, count: count, finish: cell.finish, price: price))
            .accessibilityIdentifier("set-cell-\(suffix)")
        } control: {
            CountControl(count: count, label: "\(product.name), \(cell.finish)", prefix: "set-cell", key: suffix) { step($0 - count) }
        }
    }
}

/// The columns of a set in the list, also while it loads. In a narrow list the price stands under what is missing.
struct SetRowColumns<Name: View, Owned: View, Missing: View, Price: View>: View {
    @ViewBuilder let name: Name
    @ViewBuilder let owned: Owned
    @ViewBuilder let missing: Missing
    @ViewBuilder let price: Price

    var body: some View {
        // Not by their contents: all rows of a list take the same of the two.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.columnGap) {
                name
                owned.frame(width: Theme.setOwnedWidth, alignment: .trailing)
                missing.frame(width: Theme.setMissingWidth, alignment: .trailing)
                price.frame(width: Theme.setPriceWidth, alignment: .trailing)
            }
            .frame(minWidth: Theme.setRowWideWidth, idealWidth: Theme.setRowWideWidth, maxWidth: .infinity)
            HStack(spacing: Theme.columnGap) {
                name
                owned.frame(width: Theme.setOwnedWidth, alignment: .trailing)
                VStack(alignment: .trailing, spacing: 2) {
                    missing
                    price
                }
                .frame(width: Theme.setPriceWidth, alignment: .trailing)
            }
        }
    }
}

/// One set of the list: its name and release month; right of them, in fixed columns, what is owned, what is missing (or
/// "Complete") and the price of the missing ones. A press opens the set. The tooltip has the whole name and cost.
struct SetListRow: View {
    let row: SetRow
    @State private var hovering = false

    var body: some View {
        let numbers = row.numbers
        SetRowColumns { name } owned: { owned(numbers) } missing: { missing(numbers) } price: { price(numbers) }
        .monospacedDigit()
        .lineLimit(1)
        .frame(height: Theme.setRowHeight)
        .background(alignment: .bottom) { Theme.rule.frame(height: 1) }
        .padding(.horizontal, Theme.deckRowInset)
        .background { if hovering { RoundedRectangle(cornerRadius: Theme.pictureRadius).fill(Theme.surface) } }
        // The link lies over the texts, so the texts keep their own identifiers for the tests.
        .overlay {
            NavigationLink(value: SetPageTarget(groupID: row.id)) {
                Color.clear.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(SetMaths.tooltip(name: row.set.name, numbers))
            .accessibilityLabel(SetMaths.label(name: row.set.name, numbers))
            .accessibilityIdentifier("sets-row-\(row.id)")
        }
        .onHover { hovering = $0 }
        .padding(.horizontal, -Theme.deckRowInset)
    }

    private var name: some View {
        let date = SetMaths.releaseText(row.set.publishedOn)
        return VStack(alignment: .leading, spacing: 2) {
            Text(row.set.name)
                .font(Theme.bodyFont)
                .foregroundStyle(Theme.body)
                .truncationMode(.tail)
            if !date.isEmpty {
                Text(date)
                    .font(Theme.lineFont)
                    .foregroundStyle(Theme.faint)
                    .accessibilityIdentifier("sets-date-\(row.id)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func owned(_ numbers: SetNumbers) -> some View {
        Text(SetMaths.ownedText(numbers))
            .font(Theme.bodyFont)
            .foregroundStyle(Theme.muted)
            .accessibilityIdentifier("sets-count-\(row.id)")
    }

    private func missing(_ numbers: SetNumbers) -> some View {
        Text(SetMaths.missingText(numbers))
            .font(Theme.bodyFont)
            .foregroundStyle(numbers.isComplete ? Theme.text : Theme.muted)
            .accessibilityIdentifier("sets-missing-\(row.id)")
    }

    /// A dash for missing cards without any price, as a card has it.
    @ViewBuilder private func price(_ numbers: SetNumbers) -> some View {
        if !numbers.isComplete {
            Text(SetMaths.toCompleteText(numbers) ?? CardFacts.priceText(nil))
                .font(Theme.bodyFont)
                .foregroundStyle(Theme.faint)
                .minimumScaleFactor(Theme.setPriceScale)
                .accessibilityIdentifier("sets-cost-\(row.id)")
        }
    }
}

/// A gallery's grid (the cell rule): adaptive columns of at least `cellMinWidth`, the gaps and the outer margin. A grid
/// that is one of several in a page (a deck's groups) has no margin of its own (`padded` false): the page has it.
struct GalleryGrid<Cells: View>: View {
    var padded = true
    /// Where a cell sits in its grid row: `.top` when cells of a row may differ in height (a pending Wanted cell).
    var alignment: Alignment? = nil
    /// The least width of a column. The iPhone's galleries without a control under the cell ask for less.
    var minimum = Theme.cellMinWidth
    @ViewBuilder let cells: Cells
    @Environment(\.galleryKeys) private var keys
    @Environment(\.pageMargin) private var margin

    /// The iPhone's cells differ in height (`CardCell`'s price under a long finish).
    private static var alignment: Alignment? {
        nil
    }

    /// The grid's own width: it does not depend on the number of columns.
    @State private var gridWidth: CGFloat = 0

    private func least(_ width: CGFloat) -> CGFloat {
        GridMove.minimum(width: width, least: minimum, tight: Theme.tightCellMinWidth, gap: Theme.columnGap)
    }

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: least(gridWidth)), spacing: Theme.columnGap, alignment: alignment ?? Self.alignment)],
                  spacing: Theme.rowGap) {
            cells
        }
        .scrollTargetLayout()
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: {
            gridWidth = $0
            keys?.columns = GridMove.columns(width: $0, minimum: least($0), gap: Theme.columnGap)
        }
        .padding(.horizontal, padded ? margin : 0)
        .padding(.vertical, padded ? Theme.margin : 0)
    }
}
#endif

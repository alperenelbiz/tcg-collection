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
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PointerControl(canChange: canChange) {
                WantedCell(card: card, left: listed.countText(for: card), label: listed.accessibilityText(for: card),
                           selection: listed.selection(of: card, game: game), selected: $selected)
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
    /// One step of the control, +1 or −1.
    let step: (Int) -> Void
    let sold: () -> Void

    var body: some View {
        let suffix = "\(entry.row.productID)-\(entry.row.finish)"
        PointerControl(canChange: canChange) {
            PrintingCell(entry: entry, selection: selection, selected: $selected)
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

/// F8: a target of a set's page (faded while missing), 8 pt, then its owned count control, which is never faded.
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
        VStack(alignment: .leading, spacing: 8) {
            SelectableCell(selection: selection, selected: $selected) {
                CardCell(content: content, faded: SetPage.isFaded(count: count), selected: isSelected)
            }
            .accessibilityLabel(SetPage.label(name: product.name, count: count, finish: cell.finish, price: price))
            .accessibilityIdentifier("set-cell-\(suffix)")
            CountControl(count: count, label: "\(product.name), \(cell.finish)", prefix: "set-cell", key: suffix) { step($0 - count) }
                .disabled(!canChange)
        }
    }
}

/// One set of the list: its name (13 pt, truncates) and under it its release month (12 pt `muted`, nothing when
/// unknown); right-aligned in fixed columns, so the numbers of every row stand in one column: `187 / 412` (13 pt,
/// tabular; `text` only for a complete set, else `muted`), then the price of the missing targets (12 pt `muted`,
/// nothing for a complete set). Hover puts `surface` behind the row; a click opens the set.
struct SetListRow: View {
    let row: SetRow
    @State private var hovering = false

    /// The hover background reaches this far past the row's texts.
    private static let hoverPadding: CGFloat = 6

    var body: some View {
        let numbers = row.numbers, id = row.id
        let cost = SetMaths.costText(numbers), date = SetMaths.releaseText(row.set.publishedOn)
        texts(numbers: numbers, cost: cost, date: date)
        .padding(Self.hoverPadding)
        .background { if hovering { RoundedRectangle(cornerRadius: Theme.pictureRadius).fill(Theme.surface) } }
        // The link lies over the texts, so the texts keep their own identifiers for the tests.
        .overlay {
            NavigationLink(value: SetPageTarget(groupID: id)) {
                Color.clear.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel([row.set.name, "\(numbers.owned) of \(numbers.total)", cost].compactMap { $0 }.joined(separator: ", "))
            .accessibilityIdentifier("sets-row-\(id)")
        }
        .onHover { hovering = $0 }
        .padding(.horizontal, -Self.hoverPadding)
    }

    private var name: some View {
        Text(row.set.name)
            .font(Theme.bodyFont)
            .foregroundStyle(Theme.text)
            .lineLimit(1)
            .truncationMode(.tail)
    }

    private func count(_ numbers: SetNumbers) -> some View {
        Text(SetMaths.countText(numbers))
            .font(Theme.bodyFont)
            .monospacedDigit()
            .foregroundStyle(numbers.isComplete ? Theme.text : Theme.muted)
            .lineLimit(1)
    }

    private func costText(_ cost: String) -> some View {
        Text(cost)
            .font(Theme.lineFont)
            .monospacedDigit()
            .foregroundStyle(Theme.muted)
            .lineLimit(1)
            .accessibilityIdentifier("sets-cost-\(row.id)")
    }

    private func dateText(_ date: String) -> some View {
        Text(date)
            .font(Theme.lineFont)
            .foregroundStyle(Theme.muted)
            .lineLimit(1)
            .accessibilityIdentifier("sets-date-\(row.id)")
    }

    private func texts(numbers: SetNumbers, cost: String?, date: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.columnGap) {
            VStack(alignment: .leading, spacing: 2) {
                name
                if !date.isEmpty { dateText(date) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            count(numbers)
                .frame(width: Theme.setCountWidth, alignment: .trailing)
                .accessibilityIdentifier("sets-count-\(row.id)")
            Group {
                if let cost {
                    costText(cost)
                } else {
                    Color.clear.frame(height: 1)
                }
            }
            .frame(width: Theme.setCostWidth, alignment: .trailing)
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

    private var width: CGFloat {
        minimum
    }

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: width), spacing: Theme.columnGap, alignment: alignment ?? Self.alignment)],
                  spacing: Theme.rowGap) {
            cells
        }
        .scrollTargetLayout()
        .onGeometryChange(for: Int.self) {
            GridMove.columns(width: $0.size.width, minimum: width, gap: Theme.columnGap)
        } action: { keys?.columns = $0 }
        .padding(.horizontal, padded ? margin : 0)
        .padding(.vertical, padded ? Theme.margin : 0)
    }
}
#endif

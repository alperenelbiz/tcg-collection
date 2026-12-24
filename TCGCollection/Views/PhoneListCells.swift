#if os(iOS)
import SwiftUI

// A list's cells with their controls, on the iPhone. `MacListCells.swift` has the same names and parameters.

/// C6, A24: a wanted card (its count line the total, `×3 · 2 for decks`), 8 pt, then one line with the hand-added count
/// (`−` at 1 takes the hand entry and its pin off the list; a card the decks miss stays with their part; `−` is off at 0).
/// A pending card (E3, E7) has one more row 8 pt under it (`PendingRow`). The controls are off while the game cannot change.
struct WantedListCell: View {
    let card: WantedCard
    let listed: WantedContent
    let game: String
    let canChange: Bool
    @Binding var selected: CardSelection?
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            WantedCell(card: card, left: listed.countText(for: card), label: listed.accessibilityText(for: card),
                       selection: listed.selection(of: card, game: game), selected: $selected)
                .accessibilityIdentifier("wanted-cell-\(card.id)")
            HStack(spacing: 8) {
                CountControl(count: card.entry.count, label: "\(card.name), wanted", prefix: "wanted-cell", key: card.id,
                             spoken: (remove: "Want one fewer \(card.name)", add: "Want one more \(card.name)")) {
                    WantedView.step(by: $0 - card.entry.count, card: card, game: game, library: model.library)
                }
                Spacer(minLength: 0)
            }
            .disabled(!canChange)
            if card.pending {
                PendingRow(gameID: game, cardKey: card.id)
                    .disabled(!canChange)
            }
        }
    }
}

/// C6: a printing for sale: the Collection's cell, 8 pt, then the for-sale count (`+` off at the owned count) and "Sold".
/// The controls are off while the game cannot change.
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
    @Environment(AppModel.self) private var model

    private var suffix: String { "\(entry.row.productID)-\(entry.row.finish)" }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PrintingCell(entry: entry, selection: selection, selected: $selected)
                .accessibilityIdentifier("for-sale-cell-\(suffix)")
            // Phase 6A task 8: the 44 pt count control and "Sold" do not fit one line of a narrow cell, and "Sold" wrapped
            // inside its button ("Sol / d"): it keeps one line, under the control when the row is narrow.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    control
                    Spacer(minLength: 0)
                    soldButton
                }
                VStack(alignment: .leading, spacing: 8) {
                    control
                    soldButton
                }
            }
            .disabled(!canChange)
        }
    }

    private var control: some View {
        CountControl(count: entry.row.count, label: "\(entry.name), \(entry.row.finish), for sale", maximum: owned,
                     prefix: "for-sale", key: suffix) { step($0 - entry.row.count) }
    }

    /// "Sold" on one line (its width is its word's). The card sheet closes before the dialog opens.
    private var soldButton: some View {
        Button("Sold") { model.afterCardSheet { sold() } }
            .buttonStyle(FieldButtonStyle())
            .lineLimit(1)
            .fixedSize()
            .disabled(isAsking)
            .accessibilityLabel("Sold \(entry.name), \(entry.row.finish)")
            .accessibilityIdentifier("for-sale-sold-\(suffix)")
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
                                  left: SetMaths.leftText(count: count, finish: cell.finish), price: price)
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

/// One set of the list, in two lines across the screen's width. Line 1: the name (one line, cut at the end) and `187 / 412`
/// trailing (`text` only for a complete set, else `muted`). Line 2: the release month and the missing targets' cost trailing.
/// A tap opens the set.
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
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.columnGap) {
                // The name's own frame (the identifier before the frame) ends where its text is cut: the tests compare
                // it with the count's.
                name
                    .accessibilityIdentifier("sets-name-\(row.id)")
                    .frame(maxWidth: .infinity, alignment: .leading)
                count(numbers).fixedSize()
                    .accessibilityIdentifier("sets-count-\(row.id)")
            }
            if !date.isEmpty || cost != nil {
                HStack(alignment: .firstTextBaseline, spacing: Theme.columnGap) {
                    if !date.isEmpty { dateText(date) }
                    Spacer(minLength: 0)
                    if let cost { costText(cost).fixedSize() }
                }
            }
        }
    }
}

/// A result cell of a deck's search (D10): the catalog's cell (`cell`), 8 pt, then a `CountControl` with the deck's copies of the card over all its sections. `+` adds one copy to
/// the card's default section (`DeckPage.addingOne`) and is off at 999 or more there (`DeckPage.searchCount`); `−` takes one
/// off that section first, then off the others in the format's order (`DeckPage.takingOne`). The card's kind comes from all
/// its printings (`printings`, the search's batched read; `AppModel.deckKind`), as on its card page. Both are off while the
/// printings are not read, the game cannot change, or the deck is gone.
struct DeckAddCell<Cell: View>: View {
    let gameID: String
    let deckID: String
    let card: CardSummary
    /// Every printing of the card, newest set first; nil until the search has read them.
    let printings: [ProductRecord]?
    @ViewBuilder let cell: Cell
    @Environment(AppModel.self) private var model

    var body: some View {
        let library = model.library
        let game = Games.game(gameID) ?? Games.all[0]
        let deck = library.deck(game: gameID, id: deckID)
        let adding = printings.map { DeckCardToAdd(cardKey: card.id, name: card.name, kind: model.deckKind(game: game, printings: $0)) }
        let count = deck.flatMap { deck in adding.map { DeckPage.searchCount(deck, $0, game: game) } }
        let usable = count != nil && library.canChange(game: gameID)
        VStack(alignment: .leading, spacing: 8) {
            cell
            HStack(spacing: 8) {
                CountControl(count: usable ? count?.copies : nil, label: card.name, maximum: count?.plusLimit,
                             prefix: "deck-add", key: card.id) { new in
                    guard let adding, let count else { return }
                    library.changeDeck(game: gameID, id: deckID) { deck in
                        new > count.copies ? DeckPage.addingOne(deck, adding, game: game) : DeckPage.takingOne(deck, adding, game: game)
                    }
                }
                Spacer(minLength: 0)
            }
            .disabled(!usable)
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
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The iPhone's cells differ in height (`CardCell`'s price under a long finish).
    private static var alignment: Alignment? {
        .top
    }

    private var width: CGFloat {
        typeSize.isAccessibilitySize ? Theme.largeTextCellMinWidth : minimum
    }

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: width), spacing: Theme.columnGap, alignment: alignment ?? Self.alignment)],
                  spacing: Theme.rowGap) {
            cells
        }
        .scrollTargetLayout()
        .padding(padded ? Theme.margin : 0)
    }
}
#endif

#if os(iOS)
import SwiftUI

// A list's cells with their controls, on the iPhone. `MacListCells.swift` has the same names and parameters.

/// A wanted card. Its count changes in the card's sheet or by a long press (`−` at 1 takes the hand entry and its pin off the
/// list; a card the decks miss stays with their part). A pending card (E3, E7) has its two answers under it (`PendingAnswers`).
/// The changes are off while the game cannot change.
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
            WantedCell(card: card, left: listed.countText(for: card), label: listed.accessibilityText(for: card),
                       selection: listed.selection(of: card, game: game), selected: $selected, pick: pick)
                .accessibilityIdentifier("wanted-cell-\(card.id)")
                .countSteps(more: "Want One More", fewer: "Want One Fewer", canAdd: canChange,
                            canTake: canChange && card.entry.count > 0, step: step)
            if card.pending {
                PendingAnswers(gameID: game, cardKey: card.id, name: card.name)
                    .disabled(!canChange)
            }
        }
    }

    private func step(_ delta: Int) { WantedView.step(by: delta, card: card, game: game, library: model.library) }
}

/// "Decision pending" and its two answers (E7), one under the other where a third of the screen is too narrow for both.
private struct PendingAnswers: View {
    let gameID: String
    let cardKey: String
    let name: String
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Decision pending")
                .font(Theme.panelLineFont)
                .foregroundStyle(Theme.muted)
                .accessibilityIdentifier("wanted-pending-\(cardKey)")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { answers }
                VStack(spacing: 6) { answers }
            }
        }
        .lineLimit(1)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    @ViewBuilder private var answers: some View {
        answer("Share", shared: true, identifier: "wanted-share-\(cardKey)")
        answer("Buy more", shared: false, identifier: "wanted-buy-\(cardKey)")
    }

    private func answer(_ title: String, shared: Bool, identifier: String) -> some View {
        Button(title) { model.library.setShared([cardKey: shared], game: gameID) }
            .buttonStyle(FieldButtonStyle(font: Theme.panelFont, fills: true))
            .accessibilityLabel("\(title) \(name)")
            .accessibilityIdentifier(identifier)
    }
}

/// A printing for sale, and "Sold" under it. The for-sale count changes in the card's sheet or by a long press (never over the
/// owned count). The changes are off while the game cannot change.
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
    /// One step of the count, +1 or −1.
    let step: (Int) -> Void
    let sold: () -> Void
    @Environment(AppModel.self) private var model

    private var suffix: String { "\(entry.row.productID)-\(entry.row.finish)" }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PrintingCell(entry: entry, selection: selection, selected: $selected, pick: pick)
                .accessibilityIdentifier("for-sale-cell-\(suffix)")
                .countSteps(more: "Mark One More for Sale", fewer: "Mark One Fewer", canAdd: canChange && entry.row.count < owned,
                            canTake: canChange, step: step)
            // The card sheet closes before the dialog opens.
            Button("Sold") { model.afterCardSheet { sold() } }
                .buttonStyle(FieldButtonStyle(font: Theme.panelFont, fills: true))
                .lineLimit(1)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .disabled(isAsking || !canChange)
                .accessibilityLabel("Sold \(entry.name), \(entry.row.finish)")
                .accessibilityIdentifier("for-sale-sold-\(suffix)")
        }
    }
}

/// F8: a target of a set's page (faded while missing) with a round `+` on its picture, which is never faded. A long press also
/// takes a copy off.
struct SetTargetCell: View {
    let cell: SetCell
    let count: Int
    let price: ShownPrice?
    let canChange: Bool
    @Binding var selected: CardSelection?
    /// One step of the count, +1 or −1.
    let step: (Int) -> Void

    var body: some View {
        let product = cell.product, suffix = "\(product.productID)-\(cell.finish)"
        let content = CellContent(product: product, name: product.name,
                                  left: SetMaths.leftText(count: count, finish: cell.finish), price: price)
        let selection = cell.selection, isSelected = selection.id == selected?.id
        SelectableCell(selection: selection, selected: $selected) {
            CardCell(content: content, faded: SetPage.isFaded(count: count), selected: isSelected)
        }
        .accessibilityLabel(SetPage.label(name: product.name, count: count, finish: cell.finish, price: price))
        .accessibilityIdentifier("set-cell-\(suffix)")
        .countSteps(canAdd: canChange, canTake: canChange && count > 0, step: step)
        .overlay(alignment: .top) {
            // The count stands under the name already.
            PictureAddButton(label: "\(product.name), \(cell.finish)", identifier: "set-cell-plus-\(suffix)") { step(1) }
                .disabled(!canChange)
        }
    }
}

extension View {
    /// What changes a card's count from its cell: a long press, and for VoiceOver the cell's own actions.
    func countSteps(more: String = "Add One", fewer: String = "Remove One", canAdd: Bool, canTake: Bool,
                    step: @escaping (Int) -> Void) -> some View {
        contextMenu {
            Button(more) { step(1) }
                .disabled(!canAdd)
            Button(fewer) { step(-1) }
                .disabled(!canTake)
        }
        .accessibilityActions {
            if canAdd { Button(more) { step(1) } }
            if canTake { Button(fewer) { step(-1) } }
        }
    }
}

/// One set of the list, in two lines with a hairline under them: its name and what the missing cards cost; its month, how many
/// are owned and how many are missing. At the accessibility text sizes each has a line of its own. A tap opens the set.
struct SetListRow: View {
    let row: SetRow
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The list's own space between two rows is above the row's.
    private static let above: CGFloat = 10 - Theme.tableRowSpacing

    var body: some View {
        let id = row.id, facts = ListFacts.set(row.numbers)
        texts(facts, date: SetMaths.releaseText(row.set.publishedOn))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, Self.above)
            .padding(.bottom, 10)
            .overlay(alignment: .bottom) { Theme.rule.frame(height: 1).accessibilityHidden(true) }
            // The link lies over the texts, so the texts keep their own identifiers for the tests.
            .overlay {
                NavigationLink(value: SetPageTarget(groupID: id)) {
                    Color.clear.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(([row.set.name] + facts.map { ListFacts.text([ListFact(number: $0.number, word: $0.word)]) }
                                     + [SetMaths.costText(row.numbers)]).compactMap { $0 }.joined(separator: ", "))
                .accessibilityIdentifier("sets-row-\(id)")
            }
    }

    private func texts(_ facts: [ListFact], date: String) -> some View {
        let isLarge = typeSize.isAccessibilitySize
        let line = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                           : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Theme.columnGap))
        return VStack(alignment: .leading, spacing: 3) {
            line {
                Text(row.set.name)
                    .font(Theme.panelFont)
                    .foregroundStyle(Theme.body)
                    .lineLimit(isLarge ? 2 : 1)
                    .truncationMode(.tail)
                    // Before the frame: the identifier's own frame ends where the name is cut.
                    .accessibilityIdentifier("sets-name-\(row.id)")
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let cost = SetMaths.toCompleteText(row.numbers) {
                    Text(cost)
                        .font(Theme.panelFont)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: !isLarge, vertical: true)
                        .accessibilityIdentifier("sets-cost-\(row.id)")
                }
            }
            line {
                if !date.isEmpty {
                    Text(date)
                        .foregroundStyle(Theme.faint)
                        .accessibilityIdentifier("sets-date-\(row.id)")
                }
                if !isLarge { Spacer(minLength: 0) }
                counts(facts, isLarge: isLarge)
            }
            .font(Theme.panelLineFont)
            .lineLimit(1)
        }
        .monospacedDigit()
    }

    /// "187 owned · 225 missing", "412 owned · Complete"; one under the other at the accessibility text sizes.
    private func counts(_ facts: [ListFact], isLarge: Bool) -> some View {
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            ForEach(Array(facts.enumerated()), id: \.offset) { index, fact in
                if index > 0, !isLarge { Text(" · ").accessibilityHidden(true) }
                Text([fact.number, fact.word].filter { !$0.isEmpty }.joined(separator: " "))
                    .foregroundStyle(row.numbers.isComplete ? Theme.text : Theme.muted)
                    .accessibilityIdentifier("sets-\(index == 0 ? "count" : "missing")-\(row.id)")
            }
        }
        .foregroundStyle(Theme.muted)
        .fixedSize()
    }
}

/// A result cell of a deck's search (D10): the catalog's cell (`cell`) with a round `+` on its picture and, from one copy, the
/// deck's copies of the card over all its sections. `+` adds one copy to the card's default section (`DeckPage.addingOne`) and is
/// off at 999 or more there (`DeckPage.searchCount`); a long press also takes one off, that section first, then the others in the
/// format's order (`DeckPage.takingOne`). The card's kind comes from all its printings (`printings`, the search's batched read;
/// `AppModel.deckKind`), as on its card page. Both are off while the printings are not read, the game cannot change, or the deck
/// is gone.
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
        let isFull = count.map { $0.copies >= $0.plusLimit } ?? true
        cell
            .countSteps(canAdd: usable && !isFull, canTake: usable && count?.copies != 0) { delta in
                if delta > 0 { change(adding, DeckPage.addingOne) } else { change(adding, DeckPage.takingOne) }
            }
            .overlay(alignment: .top) {
                PictureAddButton(count: usable ? count?.copies : nil, label: card.name, identifier: "deck-add-plus-\(card.id)") { change(adding, DeckPage.addingOne) }
                    .disabled(!usable || isFull)
            }
    }

    private func change(_ adding: DeckCardToAdd?, _ edit: @escaping (Deck, DeckCardToAdd, GameDefinition) -> Deck) {
        guard let adding, let game = Games.game(gameID) else { return }
        model.library.changeDeck(game: gameID, id: deckID) { edit($0, adding, game) }
    }
}

/// A gallery's grid (the cell rule): adaptive columns of at least `cellMinWidth`, the gaps and the outer margin. A grid
/// that is one of several in a page (a deck's groups) has no margin of its own (`padded` false): the page has it.
struct GalleryGrid<Cells: View>: View {
    var padded = true
    /// Where a cell sits in its grid row: `.top` when cells of a row may differ in height (a pending Wanted cell).
    var alignment: Alignment? = nil
    /// The Mac's least width of a column. Here no cell has a control under it that asks for more than three columns leave.
    var minimum = Theme.cellMinWidth
    @ViewBuilder let cells: Cells
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The iPhone's cells differ in height (`CardCell`'s price under a long finish).
    private static var alignment: Alignment? {
        .top
    }

    private var width: CGFloat {
        typeSize.isAccessibilitySize ? Theme.largeTextCellMinWidth : min(minimum, Theme.plainCellMinWidth)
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

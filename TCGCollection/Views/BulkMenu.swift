import SwiftUI

/// The printings an action of the Collection is for: the selected ones that are shown.
nonisolated struct SelectedCards: Equatable, Sendable {
    let gameID: String
    let entries: [CollectionEntry]
}

/// The bulk actions as menu items: a card's context menu and the menu bar's Cards menu. One card has the same actions.
struct BulkMenu: View {
    /// Not from the environment: the menu bar has none.
    let model: AppModel?
    /// Nil or empty: every item is off.
    let cards: SelectedCards?

    var body: some View {
        let entries = cards?.entries ?? [], game = cards?.gameID ?? ""
        let one = entries.count == 1
        let canChange = !entries.isEmpty && model?.canChangeCards(game: game) == true
        Group {
            Button(one ? "Add One Copy" : "Add One of Each") { model?.change(.addOne, entries, game: game) }
                .accessibilityIdentifier("bulk-menu-add")
            Button(one ? "Remove One Copy" : "Remove One of Each") { model?.change(.removeOne, entries, game: game) }
                .accessibilityIdentifier("bulk-menu-remove-one")
            Button(one ? "Mark One for Sale" : "Mark One of Each for Sale") { model?.change(.markForSale, entries, game: game) }
                .accessibilityIdentifier("bulk-menu-sale")
                .disabled(!Self.canMark(entries, model: model, game: game))
            if let model, cards == nil || GameSections.showsDecks(model.profile(of: game)) {
                Menu(one ? "Add One to Deck" : "Add One of Each to Deck") {
                    BulkDeckItems(model: model, entries: entries, gameID: game)
                }
                .accessibilityIdentifier("bulk-menu-deck")
                .disabled(entries.allSatisfy { $0.product == nil } || model.decksInPlay(game: game).isEmpty)
            }
            Divider()
            Button("Remove from Collection", role: .destructive) { model?.change(.remove, entries, game: game) }
                .accessibilityIdentifier("bulk-menu-remove")
        }
        .disabled(!canChange)
    }

    /// Whether a copy of one of them is not for sale yet.
    static func canMark(_ entries: [CollectionEntry], model: AppModel?, game: String) -> Bool {
        guard let model else { return false }
        let sale = Dictionary(model.library.forSale(game: game).map { ($0.key, $0.count) }, uniquingKeysWith: { first, _ in first })
        return entries.contains { sale[$0.id, default: 0] < $0.row.count }
    }
}

/// The game's decks: each takes one of each card.
struct BulkDeckItems: View {
    let model: AppModel
    let entries: [CollectionEntry]
    let gameID: String

    var body: some View {
        ForEach(model.decksInPlay(game: gameID)) { deck in
            Button(deck.name) { model.addToDeck(entries, deck: deck.id, game: gameID) }
                .accessibilityIdentifier("bulk-deck-\(deck.id)")
        }
    }
}

#if os(macOS)
extension FocusedValues {
    /// The cards the Cards menu acts on: those selected in the Collection of the window in front.
    @Entry var selectedCards: SelectedCards?
}

/// The menu bar's Cards menu. A view of its own, so a change redraws only its items. No shortcuts: SwiftUI brings a
/// command's `disabled` up to date only when the menu opens (`TextUndoWatcher`).
struct CardsCommands: View {
    let model: AppModel?
    @FocusedValue(\.selectedCards) private var cards

    var body: some View {
        BulkMenu(model: model, cards: cards)
    }
}
#endif

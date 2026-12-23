import Foundation

/// The bulk actions of the Collection (`BulkAction`), from the card panel, the Cards menu and a card's context menu.
extension AppModel {
    /// Whether the game's cards can change now: not under a sheet, and not while its file cannot change.
    func canChangeCards(game: String) -> Bool { library.canChange(game: game) && !coversUndo }

    func change(_ action: BulkAction, _ cards: [CollectionEntry], game: String) {
        library.change(action, keys: cards.map(\.id), game: game)
    }

    /// One of each to the deck, in its card's default section, on its printing (A18). A card's kind comes from all its
    /// printings, so the catalog is read first; the change is then made on the deck as it is.
    @discardableResult
    func addToDeck(_ cards: [CollectionEntry], deck id: String, game gameID: String) -> Task<Void, Never> {
        Task {
            guard let game = Games.game(gameID) else { return }
            let products = cards.compactMap(\.product)
            let printings = (try? await reader.printings(game: gameID, cardKeys: products.map(\.searchKey))) ?? [:]
            guard decksWritable(game: gameID), let deck = library.deck(game: gameID, id: id) else { return }
            let format = game.format(deck.format)
            var sections: [String: String] = [:]
            let added = products.map { product in
                let key = product.searchKey
                let section = sections[key] ?? DeckPage.addSection(
                    game: game, format: format, kind: deckKind(game: game, printings: printings[key] ?? [product]))
                sections[key] = section
                return DeckCard(cardKey: key, name: product.cardName, section: section, count: 1, productID: product.productID)
            }
            library.change(.addToDeck(id: id, cards: added), keys: cards.map(\.id), game: gameID)
        }
    }
}

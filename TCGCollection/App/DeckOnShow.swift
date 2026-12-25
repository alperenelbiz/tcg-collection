import SwiftUI

extension EnvironmentValues {
    /// The deck beside the card panel: the panel then has the card's copies in it.
    @Entry var deckOnShow: DeckScreenState?
}

extension DeckScreenState {
    /// The selected card's copies in this deck: a row's in its section, a result's over all sections.
    func copies(_ library: UserLibrary) -> Int? { selected.flatMap { copies(of: $0, in: library) } }

    func copies(of selected: CardSelection, in library: UserLibrary) -> Int? {
        guard let deck = library.deck(game: gameID, id: deckID) else { return nil }
        return selected.id == selected.cardKey ? DeckRules.copies(deck, cardKey: selected.cardKey) : card(of: selected, in: library)?.count ?? 0
    }

    /// One copy more or less of the selected card in this deck: a row's in its section, a result's as its `+` does. A row
    /// that is gone (taken off, moved elsewhere) comes back in its section with `+`, with the printing it was given.
    func changeSelected(by delta: Int, model: AppModel) {
        if let selected { change(selected, by: delta, model: model) }
    }

    func change(_ selected: CardSelection, by delta: Int, model: AppModel) {
        let library = model.library
        guard library.canChange(game: gameID), let game = Games.game(gameID) else { return }
        if let line = card(of: selected, in: library) { return model.stepDeckCard(line, by: delta, game: gameID, deck: deckID) }
        if selected.id != selected.cardKey, selected.id.hasPrefix(selected.cardKey + "|") {
            guard delta > 0 else { return }
            let section = String(selected.id.dropFirst(selected.cardKey.count + 1))
            return library.changeDeck(game: gameID, id: deckID) {
                DeckRules.addingOne($0, cardKey: selected.cardKey, name: selected.name, section: section,
                                    productID: selected.deckPrinting)
            }
        }
        func change(_ printings: [ProductRecord]) {
            let card = DeckCardToAdd(cardKey: selected.cardKey, name: selected.name, kind: model.deckKind(game: game, printings: printings))
            library.changeDeck(game: gameID, id: deckID) {
                delta > 0 ? DeckPage.addingOne($0, card, game: game) : DeckPage.takingOne($0, card, game: game)
            }
        }
        if let printings = search.deckPrintings[selected.cardKey] { return change(printings) }
        // The list has moved on to another text.
        Task {
            guard let printings = try? await model.reader.printings(game: gameID, cardKey: selected.cardKey), !printings.isEmpty,
                  library.canChange(game: gameID) else { return }
            change(printings)
        }
    }
}

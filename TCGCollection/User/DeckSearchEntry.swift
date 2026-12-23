import Foundation

/// Enter in the field of a deck's card search: it adds the first card found for the text on screen, and clears the text.
///
/// The list trails the typing. While it is still of another text, the typed one leaves the field at once and is looked up by
/// itself, one after the other, so a fast typist's next name starts in an empty field and no card of an older list is added.
@Observable
final class DeckSearchEntry {
    /// Why the last Enter added nothing.
    private(set) var note: String?
    /// The text it is about: it comes back into the field, and the note stays until another one is typed.
    @ObservationIgnored private var missed = ""
    @ObservationIgnored private var last: Task<Void, Never>?
    @ObservationIgnored private var waiting = 0

    /// `search`: the field's text, the menus and the list. Nothing for a blank text, or while the deck cannot change.
    func enter(_ search: CatalogScreenState, deck deckID: String, model: AppModel) {
        note = nil
        let gameID = search.gameID, asked = CatalogScreenState.Searched(text: search.text, filter: search.filter)
        guard let game = Games.game(gameID), !CardName.searchKey(asked.text).isEmpty,
              model.library.canChange(game: gameID), model.library.deck(game: gameID, id: deckID) != nil else { return }
        if waiting == 0, search.searched == asked {
            guard let first = search.cards?.first else { return say(asked.text) }
            if let printings = search.deckPrintings[first.id] {
                add(first, printings: printings, game: game, deck: deckID, model: model)
                search.text = ""
                return
            }
        }
        search.text = ""
        waiting += 1
        let before = last
        last = Task {
            await before?.value
            defer { waiting -= 1 }
            let found = await CatalogScreenState.find(asked.text, filter: asked.filter, game: gameID, forDeck: true, reader: model.reader)
            if let first = found.first, let printings = try? await model.reader.printings(game: gameID, cardKey: first.id) {
                add(first, printings: printings, game: game, deck: deckID, model: model)
            } else {
                say(asked.text)
                // To be corrected, unless the next name is being typed.
                if search.text.isEmpty { search.text = asked.text }
            }
        }
    }

    /// The field's text changed.
    func typed(_ text: String) {
        if note != nil, !text.isEmpty, text != missed { note = nil }
    }

    private func say(_ text: String) {
        missed = text
        note = "No card matches \"\(text.trimmingCharacters(in: .whitespaces))\"."
    }

    private func add(_ card: CardSummary, printings: [ProductRecord], game: GameDefinition, deck: String, model: AppModel) {
        let adding = DeckCardToAdd(cardKey: card.id, name: card.name, kind: model.deckKind(game: game, printings: printings))
        // The game may have been switched off since.
        guard model.decksWritable(game: game.id) else { return }
        model.library.changeDeck(game: game.id, id: deck) { DeckPage.addingOne($0, adding, game: game) }
    }
}

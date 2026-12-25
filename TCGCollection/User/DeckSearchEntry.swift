import Foundation

/// Enter in the field of a deck's card search: it adds the first card found for the text on screen, and clears the text. A
/// card whose name does not start with the text is only marked; the next Enter adds it.
///
/// The list trails the typing. While it is still of another text, the typed one leaves the field at once and is looked up by
/// itself, one after the other, so a fast typist's next name starts in an empty field and no card of an older list is added.
@Observable
final class DeckSearchEntry {
    /// About the text in the field; it goes when that text is changed.
    private var about: (text: String, message: String)? { didSet { if about != nil { stays += 1 } } }
    /// Goes up when an Enter leaves its text in the field. The field then selects it: the next name typed replaces it.
    private(set) var stays = 0
    /// Names that added nothing while the next one was being typed. They stay until they are added or dismissed.
    private(set) var missed: [String] = []
    private var missedUnread = false
    /// The card the next Enter adds, for that text.
    private var marked: (asked: CatalogScreenState.Searched, card: String)?
    @ObservationIgnored private var last: Task<Void, Never>?
    @ObservationIgnored private var waiting = 0

    /// The result that Return would add now (`next`), as the search pane shows it.
    var ready: String?

    static let unread = "The catalog could not be read."

    /// Why an Enter added nothing.
    var note: String? {
        let names = missed.isEmpty ? nil
            : (missedUnread ? Self.unread + " " : "") + "Not added: " + missed.map { "\"\($0)\"" }.joined(separator: ", ") + "."
        let lines = [about?.message, names].compactMap { $0 }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    /// `search`: the field's text, the menus and the list. Nothing for a blank text, or while the deck cannot change.
    /// `mark` selects a card.
    func enter(_ search: CatalogScreenState, deck deckID: String, model: AppModel, mark: @escaping (CardSelection) -> Void) {
        let gameID = search.gameID, asked = CatalogScreenState.Searched(text: search.text, filter: search.filter)
        guard let game = Games.game(gameID), !CardName.searchKey(asked.text).isEmpty,
              Self.canAdd(to: deckID, game: gameID, model: model) else { return }
        about = nil
        // What the Enter before asked about is answered with this one.
        let confirmed = marked
        marked = nil
        func isSure(_ card: CardSummary) -> Bool { Self.isSure(card, asked, marked: confirmed) }
        if waiting == 0, search.searched == asked {
            guard let first = search.cards?.first else { return about = (asked.text, Self.none(asked.text)) }
            guard isSure(first) else { return ask(first, asked, mark: mark) }
            if let printings = search.deckPrintings[first.id] {
                add(first, asked, printings: printings, game: game, deck: deckID, to: search, model: model)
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
            /// To be corrected or confirmed in the field, unless the next name is being typed there.
            @MainActor func putBack(_ message: String?) -> Bool {
                // Nor into a search that was closed since: the text would open it again.
                guard search.text.isEmpty, Self.isOnShow(deckID, model) else { return false }
                if let message { about = (asked.text, message) }
                search.text = asked.text
                return true
            }
            do {
                let found = try await CatalogScreenState.find(asked, game: gameID, forDeck: true, model: model)
                guard let first = found.first else {
                    if !putBack(Self.none(asked.text)) { miss(asked.text, deck: deckID, model: model) }
                    return
                }
                guard isSure(first) else {
                    if putBack(nil) { ask(first, asked, mark: mark) } else { miss(asked.text, deck: deckID, model: model) }
                    return
                }
                let printings = try await model.reader.printings(game: gameID, cardKey: first.id)
                // Since the Enter the file may have been refused, the deck deleted, the game or its decks switched off.
                guard Self.canAdd(to: deckID, game: gameID, model: model) else { return miss(asked.text, deck: deckID, model: model) }
                add(first, asked, printings: printings, game: game, deck: deckID, to: search, model: model)
            } catch {
                if !putBack(Self.unread) { miss(asked.text, unread: true, deck: deckID, model: model) }
            }
        }
    }

    /// The card an Enter would add at once; nil while it would only ask, or look the text up first.
    func next(_ search: CatalogScreenState, deck deckID: String, model: AppModel) -> String? {
        let asked = CatalogScreenState.Searched(text: search.text, filter: search.filter)
        guard search.searched == asked, !CardName.searchKey(asked.text).isEmpty, let first = search.cards?.first,
              Self.isSure(first, asked, marked: marked), Self.canAdd(to: deckID, game: search.gameID, model: model) else { return nil }
        return first.id
    }

    /// The field's text changed.
    func typed(_ text: String) {
        guard let about, about.text != text else { return }
        self.about = nil
        marked = nil
        // Not corrected but typed over with the next name: it may not have been seen.
        if !text.isEmpty, text.count < about.text.count - 1 { miss(about.text) }
    }

    func dismiss() {
        missed = []
        missedUnread = false
    }

    private static func isSure(_ card: CardSummary, _ asked: CatalogScreenState.Searched,
                               marked: (asked: CatalogScreenState.Searched, card: String)?) -> Bool {
        card.id.hasPrefix(CardName.searchKey(asked.text)) || marked.map { $0.asked == asked && $0.card == card.id } == true
    }

    private static func canAdd(to deck: String, game: String, model: AppModel) -> Bool {
        model.decksWritable(game: game) && model.library.canChange(game: game) && model.library.deck(game: game, id: deck) != nil
    }

    private static func none(_ text: String) -> String { "No card matches \"\(text.trimmingCharacters(in: .whitespaces))\"." }

    private static func isOnShow(_ deck: String, _ model: AppModel) -> Bool { model.deckSearch.isShown && model.screen == .deck(deck) }

    private func miss(_ text: String, unread: Bool = false, deck: String, model: AppModel) {
        let name = text.trimmingCharacters(in: .whitespaces)
        // Closed since the Enter, or another deck's now, the search does not show the note: the status line says it.
        guard Self.isOnShow(deck, model) else { return model.say((unread ? Self.unread + " " : "") + "Not added: \"\(name)\".") }
        miss(name)
        if unread { missedUnread = true }
    }

    private func miss(_ text: String) {
        let name = text.trimmingCharacters(in: .whitespaces)
        if !missed.contains(name) { missed.append(name) }
    }

    private func ask(_ card: CardSummary, _ asked: CatalogScreenState.Searched, mark: (CardSelection) -> Void) {
        marked = (asked, card.id)
        about = (asked.text, "Press Enter again to add \(card.name).")
        mark(card.selection)
    }

    private func add(_ card: CardSummary, _ asked: CatalogScreenState.Searched, printings: [ProductRecord], game: GameDefinition, deck: String,
                     to search: CatalogScreenState, model: AppModel) {
        let adding = DeckCardToAdd(cardKey: card.id, name: card.name, kind: model.deckKind(game: game, printings: printings))
        // The deck shows the new card from them until its own join has read it.
        if search.deckPrintings[card.id] == nil { search.deckPrintings[card.id] = printings }
        model.library.changeDeck(game: game.id, id: deck) { DeckPage.addingOne($0, adding, game: game) }
        missed.removeAll { CardName.searchKey($0) == CardName.searchKey(asked.text) || CardName.searchKey($0) == card.id }
        if missed.isEmpty { missedUnread = false }
    }
}

extension CardSummary {
    /// The card on its cover printing. Its id is the card key, never a deck line's (which has a section).
    var selection: CardSelection {
        CardSelection(id: id, product: cover, cardKey: id, name: name, finish: nil, offersPrintings: true)
    }
}

import SwiftUI

/// The items for a deck: the "…" menu of the Mac's tools and of the iPhone, and the menu bar's Deck menu. Rename…, Export…,
/// Format ▸ (a game with more than one format), Active, Move Up, Move Down (off at the ends), Delete Deck….
struct DeckMenuItems: View {
    /// Not from the environment: the menu bar has none.
    let model: AppModel
    let state: DeckScreenState
    /// In the menu bar nothing beside an item says what it is about, so its name does. (And a UI test tells it from the one
    /// in the window.)
    var inMenuBar = false

    var body: some View {
        let library = model.library, gameID = state.gameID, deckID = state.deckID
        let game = Games.game(gameID) ?? Games.all[0]
        let deck = library.deck(game: gameID, id: deckID)
        Button(inMenuBar ? "Rename Deck…" : "Rename…") { model.afterCardSheet { state.renaming = true } }
            .accessibilityIdentifier(id("deck-rename"))
        // A80: the deck as text and as a picture, taken now.
        Button(inMenuBar ? "Export Deck…" : "Export…") {
            if let deck {
                let image = state.content(deck, game: game, model: model).flatMap { DeckImage(deck, content: $0, game: game, ygo: model.ygoIndex) }
                let content = DeckExportContent(deckName: deck.name, text: DeckExport.text(deck, format: game.format(deck.format)),
                                                image: image.map { ImageJob($0) })
                model.afterCardSheet { state.exporting = content }
            }
        }
        .disabled(deck == nil)
        .accessibilityIdentifier(id("deck-export"))
        if game.formats.count > 1 {
            Menu(inMenuBar ? "Deck Format" : "Format") {
                ForEach(game.formats) { format in
                    Toggle(format.name, isOn: Binding(get: { deck?.format == format.id }, set: { on in
                        guard on else { return }
                        let kinds = state.join.read?.kinds ?? [:]
                        library.changeDeck(game: gameID, id: deckID) {
                            DeckPage.changingFormat($0, to: format, game: game, kinds: kinds)
                        }
                    }))
                    .accessibilityIdentifier(id("deck-format-\(format.id)"))
                }
            }
            .accessibilityIdentifier(id("deck-format"))
        }
        Toggle(inMenuBar ? "Active Deck" : "Active", isOn: Binding(get: { deck?.active ?? false }, set: { on in
            library.setDeckActive(on, game: gameID, id: deckID)
        }))
        .accessibilityIdentifier(id("deck-active"))
        // E6: one step along the deck order (the sidebar's order, which serves the active decks, E4).
        let decks = library.decks(game: gameID)
        Button(inMenuBar ? "Move Deck Up" : "Move Up") { move(by: -1) }
            .disabled(DeckPage.movedIndex(of: deckID, in: decks, by: -1) == nil)
            .accessibilityIdentifier(id("deck-move-up"))
        Button(inMenuBar ? "Move Deck Down" : "Move Down") { move(by: 1) }
            .disabled(DeckPage.movedIndex(of: deckID, in: decks, by: 1) == nil)
            .accessibilityIdentifier(id("deck-move-down"))
        Divider()
        Button(inMenuBar ? "Delete This Deck…" : "Delete Deck…") { model.afterCardSheet { state.confirmsDelete = true } }
            .accessibilityIdentifier(id("deck-delete"))
    }

    private func id(_ name: String) -> String { inMenuBar ? "menu-bar-\(name)" : name }

    /// Moves the deck one step along the deck order, from the order at the click (not at the render).
    private func move(by step: Int) {
        let library = model.library
        guard let index = DeckPage.movedIndex(of: state.deckID, in: library.decks(game: state.gameID), by: step) else { return }
        library.moveDeck(game: state.gameID, id: state.deckID, to: index)
    }
}

/// What moves a card of the deck between the sections of its format (D9, A79).
struct DeckMoves {
    let model: AppModel
    let state: DeckScreenState
    let card: DeckCard

    /// Every section but the card's.
    var others: [DeckSection] {
        let game = Games.game(state.gameID) ?? Games.all[0]
        return game.format(model.library.deck(game: state.gameID, id: state.deckID)?.format ?? "").sections.filter { $0.id != card.section }
    }

    func move(to section: String) {
        change { DeckRules.moving($0, cardKey: card.cardKey, from: card.section, to: section) }
        #if os(macOS)
        state.selectionMoved(from: card, to: section)
        #endif
    }

    func moveOne(to section: String) {
        change { DeckRules.movingOne($0, cardKey: card.cardKey, from: card.section, to: section) }
    }

    func addOne(to section: String) {
        change { DeckRules.addingOne($0, cardKey: card.cardKey, name: card.name, section: section, productID: card.productID) }
    }

    private func change(_ edit: (Deck) -> Deck) {
        model.library.changeDeck(game: state.gameID, id: state.deckID, edit)
    }
}

/// D9: a cell's or a row's context menu: "Move to" ▸ every other section of the format (every copy). A79: "Add one to"
/// ▸ every other section (one copy more there), and while the line holds 2 copies or more "Move one to" ▸ them.
struct DeckMoveItems: View {
    let model: AppModel
    let state: DeckScreenState
    let card: DeckCard
    var inMenuBar = false

    var body: some View {
        let moves = DeckMoves(model: model, state: state, card: card), others = moves.others
        Group {
            Menu(inMenuBar ? "Move Card to" : "Move to") {
                ForEach(others) { section in Button(section.name) { moves.move(to: section.id) } }
            }
            if card.count > 1 {
                Menu(inMenuBar ? "Move One Copy to" : "Move one to") {
                    ForEach(others) { section in Button(section.name) { moves.moveOne(to: section.id) } }
                }
            }
            Menu(inMenuBar ? "Add One Copy to" : "Add one to") {
                ForEach(others) { section in Button(section.name) { moves.addOne(to: section.id) } }
            }
        }
        .disabled(!model.library.canChange(game: state.gameID))
    }
}

extension UserLibrary {
    func setDeckActive(_ active: Bool, game: String, id: String) {
        changeDeck(game: game, id: id) { deck in
            var deck = deck
            deck.active = active
            return deck
        }
    }
}

extension DeckScreenState {
    /// The line of the deck that is selected.
    func selectedCard(_ library: UserLibrary) -> DeckCard? {
        selected.flatMap { card(of: $0, in: library) }
    }

    func card(of selection: CardSelection, in library: UserLibrary) -> DeckCard? {
        library.deck(game: gameID, id: deckID)?.cards.first { $0.id == selection.id }
    }

    /// "Move to" on the selected line: the selection goes along.
    func selectionMoved(from card: DeckCard, to section: String) {
        guard let selected, selected.id == card.id, let product = selected.product else { return }
        self.selected = CardSelection(id: DeckCard(cardKey: card.cardKey, name: card.name, section: section, count: 1).id,
                                      product: product, cardKey: card.cardKey, name: selected.name, finish: nil, offersPrintings: false,
                                      deckPrinting: selected.deckPrinting)
    }
}

#if os(macOS)
/// The context menu's items for the selected row. Without one they are there and off, so that they can be found.
struct SelectedRowItems: View {
    let model: AppModel
    let state: DeckScreenState
    var inMenuBar = false

    var body: some View {
        if let card = state.selectedCard(model.library) {
            Section(card.name) { DeckMoveItems(model: model, state: state, card: card, inMenuBar: inMenuBar) }
        } else {
            Section("Select a card of the deck") {
                // Buttons: a menu without items stays on in AppKit, whatever `disabled` says.
                Button(inMenuBar ? "Move Card to" : "Move to") {}.disabled(true)
                Button(inMenuBar ? "Add One Copy to" : "Add one to") {}.disabled(true)
            }
        }
    }
}

extension FocusedValues {
    /// The deck's page on show in the window in front; none under a card's page.
    @Entry var deckPage: DeckScreenState?
}

/// The menu bar's Deck menu: all of the deck page's tools. A view of its own, so a change redraws only its items. No
/// shortcuts: see `CardsCommands`.
struct DeckCommands: View {
    let model: AppModel?
    @FocusedValue(\.deckPage) private var state

    var body: some View {
        if let model, let state, model.library.deck(game: state.gameID, id: state.deckID) != nil {
            Group {
                Button("Paste into Deck…") { model.pasteDeck(into: state.deckID) }
                Divider()
                DeckMenuItems(model: model, state: state, inMenuBar: true)
                Divider()
                SelectedRowItems(model: model, state: state, inMenuBar: true)
            }
            .disabled(!Self.canChange(state, model: model))
            Divider()
            Toggle("Show Deck as Gallery", isOn: shown(.gallery, model))
            Toggle("Show Deck as Rows", isOn: shown(.list, model))
            DeckArrangeMenus(model: model, gameID: state.gameID, inMenuBar: true)
        } else {
            Button("Open a Deck First") {}.disabled(true)
        }
    }

    /// Not under a sheet or a dialog (`AppModel.coversUndo`): the deck under it would change, or a second sheet be asked for.
    static func canChange(_ state: DeckScreenState, model: AppModel) -> Bool {
        model.library.canChange(game: state.gameID) && !model.coversUndo
    }

    private func shown(_ mode: DeckViewMode, _ model: AppModel) -> Binding<Bool> {
        Binding(get: { model.deckViewMode == mode }, set: { if $0 { model.deckViewMode = mode } })
    }
}
#endif

#if os(macOS)
import SwiftUI

/// The card search beside a deck. A press on a picture selects the card; the `+` on it adds one copy to the card's default
/// section (`DeckPage.addingOne`), and Enter in the field the first result (`DeckSearchEntry`). The field keeps the keys.
struct DeckSearchPane: View {
    let deckID: String
    let state: CatalogScreenState
    let entry: DeckSearchEntry
    /// The deck page's one selected card.
    @Binding var selected: CardSelection?
    var typing: FocusState<Bool>.Binding

    var body: some View {
        // Nothing here reads the text: a key redraws the field, not up to 300 cells.
        VStack(alignment: .leading, spacing: 0) {
            DeckSearchField(deckID: deckID, state: state, entry: entry, selected: $selected, typing: typing)
                .padding([.horizontal, .top], Theme.margin)
            DeckSearchFilters(state: state)
                .padding(.horizontal, Theme.margin)
                .padding(.vertical, 10)
            DeckSearchResults(deckID: deckID, state: state, selected: $selected)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background { DeckSearchRunner(state: state) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("deck-add-screen")
    }
}

/// Searches again whenever the text, the menus or the catalog change.
private struct DeckSearchRunner: View {
    let state: CatalogScreenState
    @Environment(AppModel.self) private var model

    var body: some View {
        Color.clear
            .accessibilityHidden(true)
            .task(id: SearchKey(text: state.text, filter: state.filter, catalogVersion: model.catalogVersion,
                                ygoIndexVersion: model.ygoIndexVersion)) {
                // Debounce: a new key cancels this task while it sleeps.
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                await state.search(model: model, forDeck: true)
            }
            // The first name typed does not wait for all of the game's names.
            .task(id: model.catalogVersion) {
                if model.catalogSettled(game: state.gameID) { model.quickAdd.names.warm(game: state.gameID, version: model.catalogVersion) }
            }
    }
}

private struct DeckSearchResults: View {
    let deckID: String
    let state: CatalogScreenState
    @Binding var selected: CardSelection?
    @Environment(AppModel.self) private var model
    @State private var owned = OwnedOfResults()

    var body: some View {
        if let cards = state.cards, cards.isEmpty {
            let text = state.searched?.text.trimmingCharacters(in: .whitespaces) ?? ""
            Group {
                if state.failed {
                    EmptyMessage(sentence: DeckSearchEntry.unread)
                } else if state.catalogEmpty {
                    EmptyCatalogMessage()
                } else {
                    EmptyMessage(sentence: text.isEmpty ? "No card matches these filters." : "No card matches \"\(text)\".")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("empty-state")
        } else {
            let library = model.library, game = Games.game(state.gameID) ?? Games.all[0]
            let deck = library.deck(game: game.id, id: deckID), printings = state.deckPrintings
            let owned = owned.copies(printings, library: library, game: game.id)
            ScrollView {
                DeckSearchGrid {
                    if let cards = state.cards {
                        ForEach(cards) { card in
                            DeckSearchCell(card: card, printings: printings[card.id], owned: owned[card.id] ?? 0,
                                           game: game, deck: deck, selected: $selected)
                        }
                    } else {
                        ForEach(0..<9, id: \.self) { _ in PlaceholderCell() }
                    }
                }
            }
            .accessibilityIdentifier("gallery")
            .followsSelection(state.cards ?? [], selected: $selected, changesOwned: false) { $0.selection }
        }
    }
}

/// The copies owned of each result, counted once per search and state of the library, not at every selection. Not observed.
final class OwnedOfResults {
    private var key: (version: Int, printings: [String: [ProductRecord]])?
    private var counted: [String: Int] = [:]
    private(set) var counts = 0

    func copies(_ printings: [String: [ProductRecord]], library: UserLibrary, game: String) -> [String: Int] {
        // Equal dictionaries that share their storage compare at once.
        if let key, key.version == library.version, key.printings == printings { return counted }
        key = (library.version, printings)
        counted = WantedList.ownedByCard(rows: library.rows(game: game), printings: printings)
        counts += 1
        return counted
    }
}

private struct DeckSearchField: View {
    let deckID: String
    @Bindable var state: CatalogScreenState
    let entry: DeckSearchEntry
    @Binding var selected: CardSelection?
    var typing: FocusState<Bool>.Binding
    @Environment(AppModel.self) private var model

    @State private var selection: TextSelection?

    var body: some View {
        let setting = model.deckSearch
        VStack(alignment: .leading, spacing: Theme.lineGap) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Theme.muted)
                    .accessibilityHidden(true)
                TextField("Card name", text: $state.text, selection: $selection, prompt: Text("Card name, then Enter to add").foregroundStyle(Theme.faint))
                    .textFieldStyle(.plain)
                    .foregroundStyle(Theme.text)
                    .autocorrectionDisabled()
                    .focused(typing)
                    .onSubmit {
                        // Enter held down must not select a card and add it in one press.
                        if NSApp.currentEvent?.type != .keyDown || NSApp.currentEvent?.isARepeat == false {
                            entry.enter(state, deck: deckID, model: model) { selected = $0 }
                        }
                        // Return ends a field's editing.
                        typing.wrappedValue = true
                    }
                    .onExitCommand {
                        if !state.text.isEmpty {
                            state.text = ""
                        } else if setting.isOver {
                            setting.hide()
                        }
                    }
                    .accessibilityIdentifier("deck-search-field")
                if !state.text.isEmpty {
                    Button("Clear the text", systemImage: "xmark.circle.fill") {
                        state.text = ""
                        typing.wrappedValue = true
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.muted)
                    .help("Clear")
                    .accessibilityIdentifier("deck-search-clear")
                }
            }
            .font(Theme.bodyFont)
            .padding(.horizontal, 10)
            .frame(height: Theme.deckSearchFieldHeight)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 8))
            if let note = entry.note {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(note)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("deck-search-note")
                    if !entry.missed.isEmpty {
                        Spacer(minLength: 0)
                        Button("Dismiss") { entry.dismiss() }
                            .buttonStyle(.plain)
                            .foregroundStyle(Theme.text)
                            .accessibilityIdentifier("deck-search-dismiss")
                    }
                }
                .font(Theme.lineFont)
            }
        }
        .onChange(of: state.text) { _, text in entry.typed(text) }
        .onChange(of: entry.stays) {
            // Once the text is back in the field.
            Task { selection = state.text.isEmpty ? nil : TextSelection(range: state.text.startIndex..<state.text.endIndex) }
        }
        .onChange(of: setting.wantsFocus, initial: true) { _, wants in
            guard wants else { return }
            setting.wantsFocus = false
            // Once the field is in the window.
            Task { typing.wrappedValue = true }
        }
    }
}

/// Set, Rarity and Type, as in All cards; cut titles rather than a wider pane.
private struct DeckSearchFilters: View {
    @Bindable var state: CatalogScreenState
    @Environment(AppModel.self) private var model
    @State private var sets: [SetRecord] = []

    var body: some View {
        let facets = model.facets(game: state.gameID)
        HStack(spacing: 6) {
            FilterMenu(title: "Set", selection: $state.filter.groupID, choices: sets.map { ($0.groupID, $0.name) })
            FilterMenu(title: "Rarity", selection: $state.filter.rarity, choices: (facets?.rarities ?? []).map { ($0, $0) })
            FilterMenu(title: "Type", selection: $state.filter.typeFacet, choices: (facets?.types ?? []).map { ($0, $0) })
            if state.filtersOn > 0 {
                ClearFiltersButton(identifier: "catalog-clear-filters") { state.clearFilters() }
                    .buttonStyle(FieldButtonStyle(font: Theme.lineFont))
                    .fixedSize()
            }
            Spacer(minLength: 0)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(FieldButtonStyle(font: Theme.lineFont))
        .lineLimit(1)
        .task(id: model.filtersVersion) { sets = (try? await model.reader.sets(game: state.gameID)) ?? [] }
    }
}

private struct DeckSearchGrid<Cells: View>: View {
    @ViewBuilder let cells: Cells
    @Environment(\.galleryKeys) private var keys

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: Theme.deckSearchCellMinWidth), spacing: Theme.deckSearchGap, alignment: .top)],
                  spacing: Theme.deckSearchGap) { cells }
            .onGeometryChange(for: Int.self) {
                GridMove.columns(width: $0.size.width, minimum: Theme.deckSearchCellMinWidth, gap: Theme.deckSearchGap)
            } action: { keys?.columns = $0 }
            .padding([.horizontal, .bottom], Theme.margin)
            // The first row's selection ring and hover.
            .padding(.top, 6)
    }
}

/// A result: the catalog's cell with "own n", the neutral `+` on its picture, and the deck's copies as a badge.
private struct DeckSearchCell: View {
    let card: CardSummary
    /// Every printing of the card; nil until the search has read them.
    let printings: [ProductRecord]?
    let owned: Int
    let game: GameDefinition
    let deck: Deck?
    @Binding var selected: CardSelection?
    @Environment(AppModel.self) private var model

    var body: some View {
        let library = model.library
        let adding = printings.map { DeckCardToAdd(cardKey: card.id, name: card.name, kind: model.deckKind(game: game, printings: $0)) }
        let count = deck.flatMap { deck in adding.map { DeckPage.searchCount(deck, $0, game: game) } }
        let copies = deck.map { DeckRules.copies($0, cardKey: card.id) } ?? 0
        let canChange = library.canChange(game: game.id) && count != nil
        let price = model.prices.cheapest(game: game.id, productIDs: card.productIDs)
        SelectableCell(selection: card.selection, selected: $selected) {
            CardCell(content: CellContent(product: card.cover, name: card.name, left: library.canChange(game: game.id) ? "own \(owned)" : "",
                                          price: price), selected: selected?.id == card.id)
        }
        .accessibilityLabel(DeckPage.searchText(name: card.name, copies: copies, owned: owned, price: price))
        .accessibilityIdentifier("card-cell-\(card.id)")
        .overlay(alignment: .top) {
            // The picture's place in the cell; only the button on it takes a click.
            Color.clear
                .aspectRatio(PictureSize.cell.aspectRatio, contentMode: .fit)
                .overlay(alignment: .bottomTrailing) {
                    Button { change(adding, DeckPage.addingOne) } label: { Image(systemName: "plus") }
                        .buttonStyle(AddButtonStyle())
                        .disabled(!canChange || count.map { $0.copies >= $0.plusLimit } ?? true)
                        .help("Add to the deck")
                        .accessibilityLabel("Add one \(card.name)")
                        .accessibilityIdentifier("deck-add-plus-\(card.id)")
                        .padding(5)
                }
                .overlay(alignment: .bottomLeading) {
                    if copies > 0 {
                        Text("\(copies)")
                            .font(Theme.sectionFont)
                            .monospacedDigit()
                            .foregroundStyle(Theme.ground)
                            .padding(.horizontal, 6)
                            .frame(minWidth: Theme.deckSearchBadge, minHeight: Theme.deckSearchBadge)
                            .background(Theme.text, in: Capsule())
                            .padding(7)
                            .allowsHitTesting(false)
                            .accessibilityIdentifier("deck-add-value-\(card.id)")
                    }
                }
        }
        .contextMenu {
            Button("Add One to the Deck") { change(adding, DeckPage.addingOne) }
                .disabled(!canChange || count.map { $0.copies >= $0.plusLimit } ?? true)
            Button("Take One off the Deck") { change(adding, DeckPage.takingOne) }
                .disabled(!canChange || copies == 0)
        }
    }

    private func change(_ card: DeckCardToAdd?, _ edit: (Deck, DeckCardToAdd, GameDefinition) -> Deck) {
        guard let card, let deck else { return }
        model.library.changeDeck(game: game.id, id: deck.id) { edit($0, card, game) }
    }
}

extension DeckPage {
    /// What VoiceOver reads for a result: "Anger, 1 in the deck, own 2, $0.41".
    nonisolated static func searchText(name: String, copies: Int, owned: Int, price: ShownPrice?) -> String {
        [name, copies > 0 ? "\(copies) in the deck" : nil, "own \(owned)", price.map { CardFacts.priceText($0) } ?? "no price"]
            .compactMap { $0 }.joined(separator: ", ")
    }
}

/// The round `+` on a picture: neutral, or a gallery would hold a dozen accent marks.
private struct AddButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.sectionFont)
            .foregroundStyle(isEnabled ? Theme.text : Theme.faint)
            .frame(width: Theme.deckSearchButton, height: Theme.deckSearchButton)
            .background(hovering && isEnabled ? Theme.addButtonHover : Theme.raised, in: Circle())
            .overlay { Circle().strokeBorder(Theme.messageOutline) }
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Circle())
            .onHover { hovering = $0 }
    }
}
#endif

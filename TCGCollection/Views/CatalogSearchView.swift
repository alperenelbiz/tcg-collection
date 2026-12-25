import SwiftUI

/// What All cards shows for one game: the search, the filters, the last results, the gallery's scroll position and the
/// open card pages. The window keeps it (`CatalogMemory`), so a visit to the Collection loses none of it.
@Observable
final class CatalogScreenState {
    let gameID: String
    var text: String
    var filter = CardFilter()
    var path = NavigationPath()
    /// Nil until the first search has ended.
    var cards: [CardSummary]?
    var hasMore = false
    var catalogEmpty = false
    /// The card at the top of the gallery.
    var scrolledTo: String?
    var selected: CardSelection?
    /// A deck's search only: every printing of each card in `cards`, in the catalog's order, read in
    /// one batched call per search; a cell's kind comes from them (`CardKinds.deckKind`), not from its cover alone, which
    /// a filter chose. A card without an entry has no kind yet: its count control is off.
    var deckPrintings: [String: [ProductRecord]] = [:]
    /// What `cards` were found for. The list trails the typing: a deck's search adds its first card only while they agree.
    private(set) var searched: Searched?

    struct Searched: Equatable {
        let text: String
        let filter: CardFilter
    }

    init(gameID: String, search: String) {
        self.gameID = gameID
        text = search
    }

    /// A search's result: the cards, and for a deck's search their printings, written together, so no frame shows the new
    /// cards with their controls off. Printings that could not be read (nil) keep the last good read: an earlier read is
    /// not overwritten, and the next appearance of the screen searches (and reads) again (final fix B9). An unchanged
    /// value is not written, so nothing redraws on a return to the screen.
    func show(_ shown: [CardSummary], printings: [String: [ProductRecord]]?, for found: Searched? = nil) {
        if let printings, deckPrintings != printings { deckPrintings = printings }
        if cards != shown { cards = shown }
        if searched != found { searched = found }
    }

    /// A search text with a word in it, or a filter.
    var isSearching: Bool { filtersOn > 0 || !CardName.searchKey(text).isEmpty }

    static let limit = 300

    /// The last read of the catalog failed: "No card matches" would not be true.
    private(set) var failed = false

    /// The cards of a text and the menus, one more than the limit when there are more. For a deck the best names come first,
    /// also those the limit cut off: without a filter ranked among every name of the game, as in Quick Add.
    static func find(_ asked: Searched, game: String, forDeck: Bool, model: AppModel) async throws -> [CardSummary] {
        let found = try await model.reader.search(game: game, text: asked.text, filter: asked.filter, limit: limit + 1)
        guard forDeck, !CardName.searchKey(asked.text).isEmpty else { return found }
        guard asked.filter == CardFilter() else { return DeckSearchOrder.ranked(found, text: asked.text) }
        return DeckSearchOrder.merged(best: try await model.quickAdd.names.cards(asked.text, game: game, version: model.catalogVersion),
                                      rest: found)
    }

    /// Searches what the field and the menus say now. An overtaken search shows nothing.
    func search(model: AppModel, forDeck: Bool) async {
        let game = model.gameID, asked = Searched(text: text, filter: filter)
        do {
            let found = try await Self.find(asked, game: game, forDeck: forDeck, model: model)
            let empty = found.isEmpty ? try await model.reader.progress(game: game).fetched == 0 : false
            guard !Task.isCancelled else { return }
            let shown = Array(found.prefix(Self.limit))
            // A deck's search: the printings of the cards shown, in one call for the whole result, off the main thread
            // (`reader`), before the cells show, so a cell's kind is the card page's. A failed read gives nil (`show`).
            var printings: [String: [ProductRecord]]?
            if forDeck {
                printings = try? await model.reader.printings(game: game, cardKeys: shown.map(\.id))
                guard !Task.isCancelled else { return }
            }
            show(shown, printings: printings, for: asked)
            hasMore = found.count > Self.limit
            catalogEmpty = empty
            if failed { failed = false }
        } catch {
            guard !Task.isCancelled else { return }
            // The cards are of an older text.
            show([], printings: nil)
            hasMore = false
            catalogEmpty = false
            failed = true
        }
    }

    /// How many of the three menus (Set, Rarity, Type) have a choice. The search text is not a filter.
    var filtersOn: Int { [filter.groupID != nil, filter.rarity != nil, filter.typeFacet != nil].filter { $0 }.count }

    /// Sets the three menus back to "All"; the search text stays.
    func clearFilters() {
        filter = CardFilter()
    }
}

/// The window's All cards state: the current game's only; another game starts afresh with the `-search` text, as before.
/// Not observed: it hands out the same `CatalogScreenState` for as long as the game stays.
final class CatalogMemory {
    private var current: CatalogScreenState?

    func state(game: String, search: String?) -> CatalogScreenState {
        if let current, current.gameID == game { return current }
        let fresh = CatalogScreenState(gameID: game, search: search ?? "")
        current = fresh
        return fresh
    }

    /// As `ScreenMemory.keep(game:)`: a state of another game than the window's is dropped.
    func keep(game: String) {
        if let current, current.gameID != game { self.current = nil }
    }
}

/// The catalog of the selected game: search field, three filter menus, and a gallery of cards. All cards shows it as its
/// root; a deck's "Add cards" pushes it on the deck's stack with the deck as its target (`deckID`, D10): the title "Add to
/// <deck name>", "own 1" under every name, and on every picture a `+` and the deck's copies (`DeckAddCell`). A press on
/// a cell selects its card; the caller puts the card panel beside it (`cardInspector`).
struct CatalogSearchView: View {
    /// Placeholder cells while the first search runs: about one window of the gallery.
    private static let placeholders = 12

    @Environment(AppModel.self) private var model
    @Bindable var state: CatalogScreenState
    /// The deck "Add cards" adds to; nil for All cards.
    var deckID: String? = nil
    /// "Rebuild catalog…" asked for its question: All cards has the Mac's Catalog menu. Nil: no menu.
    var confirmRebuild: Binding<Bool>? = nil
    @State private var sets: [SetRecord] = []
    @State private var owned = OwnedOfResults()

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { Theme.ground.ignoresSafeArea() }
            .catalogChrome(state, deckID: deckID, sets: sets, confirmRebuild: confirmRebuild)
            // A deck's search reads its cards' printings again when the Yu-Gi-Oh! index is replaced (final fix B7).
            .task(id: SearchKey(text: state.text, filter: state.filter, catalogVersion: model.catalogVersion,
                                ygoIndexVersion: deckID == nil ? 0 : model.ygoIndexVersion)) { await search() }
            // The set list is cheap; the rarity and type lists come from `model.facets` (a file, P4).
            .task(id: model.filtersVersion) { await loadSets() }
    }

    @ViewBuilder private var content: some View {
        if let cards = state.cards, cards.isEmpty {
            Group {
                if state.failed {
                    EmptyMessage(sentence: DeckSearchEntry.unread)
                } else if state.catalogEmpty {
                    EmptyCatalogMessage()
                } else {
                    EmptyMessage(sentence: state.text.trimmingCharacters(in: .whitespaces).isEmpty
                                 ? "No card matches these filters."
                                 : "No card matches \"\(state.text)\".")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("empty-state")
        } else {
            ScrollView {
                GalleryGrid(minimum: deckID == nil ? Theme.plainCellMinWidth : Theme.cellMinWidth) {
                    if let cards = state.cards {
                        ForEach(cards) { card in
                            #if os(iOS)
                            if let deckID {
                                DeckAddCell(gameID: state.gameID, deckID: deckID, card: card, printings: state.deckPrintings[card.id]) {
                                    deckCell(card, deckID: deckID)
                                }
                            } else {
                                cell(card)
                            }
                            #else
                            cell(card)
                            #endif
                        }
                    } else {
                        // Loading: until the first search has ended, the final layout with flat `surface` blocks where
                        // the pictures will be. No shimmer.
                        ForEach(0..<Self.placeholders, id: \.self) { _ in PlaceholderCell() }
                    }
                }
            }
            .keepsPlace($state.scrolledTo)
            .accessibilityIdentifier("gallery")
            // In a deck's search the counts under the cells are the deck's: the keys change no owned count there.
            .followsSelection(state.cards ?? [], selected: $state.selected, changesOwned: deckID == nil) { selection(of: $0) }
        }
    }

    private func cell(_ card: CardSummary) -> some View {
        let isSelected = card.id == state.selected?.id
        return SelectableCell(selection: selection(of: card), selected: $state.selected) {
            CardCell(content: cellContent(card), selected: isSelected)
        }
        .accessibilityIdentifier("card-cell-\(card.id)")
    }

    #if os(iOS)
    /// A deck's search: how many are owned in the place of the printings.
    private func deckCell(_ card: CardSummary, deckID: String) -> some View {
        let library = model.library, game = state.gameID
        let owned = library.canChange(game: game) ? owned.copies(state.deckPrintings, library: library, game: game)[card.id] ?? 0 : nil
        let copies = library.deck(game: game, id: deckID)?.cards.filter { $0.cardKey == card.id }.reduce(0) { $0 + $1.count } ?? 0
        let price = card.price(model.prices)
        return SelectableCell(selection: selection(of: card), selected: $state.selected) {
            CardCell(content: CellContent(product: card.cover, name: card.name, left: owned.map { "own \($0)" } ?? "",
                                          price: price), selected: card.id == state.selected?.id)
        }
        .accessibilityLabel(DeckPage.searchText(name: card.name, copies: copies, owned: owned, price: price))
        .accessibilityIdentifier("card-cell-\(card.id)")
    }
    #endif

    /// The card on its cover printing.
    private func selection(of card: CardSummary) -> CardSelection {
        CardSelection(id: card.id, product: card.cover, cardKey: card.id, name: card.name, finish: nil, offersPrintings: true)
    }

    /// A catalog cell: the card's cover printing with its price, and how many printings passed the filter.
    private func cellContent(_ card: CardSummary) -> CellContent {
        CellContent(product: card.cover, name: card.name, left: card.printings > 1 ? "\(card.printings) printings" : "",
                    price: card.price(model.prices))
    }

    private func search() async {
        // Debounce: a new key cancels this task while it sleeps.
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        await state.search(model: model, forDeck: deckID != nil)
    }

    private func loadSets() async {
        sets = (try? await model.reader.sets(game: model.gameID)) ?? []
    }
}

/// The game has no card at all. "Downloading" only while a sync runs; otherwise the reason, and a way to try again.
/// With no store file open (P8), the reason and a reset that the next launch does (not for a lack of disk space).
/// One sentence and at most one action each; the status line below the sidebar keeps the details (progress, reason).
struct EmptyCatalogMessage: View {
    @Environment(AppModel.self) private var model
    @State private var confirmReset = false

    var body: some View {
        if model.storeFailure != nil {
            Group {
                if model.catalogResetRequested {
                    EmptyMessage(sentence: "Quit and open the app again to reset the catalog.")
                } else {
                    // One clean sentence here; the technical reason (`failure`) is the status line's.
                    EmptyMessage(sentence: "The catalog cannot be opened.") {
                        if model.canResetCatalog {
                            Button("Reset the catalog…") { confirmReset = true }
                                .accessibilityIdentifier("reset-catalog")
                        }
                    }
                }
            }
            .coversUndo(confirmReset)
            .confirmationDialog("The catalog on this Mac is set aside and downloaded again. About 1,100 requests and 205 MB. If its sets were already fetched today, the download starts tomorrow.",
                                isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Reset the catalog") { model.requestCatalogReset() }
            }
        } else if model.catalogWaits {
            // The sets were fetched today into a store that is gone: no Try again before the next UTC day. Before the
            // "Downloading" branch: a held sync still runs the price step, but downloads no catalog.
            EmptyMessage(sentence: StatusText.resetWaits)
        } else if model.status.isSyncing {
            EmptyMessage(sentence: "Downloading the catalog…")
        } else if model.options.offline {
            EmptyMessage(sentence: "Offline. The catalog is empty.")
        } else {
            EmptyMessage(sentence: "The catalog could not be downloaded.") {
                Button("Try again") { Task { await model.refresh(rebuild: false) } }
            }
        }
    }
}

/// A gallery cell before its card is known: the picture's `surface` block and the two text lines' height, blank. All
/// cards and the Collection use it.
struct PlaceholderCell: View {
    var fill = Theme.surface

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            fill
                .aspectRatio(59.0 / 86.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: Theme.pictureRadius))
            Text(" ").font(Theme.bodyFont).padding(.top, 7)
            Text(" ").font(Theme.lineFont).padding(.top, 1)
        }
        .accessibilityHidden(true)
    }
}

extension CatalogScreenState {
    /// How many cards are shown; nothing before the first search.
    var subtitle: String {
        guard let cards else { return "" }
        if hasMore { return "\(Self.limit)+ cards" }
        return cards.count == 1 ? "1 card" : "\(cards.count) cards"
    }
}

#if os(iOS)
/// The Set, Rarity and Type menus of "…".
struct CatalogFilterMenus: View {
    @Environment(AppModel.self) private var model
    @Bindable var state: CatalogScreenState
    let sets: [SetRecord]

    var body: some View {
        FilterMenu(title: "Set", selection: $state.filter.groupID, choices: sets.map { ($0.groupID, $0.name) })
        FilterMenu(title: "Rarity", selection: $state.filter.rarity, choices: (model.facets(game: model.gameID)?.rarities ?? []).map { ($0, $0) })
        FilterMenu(title: "Type", selection: $state.filter.typeFacet, choices: (model.facets(game: model.gameID)?.types ?? []).map { ($0, $0) })
    }
}
#endif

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

extension DeckPage {
    /// What VoiceOver reads for a result: "Anger, 1 in the deck, own 2, $0.41". `owned` is nil while the counts are not known.
    nonisolated static func searchText(name: String, copies: Int, owned: Int?, price: ShownPrice?) -> String {
        [name, copies > 0 ? "\(copies) in the deck" : nil, owned.map { "own \($0)" }, price.map { CardFacts.priceText($0) } ?? "no price"]
            .compactMap { $0 }.joined(separator: ", ")
    }
}

extension CardSummary {
    /// The price beside the card's picture: the cheapest finish of the printing in it, never another printing's.
    func price(_ prices: PriceTable) -> ShownPrice? { prices.cheapest(game: cover.gameID, productIDs: [cover.productID]) }
}

/// What a search is run again for.
nonisolated struct SearchKey: Equatable {
    let text: String
    let filter: CardFilter
    let catalogVersion: Int
    let ygoIndexVersion: Int
}

/// "Clear" in a toolbar, right of the filter menus, only while a filter is on (the caller leaves it out otherwise, not
/// disabled): a plain text button as the system draws it, no icon, no accent.
struct ClearFiltersButton: View {
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button("Clear", action: action)
            .help("Clear filters")
            .accessibilityIdentifier(identifier)
    }
}

#if os(iOS)
/// A toolbar menu that holds a picker with "All" and the choices. Its label is the title, or the choice made.
struct FilterMenu<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value?
    let choices: [(value: Value, name: String)]

    var body: some View {
        Menu {
            FilterPicker(title: title, none: "All", selection: $selection, choices: choices)
        } label: {
            Text(choices.first { $0.value == selection }?.name ?? title)
        }
        .accessibilityIdentifier("filter-\(title.lowercased())")
    }
}
#endif

/// The items of a filter's menu: `none` for no filter, then the choices.
struct FilterPicker<Value: Hashable>: View {
    let title: String
    let none: String
    @Binding var selection: Value?
    let choices: [(value: Value, name: String)]

    var body: some View {
        Picker(title, selection: $selection) {
            Text(none).tag(Value?.none)
            ForEach(choices, id: \.value) { choice in
                Text(choice.name).tag(Value?.some(choice.value))
            }
        }
        .pickerStyle(.inline)
    }
}

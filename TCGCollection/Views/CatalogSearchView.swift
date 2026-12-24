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
/// <deck name>", and under every cell a `CountControl` with the deck's copies of the card over all its sections. A press on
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

    var body: some View {
        framed(content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { Theme.ground.ignoresSafeArea() })
            #if os(macOS)
            .navigationSubtitle(subtitle)
            .searchable(text: $state.text)
            .toolbar {
                ToolbarItemGroup {
                    filterMenus
                    if state.filtersOn > 0 {
                        ClearFiltersButton(identifier: "catalog-clear-filters") { state.clearFilters() }
                    }
                    if let confirmRebuild { CatalogMenu(confirmRebuild: confirmRebuild) }
                    InspectorToggle()
                }
            }
            #else
            // R3: no subtitle on the iPhone; the count is a line above the gallery.
            .listTotals(subtitle, identifier: "catalog-totals")
            // All cards: the search tab's field (`PhoneRootView`); a deck's search has its own.
            .modifier(DeckSearchField(text: $state.text, applies: deckID != nil))
            // A54: the Set / Rarity / Type menus in one "…" menu; "Clear" stays a button while a filter is on.
            .toolbar {
                if state.filtersOn > 0 {
                    ToolbarItem(placement: .topBarTrailing) {
                        ClearFiltersButton(identifier: "catalog-clear-filters") { state.clearFilters() }
                    }
                }
                if deckID != nil {
                    ToolbarItem(placement: .topBarTrailing) { DeckUndoButton() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    MoreMenu(identifier: "catalog-more") { filterMenus }
                }
            }
            #endif
            // A deck's search reads its cards' printings again when the Yu-Gi-Oh! index is replaced (final fix B7).
            .task(id: SearchKey(text: state.text, filter: state.filter, catalogVersion: model.catalogVersion,
                                ygoIndexVersion: deckID == nil ? 0 : model.ygoIndexVersion)) { await search() }
            // The set list is cheap; the rarity and type lists come from `model.facets` (a file, P4).
            .task(id: model.filtersVersion) { await loadSets() }
    }

    /// The Set, Rarity and Type menus: in the Mac's toolbar, in the iPhone's "…" menu.
    @ViewBuilder private var filterMenus: some View {
        FilterMenu(title: "Set", selection: $state.filter.groupID, choices: sets.map { ($0.groupID, $0.name) })
        FilterMenu(title: "Rarity", selection: $state.filter.rarity, choices: (model.facets(game: model.gameID)?.rarities ?? []).map { ($0, $0) })
        FilterMenu(title: "Type", selection: $state.filter.typeFacet, choices: (model.facets(game: model.gameID)?.types ?? []).map { ($0, $0) })
    }

    /// All cards: the game's name as the title, and the pages its cells open. A deck's search: "Add to <deck name>" and the
    /// identifier `deck-add-screen`; its cells open card pages through the deck's stack, which has their destination
    /// (`listScreen`).
    @ViewBuilder private func framed(_ view: some View) -> some View {
        if let deckID {
            view
                .navigationTitle("Add to \(model.library.deck(game: state.gameID, id: deckID)?.name ?? "deck")")
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("deck-add-screen")
        } else {
            view
                .navigationTitle(model.game.name)
        }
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
                            if let deckID {
                                DeckAddCell(gameID: state.gameID, deckID: deckID, card: card, printings: state.deckPrintings[card.id]) {
                                    cell(card)
                                }
                            } else {
                                cell(card)
                            }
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

    /// The card on its cover printing.
    private func selection(of card: CardSummary) -> CardSelection {
        CardSelection(id: card.id, product: card.cover, cardKey: card.id, name: card.name, finish: nil, offersPrintings: true)
    }

    /// A catalog cell: the card's cover printing with its price, and how many printings passed the filter.
    private func cellContent(_ card: CardSummary) -> CellContent {
        CellContent(product: card.cover, name: card.name, left: card.printings > 1 ? "\(card.printings) printings" : "",
                    price: card.price(model.prices))
    }

    private var subtitle: String {
        guard let cards = state.cards else { return "" }
        if state.hasMore { return "\(CatalogScreenState.limit)+ cards" }
        return cards.count == 1 ? "1 card" : "\(cards.count) cards"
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

/// A result cell of a deck's search (D10): the catalog's cell (`cell`), 8 pt, then a `CountControl` with the deck's copies of the card over all its sections. `+` adds one copy to
/// the card's default section (`DeckPage.addingOne`) and is off at 999 or more there (`DeckPage.searchCount`); `−` takes one
/// off that section first, then off the others in the format's order (`DeckPage.takingOne`). The card's kind comes from all
/// its printings (`printings`, the search's batched read; `AppModel.deckKind`), as on its card page. Both are off while the
/// printings are not read, the game cannot change, or the deck is gone.
private struct DeckAddCell<Cell: View>: View {
    let gameID: String
    let deckID: String
    let card: CardSummary
    /// Every printing of the card; nil until the search has read them.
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

#if os(iOS)
/// A deck's search keeps the field on its own page; All cards' field is the search tab's (`PhoneRootView`).
private struct DeckSearchField: ViewModifier {
    @Binding var text: String
    let applies: Bool

    func body(content: Content) -> some View {
        if applies {
            // Always there: the field is what this page is for.
            content.searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search cards to add")
        } else {
            content
        }
    }
}
#endif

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

#if os(macOS)
/// The Mac's Catalog menu: Refresh, Rebuild catalog…, Download Price History…. A symbol beside the card panel's: the two
/// share one field of the toolbar, and at 900 pt the search field keeps its room.
private struct CatalogMenu: View {
    @Binding var confirmRebuild: Bool
    @Environment(AppModel.self) private var model

    var body: some View {
        Menu {
            Button("Refresh") { Task { await model.refresh(rebuild: false) } }
            Button("Rebuild catalog…") { confirmRebuild = true }
            Button(MissingDays.menuTitle) { model.askBackfill() }
                .disabled(!model.canAskBackfill)
                .accessibilityIdentifier("catalog-download-history")
        } label: {
            ToolbarMenuLabel(title: "Catalog", symbol: "arrow.clockwise")
        }
        .menuIndicator(.hidden)
        .help("Catalog")
        // Not with a store in memory (`storeFailure`): a sync would do nothing there.
        .disabled(model.options.offline || model.status.isSyncing || model.storeFailure != nil)
        .accessibilityIdentifier("catalog-menu")
    }
}
#endif

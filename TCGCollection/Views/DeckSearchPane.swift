#if os(macOS)
import SwiftUI

/// The card search beside a deck, or over it. A press on a picture selects the card; the `+` on it adds one copy to the
/// card's default section (`DeckPage.addingOne`), and Return in the field the first result (`DeckSearchEntry`). The field
/// keeps the keys.
struct DeckSearchPane: View {
    let deckID: String
    let state: CatalogScreenState
    let entry: DeckSearchEntry
    /// The deck's, while the search covers it.
    let warnings: [String]
    /// The deck page's one selected card.
    @Binding var selected: CardSelection?
    @Environment(AppModel.self) private var model

    var body: some View {
        // Nothing here reads the text: a key redraws the field, not up to 300 cells.
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Theme.deckSearchPadding) {
                DeckFieldPlace()
                EscapeButton(help: "Close the Card Search (Esc)", label: "Close the card search") { model.deckSearch.hide() }
                    .accessibilityIdentifier("deck-search-close")
            }
            .padding([.horizontal, .top], Theme.margin)
            DeckSearchNote(entry: entry)
                .padding(.horizontal, Theme.margin)
            DeckSearchFilters(state: state, entry: entry)
                .padding(.horizontal, Theme.margin)
                .padding(.vertical, Theme.deckSearchPadding)
            if !warnings.isEmpty {
                DeckWarnings(warnings: warnings, margin: Theme.margin)
                    .padding(.bottom, Theme.deckSearchPadding)
            }
            DeckSearchResults(deckID: deckID, state: state, entry: entry, selected: $selected)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background { Theme.surface }
        .background { DeckSearchRunner(state: state) }
        .background { DeckReturnWatcher(deckID: deckID, state: state, entry: entry) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("deck-add-screen")
    }
}

/// Where the page's one field stands: in the tools, or in the open search (`DeckWorkspace` draws it there).
struct DeckFieldPlace: View {
    struct Key: PreferenceKey {
        static var defaultValue: Anchor<CGRect>? { nil }
        static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
    }

    var body: some View {
        Color.clear
            .frame(height: Theme.deckSearchFieldHeight)
            .anchorPreference(key: Key.self, value: .bounds) { $0 }
            .accessibilityHidden(true)
    }
}

/// Keeps `DeckSearchEntry.ready`: read here at every key, by the cells only when it changes.
private struct DeckReturnWatcher: View {
    let deckID: String
    let state: CatalogScreenState
    let entry: DeckSearchEntry
    @Environment(AppModel.self) private var model

    var body: some View {
        Color.clear
            .accessibilityHidden(true)
            .onChange(of: entry.next(state, deck: deckID, model: model), initial: true) { _, next in entry.ready = next }
            .onDisappear { entry.ready = nil }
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
    }
}

private struct DeckSearchResults: View {
    let deckID: String
    let state: CatalogScreenState
    let entry: DeckSearchEntry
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
                                           game: game, deck: deck, entry: entry, selected: $selected)
                        }
                    } else {
                        ForEach(0..<9, id: \.self) { _ in PlaceholderCell(fill: Theme.raised) }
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

/// "Add a card" in the tools, and the field of the open search: one view that moves, with one text.
struct DeckSearchField: View {
    let deckID: String
    @Bindable var state: CatalogScreenState
    let entry: DeckSearchEntry
    @Binding var selected: CardSelection?
    var typing: FocusState<Bool>.Binding
    @Environment(AppModel.self) private var model

    @State private var selection: TextSelection?

    private static let shape = RoundedRectangle(cornerRadius: Theme.pictureRadius)
    private static var isHeldKey: Bool { NSApp.currentEvent.map { $0.type == .keyDown && $0.isARepeat } ?? false }

    var body: some View {
        let setting = model.deckSearch, focused = typing.wrappedValue
        TextField("Add a card", text: $state.text, selection: $selection, prompt: Text("Add a card").foregroundStyle(Theme.faint))
            .textFieldStyle(.plain)
            .font(Theme.bodyFont)
            .foregroundStyle(Theme.text)
            .autocorrectionDisabled()
            .focused(typing)
            .onSubmit {
                // Enter held down must not select a card and add it in one press.
                if !Self.isHeldKey {
                    // The text of a search that lost its room: what Return does is seen.
                    if !state.text.isEmpty, !setting.isShown { setting.show() }
                    entry.enter(state, deck: deckID, model: model) { selected = $0 }
                }
                // Return ends a field's editing.
                typing.wrappedValue = true
            }
            // Without a text it is the workspace's (`closesOnEscape`), or ends the typing.
            .onExitCommand {
                // Held down after it cleared the text, Escape would take the keys and leave the search open.
                guard !Self.isHeldKey else { return }
                if state.text.isEmpty { typing.wrappedValue = false } else { state.text = "" }
            }
            .accessibilityIdentifier(setting.isShown ? "deck-search-field" : "deck-add-field")
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.field, in: Self.shape)
            .overlay {
                Self.shape.strokeBorder(focused ? Theme.accent : Theme.ruleStrong, lineWidth: focused ? 2 : 1).allowsHitTesting(false)
            }
            // The whole field takes a click.
            .contentShape(Self.shape)
            .onTapGesture { typing.wrappedValue = true }
            .onChange(of: state.text) { _, text in
                entry.typed(text)
                if !text.isEmpty, !setting.isShown { setting.show() }
            }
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

/// Why a Return added nothing.
private struct DeckSearchNote: View {
    let entry: DeckSearchEntry

    var body: some View {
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
            .padding(.top, 8)
        }
    }
}

/// "Set **Any**  Type **Any**  Rarity **Any**", and at the right what Return does; in a narrow pane under them, its line kept
/// free, so that the results never jump.
private struct DeckSearchFilters: View {
    @Bindable var state: CatalogScreenState
    let entry: DeckSearchEntry
    @Environment(AppModel.self) private var model
    @State private var sets: [SetRecord] = []

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                filters
                Spacer(minLength: 12)
                hint
            }
            VStack(alignment: .leading, spacing: 6) {
                filters
                hint
            }
        }
        .font(Theme.lineFont)
        .lineLimit(1)
        .task(id: model.filtersVersion) { sets = (try? await model.reader.sets(game: state.gameID)) ?? [] }
    }

    private var filters: some View {
        let facets = model.facets(game: state.gameID)
        return HStack(spacing: 14) {
            DeckSearchFilter(title: "Set", selection: $state.filter.groupID, choices: sets.map { ($0.groupID, $0.name) })
            DeckSearchFilter(title: "Type", selection: $state.filter.typeFacet, choices: (facets?.types ?? []).map { ($0, $0) })
            DeckSearchFilter(title: "Rarity", selection: $state.filter.rarity, choices: (facets?.rarities ?? []).map { ($0, $0) })
            if state.filtersOn > 0 {
                ClearFiltersButton(identifier: "catalog-clear-filters") { state.clearFilters() }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.muted)
                    .fixedSize()
            }
        }
    }

    private var hint: some View {
        Text("return adds the first")
            .foregroundStyle(Theme.muted)
            .fixedSize()
            .opacity(entry.ready == nil ? 0 : 1)
            .accessibilityHidden(entry.ready == nil)
            .accessibilityIdentifier("deck-search-hint")
    }
}

private struct DeckSearchFilter<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value?
    let choices: [(value: Value, name: String)]

    var body: some View {
        let value = choices.first { $0.value == selection }?.name ?? "Any"
        Menu {
            FilterPicker(title: title, none: "Any", selection: $selection, choices: choices)
        } label: {
            Text("\(Text("\(title) ").foregroundStyle(Theme.muted))\(Text(value).fontWeight(.semibold).foregroundStyle(Theme.text))")
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityValue(value)
        .accessibilityIdentifier("filter-\(title.lowercased())")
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
            // The first row's rings and hover.
            .padding(.top, 8)
    }
}

/// A result: the catalog's cell with "own n", the white `+` on its picture, the deck's copies as a dark badge, and the ring
/// while Return would add it.
private struct DeckSearchCell: View {
    let card: CardSummary
    /// Every printing of the card; nil until the search has read them.
    let printings: [ProductRecord]?
    let owned: Int
    let game: GameDefinition
    let deck: Deck?
    let entry: DeckSearchEntry
    @Binding var selected: CardSelection?
    @Environment(AppModel.self) private var model

    var body: some View {
        let library = model.library
        let adding = printings.map { DeckCardToAdd(cardKey: card.id, name: card.name, kind: model.deckKind(game: game, printings: $0)) }
        let count = deck.flatMap { deck in adding.map { DeckPage.searchCount(deck, $0, game: game) } }
        let copies = deck.map { DeckRules.copies($0, cardKey: card.id) } ?? 0
        let canChange = library.canChange(game: game.id) && count != nil
        let price = card.price(model.prices)
        SelectableCell(selection: card.selection, selected: $selected) {
            CardCell(content: CellContent(product: card.cover, name: card.name, left: library.canChange(game: game.id) ? "own \(owned)" : "",
                                          price: price),
                     selected: selected?.id == card.id, hoverFill: Theme.selectedRow)
        }
        .accessibilityLabel(DeckPage.searchText(name: card.name, copies: copies, owned: owned, price: price))
        .accessibilityIdentifier("card-cell-\(card.id)")
        .overlay { DeckReturnRing(cardKey: card.id, entry: entry) }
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
                            .foregroundStyle(Theme.text)
                            .padding(.horizontal, 6)
                            .frame(minWidth: Theme.deckSearchBadge, minHeight: Theme.deckSearchBadge)
                            .background(Theme.ground, in: RoundedRectangle(cornerRadius: Theme.deckLabelRadius))
                            .padding(5)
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

/// A view of its own: a change of the first result redraws the rings, not the cells.
private struct DeckReturnRing: View {
    let cardKey: String
    let entry: DeckSearchEntry

    var body: some View {
        if entry.ready == cardKey {
            RoundedRectangle(cornerRadius: Theme.pictureRadius + Theme.deckSearchGap / 2)
                .strokeBorder(Theme.accent, lineWidth: Theme.deckSearchRing)
                .padding(-Theme.deckSearchGap / 2)
                .allowsHitTesting(false)
        }
    }
}

/// The round `+` on a picture: white, seen on every card.
private struct AddButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.sectionFont)
            .foregroundStyle(isEnabled ? Theme.ground : Theme.faint)
            .frame(width: Theme.deckSearchButton, height: Theme.deckSearchButton)
            .background(!isEnabled ? Theme.surface : hovering ? Theme.body : Theme.text, in: Circle())
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Circle())
            .onHover { hovering = $0 }
    }
}
#endif

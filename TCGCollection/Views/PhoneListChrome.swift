#if os(iOS)
import SwiftUI

// What stands around each list on the iPhone: title, totals, search field and the "…" menu (A54, with the Mac's
// identifiers). `MacListChrome.swift` has a modifier of the same name and parameters for each. R3: no subtitle here, the bar
// has no room for it; the totals are a line above the content.

extension View {
    func collectionChrome(_ state: CollectionScreenState, phase: ListPhase, all: [CollectionEntry],
                          shown: [CollectionEntry]) -> some View {
        modifier(CollectionChrome(state: state, totals: state.totals(phase, all: all, shown: shown)))
    }

    func wantedChrome(_ state: WantedScreenState, phase: ListPhase, all: [WantedCard], shown: [WantedCard], pdfReady: Bool,
                      pdf: @escaping () -> PDFJob?, decide: @escaping () -> Void) -> some View {
        modifier(WantedChrome(state: state, totals: state.totals(phase, all: all, shown: shown),
                              pending: phase == .list ? all.filter(\.pending).count : 0, pdfReady: pdfReady, pdf: pdf, decide: decide))
    }

    func forSaleChrome(_ state: ForSaleScreenState, phase: ListPhase, all: [CollectionEntry], shown: [CollectionEntry],
                       pdfReady: Bool, pdf: @escaping () -> PDFJob?) -> some View {
        modifier(ForSaleChrome(state: state, totals: state.totals(phase, all: all, shown: shown), pdfReady: pdfReady, pdf: pdf))
    }

    /// `scope`: the one in effect (A27), not the one asked for. `all`: the sets of the scope without the search text.
    func setsChrome(_ state: SetsScreenState, phase: ListPhase, scope: SetScope, shown: Int, all: Int) -> some View {
        modifier(SetsChrome(state: state, scope: scope,
                            totals: phase == .list ? SetMaths.subtitle(shown: shown, of: all, searching: state.searching) : ""))
    }

    func setPageChrome(_ state: SetPageState, name: String, phase: ListPhase, numbers: SetNumbers) -> some View {
        modifier(SetPageChrome(state: state, name: name, totals: SetPage.subtitle(phase, numbers: numbers)))
    }

    /// `confirmRebuild` is the Mac's: here the catalog's actions are in Settings.
    func catalogChrome(_ state: CatalogScreenState, deckID: String?, sets: [SetRecord], confirmRebuild: Binding<Bool>?) -> some View {
        modifier(CatalogChrome(state: state, deckID: deckID, sets: sets))
    }
}

private struct CollectionChrome: ViewModifier {
    @Environment(AppModel.self) private var model
    @Bindable var state: CollectionScreenState
    let totals: String

    func body(content: Content) -> some View {
        content
            .navigationTitle("Collection")
            .listTotals(totals, identifier: "collection-totals")
            .searchable(text: $state.text)
            // "Clear" stays a button while a filter is on.
            .toolbar {
                if state.filtersOn > 0 {
                    ToolbarItem(placement: .topBarTrailing) {
                        ClearFiltersButton(identifier: "collection-clear-filters") { state.clearFilters() }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) { QuickAddButton() }
                ToolbarItem(placement: .topBarTrailing) {
                    MoreMenu(identifier: "collection-more") {
                        importButton
                        filterMenu
                        SortMenu(sort: $state.sort, identifier: "collection-sort")
                    }
                }
            }
    }

    private var importButton: some View {
        Button { model.chooseCSVFile() } label: {
            Label("Import CSV…", systemImage: "square.and.arrow.down")
        }
        .help("Import CSV…")
        .accessibilityIdentifier("collection-import")
    }

    private var filterMenu: some View {
        Menu {
            CollectionFilterItems(state: state, playset: model.game.playset)
        } label: {
            Text(state.filterTitle)
        }
        .menuIndicator(.hidden)
        .help(state.filterTitle)
        .accessibilityIdentifier("collection-filter")
    }
}

private struct WantedChrome: ViewModifier {
    @Environment(AppModel.self) private var model
    @Bindable var state: WantedScreenState
    let totals: String
    let pending: Int
    let pdfReady: Bool
    let pdf: () -> PDFJob?
    let decide: () -> Void

    func body(content: Content) -> some View {
        content
            .navigationTitle("Wanted")
            .listTotals(totals, identifier: "wanted-totals")
            .searchable(text: $state.text)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    MoreMenu(identifier: "wanted-more") {
                        // E7: only while a card is pending; the sheet's rows are the pending cards of this moment.
                        if pending > 0 {
                            Button("Decisions (\(pending))…", action: decide)
                                .disabled(!model.library.canChange(game: state.gameID))
                                .accessibilityIdentifier("wanted-decisions")
                        }
                        PDFButton(export: state.export, identifier: "wanted-pdf", enabled: pdfReady, job: pdf)
                        SortMenu(sort: $state.sort, identifier: "wanted-sort")
                    }
                }
            }
    }
}

private struct ForSaleChrome: ViewModifier {
    @Bindable var state: ForSaleScreenState
    let totals: String
    let pdfReady: Bool
    let pdf: () -> PDFJob?

    func body(content: Content) -> some View {
        content
            .navigationTitle("For Sale")
            .listTotals(totals, identifier: "for-sale-totals")
            .searchable(text: $state.text)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    MoreMenu(identifier: "for-sale-more") {
                        PDFButton(export: state.export, identifier: "for-sale-pdf", enabled: pdfReady, job: pdf)
                        SortMenu(sort: $state.sort, identifier: "for-sale-sort")
                    }
                }
            }
    }
}

private struct SetsChrome: ViewModifier {
    @Bindable var state: SetsScreenState
    let scope: SetScope
    let totals: String

    func body(content: Content) -> some View {
        content
            .navigationTitle("Sets")
            .listTotals(totals, identifier: "sets-totals")
            .searchable(text: $state.text)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    MoreMenu(identifier: "sets-more") {
                        Picker("Sets", selection: Binding(get: { scope }, set: { state.scope = $0 })) {
                            Text("My sets").tag(SetScope.mine)
                            Text("All sets").tag(SetScope.all)
                        }
                        .pickerStyle(.inline)
                        .accessibilityIdentifier("sets-scope")
                        Menu {
                            SetSortPicker(sort: $state.sort)
                        } label: {
                            Text("Sort")
                        }
                        .menuIndicator(.hidden)
                        .help("Sort")
                        .accessibilityIdentifier("sets-sort")
                    }
                }
            }
    }
}

private struct SetPageChrome: ViewModifier {
    @Bindable var state: SetPageState
    let name: String
    let totals: String

    func body(content: Content) -> some View {
        content
            .listTotals(totals, identifier: "set-totals")
            .setScreen()
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $state.text)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    MoreMenu(identifier: "set-more") {
                        Picker("Show", selection: $state.filter) {
                            Text("All").tag(SetFilter.all)
                            Text("Missing").tag(SetFilter.missing)
                            Text("Owned").tag(SetFilter.owned)
                        }
                        .pickerStyle(.inline)
                        .accessibilityIdentifier("set-filter")
                    }
                }
            }
    }
}

private struct CatalogChrome: ViewModifier {
    @Environment(AppModel.self) private var model
    @Bindable var state: CatalogScreenState
    let deckID: String?
    let sets: [SetRecord]

    func body(content: Content) -> some View {
        framed(content)
            // R3: no subtitle on the iPhone; the count is a line above the gallery.
            .listTotals(state.subtitle, identifier: "catalog-totals")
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
                    MoreMenu(identifier: "catalog-more") { CatalogFilterMenus(state: state, sets: sets) }
                }
            }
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
}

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

extension View {
    /// A50: the Collection tab's one control row, the switch "Collection / For Sale" and the Collection's view, above the screen's content.
    func collectionSwitch() -> some View {
        safeAreaInset(edge: .top, spacing: 0) { CollectionSwitch() }
            // The switch and the tab say it already, and beside the game menu and three buttons the title was cut.
            .toolbar(removing: .title)
    }
}

/// A50: For Sale is inside the Collection tab, behind one segmented switch bound to the model's screen. Each side keeps
/// its own stack (`PhoneRootView.stacks`), so each keeps its pages.
private struct CollectionSwitch: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: Theme.deckRowGap) {
            screens
            if model.screen != .forSale { CollectionViewSwitch() }
        }
        .frame(minHeight: CountControl.height)
        .padding(.horizontal, Theme.margin)
        .padding(.vertical, Theme.lineGap)
        .background(Theme.ground)
    }

    private var screens: some View {
        Picker("Collection or For Sale", selection: Binding(get: { model.screen == .forSale ? Screen.forSale : .collection },
                                                            set: { model.screen = $0 })) {
            Text("Collection").tag(Screen.collection)
            Text("For Sale").tag(Screen.forSale)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        // Not the accent, as the other segmented controls.
        .tint(Theme.faint)
        .accessibilityIdentifier("collection-switch")
    }
}

/// A button to the Collection's other view, in the row of "Collection / For Sale" (the bar is full).
private struct CollectionViewSwitch: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let isList = model.collectionViewMode == .rows
        Button {
            model.collectionViewMode = isList ? .gallery : .rows
        } label: {
            Label(isList ? "Show as gallery" : "Show as list", systemImage: isList ? "square.grid.2x2" : "list.bullet")
                .labelStyle(.iconOnly)
                .foregroundStyle(Theme.text)
                .frame(width: CountControl.height, height: CountControl.height)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("collection-view")
    }
}

/// The Collection's main button.
private struct QuickAddButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button { model.openQuickAdd() } label: {
            Label("Quick Add", systemImage: "plus")
                .fontWeight(.semibold)
                .foregroundStyle(Theme.ground)
        }
        .buttonStyle(.glassProminent)
        .tint(Theme.text)
        .help("Quick Add")
        .accessibilityIdentifier("quick-add-open")
    }
}

extension View {
    /// R3: a list root's totals on the iPhone, in place of the Mac's subtitle: one muted line at the top of the content
    /// (under the Collection tab's switch, whose inset is outside this one), two lines at most, never cut. Nothing while
    /// `text` is empty.
    func listTotals(_ text: String, identifier: String) -> some View {
        safeAreaInset(edge: .top, spacing: 0) {
            if !text.isEmpty {
                Text(text)
                    .font(Theme.lineFont)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Theme.margin)
                    .padding(.vertical, Theme.lineGap)
                    .background(Theme.ground)
                    .accessibilityIdentifier(identifier)
            }
        }
    }
}

/// A list screen's "…" menu on the iPhone (A54): the items the screen has in its Mac toolbar, each with its Mac identifier.
struct MoreMenu<Items: View>: View {
    let identifier: String
    @ViewBuilder let items: Items

    var body: some View {
        Menu {
            items
        } label: {
            Label("More", systemImage: "ellipsis.circle")
        }
        .accessibilityIdentifier(identifier)
    }
}

/// The Sort menu of the Collection, Wanted and For Sale.
private struct SortMenu: View {
    @Binding var sort: CollectionSort
    let identifier: String

    var body: some View {
        Menu {
            SortPicker(sort: $sort)
        } label: {
            Text("Sort")
        }
        .menuIndicator(.hidden)
        .help("Sort")
        .accessibilityIdentifier(identifier)
    }
}
#endif

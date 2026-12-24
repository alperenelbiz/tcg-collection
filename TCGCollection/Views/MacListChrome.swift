#if os(macOS)
import SwiftUI

// What stands around each list on the Mac: title, subtitle, search field and toolbar. `PhoneListChrome.swift` has a modifier
// of the same name and parameters for each.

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

    /// `deckID` is the iPhone's: the Mac searches for a deck's cards in `DeckSearchPane`.
    func catalogChrome(_ state: CatalogScreenState, deckID: String?, sets: [SetRecord], confirmRebuild: Binding<Bool>?) -> some View {
        modifier(CatalogChrome(state: state, sets: sets, confirmRebuild: confirmRebuild))
    }
}

private struct CollectionChrome: ViewModifier {
    @Environment(AppModel.self) private var model
    @Bindable var state: CollectionScreenState
    let totals: String

    func body(content: Content) -> some View {
        content
            .navigationTitle("Collection")
            .navigationSubtitle(totals)
            .searchable(text: $state.text)
            .toolbar {
                ToolbarItemGroup {
                    // What has no room (a search with a filter on, at 900 pt) goes into the overflow from the end: "Clear"
                    // stands before what is used less.
                    CollectionViewSwitch()
                    filterMenu
                    if state.filtersOn > 0 {
                        ClearFiltersButton(identifier: "collection-clear-filters") { state.clearFilters() }
                    }
                    // The table sorts by its headings.
                    if model.collectionViewMode != .rows { SortMenu(sort: $state.sort, identifier: "collection-sort") }
                    importButton
                    QuickAddButton()
                    InspectorToggle()
                }
            }
    }

    /// "Import CSV…" as an icon (its name is the help text and the accessibility label), so the toolbar keeps room for
    /// the two menus and the search field.
    private var importButton: some View {
        Button { model.chooseCSVFile() } label: {
            Label("Import CSV…", systemImage: "square.and.arrow.down")
        }
        .help("Import CSV…")
        .accessibilityIdentifier("collection-import")
    }

    /// One menu for the four filters, each a submenu: five menus and a search field do not fit the toolbar.
    private var filterMenu: some View {
        Menu {
            CollectionFilterItems(state: state, playset: model.game.playset)
        } label: {
            ToolbarMenuLabel(title: state.filterTitle, symbol: state.filtersOn == 0 ? "line.3.horizontal.decrease"
                                                                                   : "line.3.horizontal.decrease.circle.fill")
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
            .navigationSubtitle(totals)
            .searchable(text: $state.text)
            .toolbar {
                ToolbarItemGroup {
                    // E7: only while a card is pending; the sheet's rows are the pending cards of this moment.
                    if pending > 0 {
                        Button("Decisions (\(pending))…", action: decide)
                            .disabled(!model.library.canChange(game: state.gameID))
                            .accessibilityIdentifier("wanted-decisions")
                    }
                    PDFButton(export: state.export, identifier: "wanted-pdf", enabled: pdfReady, job: pdf)
                    SortMenu(sort: $state.sort, identifier: "wanted-sort")
                    InspectorToggle()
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
            .navigationSubtitle(totals)
            .searchable(text: $state.text)
            .toolbar {
                ToolbarItemGroup {
                    PDFButton(export: state.export, identifier: "for-sale-pdf", enabled: pdfReady, job: pdf)
                    SortMenu(sort: $state.sort, identifier: "for-sale-sort")
                    InspectorToggle()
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
            .navigationSubtitle(totals)
            .searchable(text: $state.text)
            .toolbar {
                ToolbarItemGroup {
                    Picker("Sets", selection: Binding(get: { scope }, set: { state.scope = $0 })) {
                        Text("My sets").tag(SetScope.mine)
                        Text("All sets").tag(SetScope.all)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    // Not the accent, as the sharing sheet's choice.
                    .tint(Theme.faint)
                    .fixedSize()
                    .accessibilityIdentifier("sets-scope")
                    Menu {
                        SetSortPicker(sort: $state.sort)
                    } label: {
                        ToolbarMenuLabel(title: "Sort", symbol: "arrow.up.arrow.down")
                    }
                    .menuIndicator(.hidden)
                    .help("Sort")
                    .accessibilityIdentifier("sets-sort")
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
            .setScreen()
            .navigationTitle(name)
            .navigationSubtitle(totals)
            .searchable(text: $state.text)
            .toolbar {
                ToolbarItemGroup {
                    Picker("Show", selection: $state.filter) {
                        Text("All").tag(SetFilter.all)
                        Text("Missing").tag(SetFilter.missing)
                        Text("Owned").tag(SetFilter.owned)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    // Not the accent, as the Sets list's scope.
                    .tint(Theme.faint)
                    .fixedSize()
                    .accessibilityIdentifier("set-filter")
                    InspectorToggle()
                }
            }
    }
}

/// The Collection's two views side by side.
private struct CollectionViewSwitch: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Picker("View", selection: Bindable(model).collectionViewMode) {
            Label("Gallery", systemImage: "square.grid.2x2")
                .help("Gallery")
                .accessibilityIdentifier("collection-view-gallery")
                .tag(CollectionViewMode.gallery)
            Label("Table", systemImage: "list.bullet")
                .help("Table")
                .accessibilityIdentifier("collection-view-table")
                .tag(CollectionViewMode.rows)
        }
        .pickerStyle(.segmented)
        .labelStyle(.iconOnly)
        .tint(Theme.faint)
        .accessibilityIdentifier("collection-view")
    }
}

private struct CatalogChrome: ViewModifier {
    @Environment(AppModel.self) private var model
    @Bindable var state: CatalogScreenState
    let sets: [SetRecord]
    let confirmRebuild: Binding<Bool>?

    func body(content: Content) -> some View {
        content
            .navigationTitle(model.game.name)
            .navigationSubtitle(state.subtitle)
            .searchable(text: $state.text)
            .toolbar {
                ToolbarItemGroup {
                    CatalogFilterMenus(state: state, sets: sets)
                    if state.filtersOn > 0 {
                        ClearFiltersButton(identifier: "catalog-clear-filters") { state.clearFilters() }
                    }
                    if let confirmRebuild { CatalogMenu(confirmRebuild: confirmRebuild) }
                    InspectorToggle()
                }
            }
    }
}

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

/// The Collection's main button.
private struct QuickAddButton: View {
    @Environment(AppModel.self) private var model
    /// In a window without the focus the system takes the accent away: a dark symbol could not be seen.
    @Environment(\.appearsActive) private var isActive

    var body: some View {
        Button { model.openQuickAdd() } label: {
            Label("Quick Add", systemImage: "plus")
                .fontWeight(.semibold)
                .foregroundStyle(isActive ? Theme.ground : Theme.text)
        }
        .buttonStyle(.glassProminent)
        .tint(Theme.text)
        .help("Quick Add")
        .accessibilityIdentifier("quick-add-open")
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
            ToolbarMenuLabel(title: "Sort", symbol: "arrow.up.arrow.down")
        }
        .menuIndicator(.hidden)
        .help("Sort")
        .accessibilityIdentifier(identifier)
    }
}

/// The label of a menu that stands in the toolbar as a symbol.
private struct ToolbarMenuLabel: View {
    let title: String
    let symbol: String

    var body: some View {
        Label(title, systemImage: symbol)
    }
}
#endif

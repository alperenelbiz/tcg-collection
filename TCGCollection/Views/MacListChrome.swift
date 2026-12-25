#if os(macOS)
import SwiftUI

// What stands around each list on the Mac: the Collection's header and tools; the other lists' title, subtitle, search field
// and toolbar. `PhoneListChrome.swift` has a modifier
// of the same name and parameters for each.

extension View {
    func collectionChrome(_ state: CollectionScreenState, phase: ListPhase, all: [CollectionEntry],
                          shown: [CollectionEntry]) -> some View {
        modifier(CollectionChrome(state: state, facts: phase == .list ? ListFacts.collection(shown, found: state.filtersOn > 0 || state.searching) : [],
                                  totals: state.totals(phase, all: all, shown: shown)))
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
    let facts: [ListFact]
    let totals: String

    func body(content: Content) -> some View {
        // The table sorts by its headings.
        let sorts = model.collectionViewMode != .rows
        content
            .listTools(ListField(text: $state.text, prompt: "Find in the collection", identifier: "collection-field"),
                       isOnShow: model.showsRoot(.collection) || state.path.isEmpty, moreID: "collection-more") { room in
                filter(room)
                if state.filtersOn > 0 {
                    ToolButton(title: "Clear", help: "Clear filters", id: "collection-clear-filters") { state.clearFilters() }
                }
                if room != .least {
                    ToolMenu(name: "View", value: model.collectionViewMode.title, showsName: room == .words, id: "collection-view") {
                        CollectionViewItems(model: model)
                    }
                    if sorts {
                        ToolMenu(name: "Sort", value: state.sort.title, showsName: room == .words, id: "collection-sort") {
                            SortPicker(sort: $state.sort)
                        }
                    }
                }
            } more: { room in
                Button("Quick Add") { model.openQuickAdd() }
                    .accessibilityIdentifier("quick-add-open")
                Button("Import CSV…") { model.chooseCSVFile() }
                    .accessibilityIdentifier("collection-import")
                if room == .least {
                    Divider()
                    Menu("View") { CollectionViewItems(model: model) }
                        .accessibilityIdentifier("collection-view")
                    if sorts {
                        Menu("Sort") { SortPicker(sort: $state.sort) }
                            .accessibilityIdentifier("collection-sort")
                    }
                }
            }
            .listPage(ListHeader(name: "Collection", facts: facts))
            // The window's title: Mission Control, the Window menu.
            .navigationTitle("Collection")
            .navigationSubtitle(totals)
    }

    /// One menu for the four filters, each a submenu. Without its grey name "None" would say nothing.
    private func filter(_ room: ListToolsRoom) -> some View {
        let on = state.filtersOn
        return ToolMenu(name: "Filter", value: on > 0 ? "\(on)" : room == .words ? "None" : "Filter", showsName: on > 0 || room == .words,
                        spoken: on > 0 ? "\(on)" : "None", id: "collection-filter") {
            CollectionFilterItems(state: state, playset: model.game.playset)
        }
    }
}

private extension CollectionViewMode {
    var title: String { self == .gallery ? "Gallery" : "Table" }
}

private struct CollectionViewItems: View {
    let model: AppModel

    var body: some View {
        ForEach(CollectionViewMode.allCases, id: \.self) { mode in
            Toggle(mode.title, isOn: Binding(get: { model.collectionViewMode == mode }, set: { if $0 { model.collectionViewMode = mode } }))
                .accessibilityIdentifier("collection-view-\(mode == .gallery ? "gallery" : "table")")
        }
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

/// The Sort menu of Wanted and For Sale.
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

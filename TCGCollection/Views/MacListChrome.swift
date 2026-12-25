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
        modifier(SetsChrome(state: state, scope: scope, facts: phase == .list ? ListFacts.sets(shown, found: state.searching) : [],
                            totals: phase == .list ? SetMaths.subtitle(shown: shown, of: all, searching: state.searching) : ""))
    }

    func setPageChrome(_ state: SetPageState, name: String, phase: ListPhase, numbers: SetNumbers) -> some View {
        modifier(SetPageChrome(state: state, name: name, facts: phase == .list ? ListFacts.set(numbers) : [],
                               totals: SetPage.subtitle(phase, numbers: numbers)))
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
                        id: "collection-filter") {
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
    @Environment(AppModel.self) private var model
    @Bindable var state: SetsScreenState
    let scope: SetScope
    let facts: [ListFact]
    let totals: String

    func body(content: Content) -> some View {
        content
            .listTools(ListField(text: $state.text, prompt: "Find a set", identifier: "sets-field"),
                       isOnShow: model.showsRoot(.sets) || state.path.isEmpty, moreID: "sets-more", hasMore: false, hasPanel: false) { room in
                ToolMenu(name: "Show", value: scope.title, showsName: room == .words, id: "sets-scope") {
                    ForEach([SetScope.mine, .all], id: \.self) { choice in
                        Toggle(choice.title, isOn: Binding(get: { scope == choice }, set: { if $0 { state.scope = choice } }))
                            .accessibilityIdentifier("sets-scope-\(choice.rawValue)")
                    }
                }
                if room != .least {
                    ToolMenu(name: "Sort", value: state.sort.title, showsName: room == .words, id: "sets-sort") {
                        SetSortPicker(sort: $state.sort)
                    }
                }
            } more: { _ in
                Menu("Sort") { SetSortPicker(sort: $state.sort) }
                    .accessibilityIdentifier("sets-sort")
            }
            .listPage(ListHeader(name: "Sets", facts: facts))
            .navigationTitle("Sets")
            .navigationSubtitle(totals)
    }
}

private extension SetScope {
    var title: String { self == .mine ? "My sets" : "All sets" }
}

private struct SetPageChrome: ViewModifier {
    @Environment(\.isTopPage) private var isTopPage
    @Bindable var state: SetPageState
    let name: String
    let facts: [ListFact]
    let totals: String

    func body(content: Content) -> some View {
        content
            // Under the header and the tools; the iPhone's stand over the page (`SetsView`).
            .safeAreaInset(edge: .top, spacing: 0) { LibraryLines(inSidebar: false) }
            .setScreen()
            .listTools(ListField(text: $state.text, prompt: "Find in this set", identifier: "set-field"),
                       isOnShow: isTopPage, moreID: "set-more", hasMore: false) { room in
                if room != .least {
                    ToolMenu(name: "Show", value: state.filter.title, showsName: true, id: "set-filter") { SetFilterItems(state: state) }
                }
            } more: { _ in
                Menu("Show") { SetFilterItems(state: state) }
                    .accessibilityIdentifier("set-filter")
            }
            .listPage(ListHeader(name: name, facts: facts, showsMissing: state.filter == .missing,
                                 onMissing: { state.filter = state.filter == .missing ? .all : .missing }, isPushed: true))
            .navigationTitle(name)
            .navigationSubtitle(totals)
    }
}

extension EnvironmentValues {
    /// False while another page lies over this one (a card's over a set's).
    @Entry var isTopPage = true
}

private extension SetFilter {
    var title: String { rawValue.capitalized }
}

private struct SetFilterItems: View {
    let state: SetPageState

    var body: some View {
        ForEach(SetFilter.allCases, id: \.self) { filter in
            Toggle(filter.title, isOn: Binding(get: { state.filter == filter }, set: { if $0 { state.filter = filter } }))
                .accessibilityIdentifier("set-filter-\(filter.rawValue)")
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

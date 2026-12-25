#if os(macOS)
import SwiftUI

// What stands around each list on the Mac: its header and tools. `PhoneListChrome.swift` has a modifier of the same name and
// parameters for each.

extension View {
    func collectionChrome(_ state: CollectionScreenState, phase: ListPhase, all: [CollectionEntry],
                          shown: [CollectionEntry]) -> some View {
        modifier(CollectionChrome(state: state, facts: phase == .list ? ListFacts.collection(shown, found: state.filtersOn > 0 || state.searching) : [],
                                  totals: state.totals(phase, all: all, shown: shown)))
    }

    func wantedChrome(_ state: WantedScreenState, phase: ListPhase, all: [WantedCard], shown: [WantedCard], pdfReady: Bool,
                      pdf: @escaping () -> PDFJob?, decide: @escaping () -> Void) -> some View {
        modifier(WantedChrome(state: state, facts: state.pickedFacts(in: all) ?? (phase == .list ? ListFacts.wanted(shown, found: state.searching) : []),
                              totals: state.totals(phase, all: all, shown: shown),
                              pending: phase == .list ? all.filter(\.pending).count : 0, pdfReady: pdfReady, pdf: pdf, decide: decide))
    }

    func forSaleChrome(_ state: ForSaleScreenState, phase: ListPhase, all: [CollectionEntry], shown: [CollectionEntry],
                       pdfReady: Bool, pdf: @escaping () -> PDFJob?) -> some View {
        modifier(ForSaleChrome(state: state, facts: state.pickedFacts(in: all) ?? (phase == .list ? ListFacts.sale(shown, found: state.searching) : []),
                               totals: state.totals(phase, all: all, shown: shown), pdfReady: pdfReady, pdf: pdf))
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
    let facts: [ListFact]
    let totals: String
    let pending: Int
    let pdfReady: Bool
    let pdf: () -> PDFJob?
    let decide: () -> Void

    func body(content: Content) -> some View {
        content
            .listTools(ListField(text: $state.text, prompt: "Find in Wanted", identifier: "wanted-field"),
                       isOnShow: model.showsRoot(.wanted) || state.path.isEmpty, moreID: "wanted-more") { room in
                PDFProgressButton(export: state.export, room: room, identifier: "wanted-pdf")
                SortTool(sort: $state.sort, room: room, identifier: "wanted-sort")
            } more: { room in
                // E7: only while a card is pending; the sheet's rows are the pending cards of this moment.
                if pending > 0 {
                    Button("Decisions (\(pending))…", action: decide)
                        .disabled(!model.library.canChange(game: state.gameID))
                        .accessibilityIdentifier("wanted-decisions")
                }
                PDFMenuItem(export: state.export, identifier: "wanted-pdf", enabled: pdfReady, job: pdf)
                PickForImageButton(state: state, identifier: "wanted-image", enabled: !facts.isEmpty)
                SortItems(sort: $state.sort, room: room, identifier: "wanted-sort")
            }
            .listPage(ListHeader(name: "Wanted", facts: facts))
            .navigationTitle("Wanted")
            .navigationSubtitle(totals)
    }
}

private struct ForSaleChrome: ViewModifier {
    @Environment(AppModel.self) private var model
    @Bindable var state: ForSaleScreenState
    let facts: [ListFact]
    let totals: String
    let pdfReady: Bool
    let pdf: () -> PDFJob?

    func body(content: Content) -> some View {
        content
            .listTools(ListField(text: $state.text, prompt: "Find in For Sale", identifier: "for-sale-field"),
                       isOnShow: model.showsRoot(.forSale) || state.path.isEmpty, moreID: "for-sale-more") { room in
                PDFProgressButton(export: state.export, room: room, identifier: "for-sale-pdf")
                SortTool(sort: $state.sort, room: room, identifier: "for-sale-sort")
            } more: { room in
                PDFMenuItem(export: state.export, identifier: "for-sale-pdf", enabled: pdfReady, job: pdf)
                PickForImageButton(state: state, identifier: "for-sale-image", enabled: !facts.isEmpty)
                SortItems(sort: $state.sort, room: room, identifier: "for-sale-sort")
            }
            .listPage(ListHeader(name: "For Sale", facts: facts))
            .navigationTitle("For Sale")
            .navigationSubtitle(totals)
    }
}

/// "Sort **Name**" in the tools; in the narrowest room it stands in "…" (`SortItems`).
private struct SortTool: View {
    @Binding var sort: CollectionSort
    let room: ListToolsRoom
    let identifier: String

    var body: some View {
        if room != .least {
            ToolMenu(name: "Sort", value: sort.title, showsName: room == .words, id: identifier) { SortPicker(sort: $sort) }
        }
    }
}

private struct SortItems: View {
    @Binding var sort: CollectionSort
    let room: ListToolsRoom
    let identifier: String

    var body: some View {
        if room == .least {
            Divider()
            Menu("Sort") { SortPicker(sort: $sort) }
                .accessibilityIdentifier(identifier)
        }
    }
}

/// "Export PDF…" in "…", until one is being made: then `PDFProgressButton` has its place in the tools.
private struct PDFMenuItem: View {
    let export: PDFExport
    let identifier: String
    let enabled: Bool
    let job: () -> PDFJob?
    @Environment(AppModel.self) private var model

    var body: some View {
        if export.progress == nil {
            Button("Export PDF…") {
                if let job = job() { export.start(job, pictures: model.pictures) { model.pdfEnded($0) } }
            }
            .disabled(!enabled)
            .accessibilityIdentifier(identifier)
        }
    }
}

/// "Making PDF… 12 / 40": a press cancels it.
private struct PDFProgressButton: View {
    let export: PDFExport
    let room: ListToolsRoom
    let identifier: String

    var body: some View {
        if let progress = export.progress {
            ToolButton(title: room == .least ? "PDF \(progress.done) / \(progress.total)" : progress.label, help: "Cancel the PDF",
                       spoken: progress.label, id: identifier) { export.cancel() }
                .monospacedDigit()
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
        // Not with a store in memory (`storeFailure`): a sync would do nothing there.
        let isOff = model.options.offline || model.status.isSyncing || model.storeFailure != nil
        content
            .listTools(ListField(text: $state.text, prompt: "Find a card", identifier: "catalog-field"),
                       isOnShow: model.showsRoot(.allCards) || state.path.isEmpty, moreID: "catalog-menu", isMoreOff: isOff) { room in
                if room == .least {
                    ToolMenu(name: "Filter", value: state.filtersOn > 0 ? "\(state.filtersOn)" : "Filter", showsName: state.filtersOn > 0,
                             spoken: state.filtersOn > 0 ? "\(state.filtersOn)" : "None", id: "catalog-filter") { filterMenus }
                } else {
                    filter("Set", $state.filter.groupID, sets.map { ($0.groupID, $0.name) }, room)
                    filter("Type", $state.filter.typeFacet, facets(\.types), room)
                    filter("Rarity", $state.filter.rarity, facets(\.rarities), room)
                }
                if state.filtersOn > 0 {
                    ToolButton(title: "Clear", help: "Clear filters", id: "catalog-clear-filters") { state.clearFilters() }
                }
            } more: { _ in
                Button("Refresh") { Task { await model.refresh(rebuild: false) } }
                if let confirmRebuild { Button("Rebuild catalog…") { confirmRebuild.wrappedValue = true } }
                Button(MissingDays.menuTitle) { model.askBackfill() }
                    .disabled(!model.canAskBackfill)
                    .accessibilityIdentifier("catalog-download-history")
            }
            .listPage(ListHeader(name: "All cards", facts: ListFacts.catalog(state.cards?.count ?? 0, hasMore: state.hasMore, found: state.isSearching)))
            // The window's title has the game: with the sidebar hidden nothing else says it.
            .navigationTitle(model.game.name)
            .navigationSubtitle(state.subtitle)
    }

    private func facets(_ list: KeyPath<FacetLists, [String]>) -> [(value: String, name: String)] {
        (model.facets(game: state.gameID)?[keyPath: list] ?? []).map { ($0, $0) }
    }

    /// "Set **Any**". In a narrow page a choice stands without its grey name; "Any" alone would say nothing.
    private func filter<Value: Hashable>(_ title: String, _ selection: Binding<Value?>, _ choices: [(value: Value, name: String)],
                                         _ room: ListToolsRoom) -> some View {
        let choice = choices.first { $0.value == selection.wrappedValue }?.name
        return ToolMenu(name: title, value: choice.map(ToolText.short) ?? (room == .words ? "Any" : title), showsName: room == .words,
                        spoken: choice ?? "Any", id: "filter-\(title.lowercased())") {
            FilterPicker(title: title, none: "Any", selection: selection, choices: choices)
        }
    }

    @ViewBuilder private var filterMenus: some View {
        submenu("Set", $state.filter.groupID, sets.map { ($0.groupID, $0.name) })
        submenu("Type", $state.filter.typeFacet, facets(\.types))
        submenu("Rarity", $state.filter.rarity, facets(\.rarities))
    }

    private func submenu<Value: Hashable>(_ title: String, _ selection: Binding<Value?>, _ choices: [(value: Value, name: String)]) -> some View {
        Menu(title) { FilterPicker(title: title, none: "Any", selection: selection, choices: choices) }
            .accessibilityIdentifier("filter-\(title.lowercased())")
    }
}
#endif

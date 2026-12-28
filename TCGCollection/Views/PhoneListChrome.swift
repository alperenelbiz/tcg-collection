#if os(iOS)
import SwiftUI

// What stands around each list on the iPhone: title, facts and tools in the page (`phoneListHeader`), search field, and a "…"
// menu for what is not a choice of the list. `MacListChrome.swift` has a modifier of the same name and parameters for each.

extension View {
    func collectionChrome(_ state: CollectionScreenState, phase: ListPhase, all: [CollectionEntry],
                          shown: [CollectionEntry]) -> some View {
        modifier(CollectionChrome(state: state, facts: phase == .list
                                  ? ListFacts.collection(shown, found: state.filtersOn > 0 || state.searching) : []))
    }

    func wantedChrome(_ state: WantedScreenState, phase: ListPhase, all: [WantedCard], shown: [WantedCard], pdfReady: Bool,
                      pdf: @escaping () -> PDFJob?, decide: @escaping () -> Void) -> some View {
        modifier(WantedChrome(state: state, shown: shown, facts: state.pickedFacts(in: all) ?? (phase == .list ? ListFacts.wanted(shown, found: state.searching) : []),
                              pending: phase == .list ? all.filter(\.pending).count : 0, pdfReady: pdfReady, pdf: pdf, decide: decide))
    }

    func forSaleChrome(_ state: ForSaleScreenState, phase: ListPhase, all: [CollectionEntry], shown: [CollectionEntry],
                       pdfReady: Bool, pdf: @escaping () -> PDFJob?) -> some View {
        modifier(ForSaleChrome(state: state, shown: shown, facts: state.pickedFacts(in: all) ?? (phase == .list ? ListFacts.sale(shown, found: state.searching) : []),
                               pdfReady: pdfReady, pdf: pdf))
    }

    /// `scope`: the one in effect (A27), not the one asked for.
    func setsChrome(_ state: SetsScreenState, phase: ListPhase, scope: SetScope, shown: Int, all: Int) -> some View {
        modifier(SetsChrome(state: state, scope: scope, facts: phase == .list ? ListFacts.sets(shown, found: state.searching) : []))
    }

    func setPageChrome(_ state: SetPageState, name: String, phase: ListPhase, numbers: SetNumbers) -> some View {
        modifier(SetPageChrome(state: state, name: name, facts: phase == .list ? ListFacts.set(numbers) : []))
    }

    /// `confirmRebuild` is the Mac's: here the catalog's actions are in the profile.
    func catalogChrome(_ state: CatalogScreenState, deckID: String?, sets: [SetRecord], confirmRebuild: Binding<Bool>?) -> some View {
        modifier(CatalogChrome(state: state, deckID: deckID, sets: sets))
    }
}

private struct CollectionChrome: ViewModifier {
    @Environment(AppModel.self) private var model
    @Bindable var state: CollectionScreenState
    let facts: [ListFact]

    func body(content: Content) -> some View {
        content
            .navigationTitle("Collection")
            // The words in the page say it already.
            .toolbar(removing: .title)
            .phoneListHeader(facts: facts, identifier: "collection-totals", isInCollectionTab: true) {
                PhoneToolMenu(name: "Filter", value: state.filtersOn == 0 ? "None" : "\(state.filtersOn)", id: "collection-filter") {
                    CollectionFilterItems(state: state, playset: model.game.playset)
                }
                if state.filtersOn > 0 {
                    PhoneClearButton(identifier: "collection-clear-filters") { state.clearFilters() }
                }
                PhoneToolMenu(name: "View", value: model.collectionViewMode.phoneTitle, id: "collection-view") {
                    ForEach(CollectionViewMode.allCases, id: \.self) { mode in
                        Toggle(mode.phoneTitle, isOn: Binding(get: { model.collectionViewMode == mode },
                                                              set: { if $0 { model.collectionViewMode = mode } }))
                            .accessibilityIdentifier("collection-view-\(mode == .gallery ? "gallery" : "table")")
                    }
                }
                SortTool(sort: $state.sort, identifier: "collection-sort")
            }
            .searchable(text: $state.text)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { QuickAddButton() }
                ToolbarItem(placement: .topBarTrailing) {
                    MoreMenu(identifier: "collection-more") {
                        Button { model.chooseCSVFile() } label: {
                            Label("Import CSV…", systemImage: "square.and.arrow.down")
                        }
                        .accessibilityIdentifier("collection-import")
                    }
                }
            }
    }
}

private struct WantedChrome: ViewModifier {
    @Environment(AppModel.self) private var model
    @Bindable var state: WantedScreenState
    let shown: [WantedCard]
    let facts: [ListFact]
    let pending: Int
    let pdfReady: Bool
    let pdf: () -> PDFJob?
    let decide: () -> Void

    func body(content: Content) -> some View {
        content
            .navigationTitle("Wanted")
            .phoneListHeader(facts: facts, identifier: "wanted-totals") {
                SortTool(sort: $state.sort, identifier: "wanted-sort")
            }
            .searchable(text: $state.text)
            .pickingToolbar(state, shown: shown) {
                ToolbarItem(placement: .topBarTrailing) { UndoButton() }
                ToolbarItem(placement: .topBarTrailing) {
                    MoreMenu(identifier: "wanted-more") {
                        // E7: only while a card is pending; the sheet's rows are the pending cards of this moment.
                        if pending > 0 {
                            Button("Decisions (\(pending))…", action: decide)
                                .disabled(!model.library.canChange(game: state.gameID))
                                .accessibilityIdentifier("wanted-decisions")
                        }
                        PDFButton(export: state.export, identifier: "wanted-pdf", enabled: pdfReady, job: pdf)
                        PickForImageButton(state: state, identifier: "wanted-image", enabled: !facts.isEmpty)
                    }
                }
            }
    }
}

private struct ForSaleChrome: ViewModifier {
    @Bindable var state: ForSaleScreenState
    let shown: [CollectionEntry]
    let facts: [ListFact]
    let pdfReady: Bool
    let pdf: () -> PDFJob?

    func body(content: Content) -> some View {
        content
            .navigationTitle("For Sale")
            .toolbar(removing: .title)
            .phoneListHeader(facts: facts, identifier: "for-sale-totals", isInCollectionTab: state.picks == nil) {
                SortTool(sort: $state.sort, identifier: "for-sale-sort")
            }
            .searchable(text: $state.text)
            .pickingToolbar(state, shown: shown) {
                ToolbarItem(placement: .topBarTrailing) {
                    MoreMenu(identifier: "for-sale-more") {
                        PDFButton(export: state.export, identifier: "for-sale-pdf", enabled: pdfReady, job: pdf)
                        PickForImageButton(state: state, identifier: "for-sale-image", enabled: !facts.isEmpty)
                    }
                }
            }
    }
}

private struct SetsChrome: ViewModifier {
    @Bindable var state: SetsScreenState
    let scope: SetScope
    let facts: [ListFact]

    func body(content: Content) -> some View {
        content
            .navigationTitle("Sets")
            .phoneListHeader(facts: facts, identifier: "sets-totals") {
                PhoneToolMenu(name: "Show", value: scope == .mine ? "My sets" : "All sets", id: "sets-scope") {
                    scopeItem("My sets", .mine)
                    scopeItem("All sets", .all)
                }
                PhoneToolMenu(name: "Sort", value: sortTitle, id: "sets-sort") { SetSortPicker(sort: $state.sort) }
            }
            .searchable(text: $state.text)
    }

    private func scopeItem(_ title: String, _ item: SetScope) -> some View {
        Toggle(title, isOn: Binding(get: { scope == item }, set: { if $0 { state.scope = item } }))
            .accessibilityIdentifier("sets-scope-\(item.rawValue)")
    }

    private var sortTitle: String {
        switch state.sort {
        case .newest: "Newest"
        case .name: "Name"
        case .complete: "Most complete"
        case .cost: "Cost"
        }
    }
}

private struct SetPageChrome: ViewModifier {
    @Bindable var state: SetPageState
    let name: String
    let facts: [ListFact]

    func body(content: Content) -> some View {
        content
            .phoneListHeader(facts: facts, identifier: "set-totals", showsMissing: state.filter == .missing,
                             onMissing: { state.filter = state.filter == .missing ? .all : .missing }) {
                PhoneToolMenu(name: "Show", value: Self.title(state.filter), id: "set-filter") {
                    ForEach(SetFilter.allCases, id: \.self) { filter in
                        Toggle(Self.title(filter), isOn: Binding(get: { state.filter == filter }, set: { if $0 { state.filter = filter } }))
                            .accessibilityIdentifier("set-filter-\(filter.rawValue)")
                    }
                }
            }
            .setScreen()
            .toolbar { ToolbarItem(placement: .topBarTrailing) { UndoButton() } }
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $state.text)
    }

    private static func title(_ filter: SetFilter) -> String {
        switch filter {
        case .all: "All"
        case .missing: "Missing"
        case .owned: "Owned"
        }
    }
}

private struct CatalogChrome: ViewModifier {
    @Environment(AppModel.self) private var model
    @Bindable var state: CatalogScreenState
    let deckID: String?
    let sets: [SetRecord]

    func body(content: Content) -> some View {
        let facets = model.facets(game: model.gameID)
        let clear = state.filtersOn > 0 ? PhoneClearButton(identifier: "catalog-clear-filters") { state.clearFilters() } : nil
        framed(content
            .phoneListHeader(facts: ListFacts.catalog(state.cards?.count ?? 0, hasMore: state.hasMore, found: state.isSearching), identifier: "catalog-totals",
                             keepsTools: deckID == nil, clear: clear) {
                PhoneFilterTool(title: "Set", selection: $state.filter.groupID, choices: sets.map { ($0.groupID, $0.name) },
                                short: sets.first { $0.groupID == state.filter.groupID }?.abbreviation)
                PhoneFilterTool(title: "Type", selection: $state.filter.typeFacet, choices: (facets?.types ?? []).map { ($0, $0) })
                PhoneFilterTool(title: "Rarity", selection: $state.filter.rarity, choices: (facets?.rarities ?? []).map { ($0, $0) })
                clear
            })
            // All cards: the search tab's field (`PhoneRootView`); a deck's search has its own.
            .modifier(DeckSearchField(text: $state.text, applies: deckID != nil))
            .toolbar {
                if deckID != nil {
                    ToolbarItem(placement: .topBarTrailing) { UndoButton(identifier: "deck-undo") }
                }
            }
    }

    /// All cards: its title (the game's name stands beside it, in the game menu), and the pages its cells open. A deck's search: "Add to <deck name>" and the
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
                .navigationTitle("All cards")
        }
    }
}

/// "Rarity **Any**". `short`: the choice where its name is too long for the line (a set's code).
private struct PhoneFilterTool<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value?
    let choices: [(value: Value, name: String)]
    var short: String?

    var body: some View {
        let name = choices.first { $0.value == selection }?.name ?? "Any"
        PhoneToolMenu(name: title, value: short.flatMap { $0.isEmpty ? nil : $0 } ?? name, id: "filter-\(title.lowercased())") {
            FilterPicker(title: title, none: "Any", selection: $selection, choices: choices)
        }
        .accessibilityValue(name)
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

/// "Sort **Name**" of the Collection, Wanted and For Sale.
private struct SortTool: View {
    @Binding var sort: CollectionSort
    let identifier: String

    var body: some View {
        PhoneToolMenu(name: "Sort", value: title, id: identifier) { SortPicker(sort: $sort) }
    }

    /// Shorter than in the menu: three tools share a line.
    private var title: String {
        switch sort {
        case .name: "Name"
        case .priceHigh: "Highest price"
        case .priceLow: "Lowest price"
        case .count: "Copies"
        }
    }
}

private extension CollectionViewMode {
    var phoneTitle: String { self == .gallery ? "Gallery" : "List" }
}

/// A list screen's "…" menu on the iPhone (A54): what is not a choice of the list.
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

/// "**Rounds**  2 of 3      Swiss, best of 1", on a line.
struct PhoneSectionHeading<Trailing: View>: View {
    let title: String
    var count: String?
    @ViewBuilder let trailing: Trailing

    var body: some View {
        let title = Text("\(Text(title).fontWeight(.semibold).foregroundStyle(Theme.text))  \(Text(count ?? "").foregroundStyle(Theme.faint))")
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.deckRowSpacing) {
                title.lineLimit(1)
                Spacer(minLength: 0)
                trailing.fixedSize()
            }
            VStack(alignment: .leading, spacing: 0) {
                title
                trailing
            }
        }
        .font(Theme.panelFont)
        .monospacedDigit()
        .frame(maxWidth: .infinity, minHeight: Theme.phoneRowHeight, alignment: .leading)
        .overlay(alignment: .bottom) { Theme.ruleStrong.frame(height: 1) }
        .modifier(OneHeader(applies: Trailing.self == Text?.self))
        .padding(.top, Theme.phoneHeadingGap)
    }
}

extension PhoneSectionHeading where Trailing == Text? {
    init(title: String, count: String? = nil, trailing: String? = nil) {
        self.init(title: title, count: count) { trailing.map { Text($0).foregroundStyle(Theme.muted) } }
    }
}

/// A heading of texts is read as one; a tool in it stays a control of its own.
private struct OneHeader: ViewModifier {
    let applies: Bool

    func body(content: Content) -> some View {
        if applies {
            content.accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
        } else {
            content.accessibilityElement(children: .contain)
        }
    }
}

/// "Store   Sample Game Shop" on a hairline; at the accessibility text sizes the value stands under its label.
struct LabelledRow<Value: View>: View {
    let label: String
    @ViewBuilder let value: Value
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var width = Theme.formLabelWidth

    var body: some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Theme.deckRowSpacing))
        layout {
            Text(label)
                .foregroundStyle(Theme.muted)
                .frame(width: isLarge ? nil : width, alignment: .leading)
                .padding(.top, isLarge ? 8 : 0)
            value.frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(Theme.panelFont)
        .frame(maxWidth: .infinity, minHeight: Theme.formRowHeight, alignment: .leading)
        .overlay(alignment: .bottom) { Theme.rule.frame(height: 1).accessibilityHidden(true) }
    }
}
#endif

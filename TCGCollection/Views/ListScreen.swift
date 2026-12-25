import SwiftUI

// The parts of a list screen (the Collection, Wanted, For Sale): its state memory, the join of the rows with the
// catalog, and the shared views.

/// The state of a list screen (the Collection, Wanted, For Sale; a deck's is `DeckScreenState`) for one game, kept by `ScreenMemory`.
protocol GameScreenState: AnyObject {
    var gameID: String { get }
    init(gameID: String)
}

/// The window's state of one list screen: the current game's only; another game starts afresh, as All cards does. Not
/// observed: it hands out the same state for as long as the game stays.
final class ScreenMemory<State: GameScreenState> {
    private var current: State?

    func state(game: String) -> State {
        if let current, current.gameID == game { return current }
        let fresh = State(gameID: game)
        current = fresh
        return fresh
    }

    /// The window's game is now `game`: a state of another game is dropped, also while this screen is not on show, so
    /// every screen of the old game starts afresh (`RootView` calls it on every game switch).
    func keep(game: String) {
        if let current, current.gameID != game { self.current = nil }
    }
}

/// A list screen's join with the catalog (the Collection, For Sale, Wanted): what the latest join read, and what the
/// catalog said. Each list screen's state has its own, so the window keeps it with the screen. `Read` is what a screen
/// reads (`RowsJoin`: the collection's entries; `WantedJoin`: the wanted cards' printings).
@Observable
final class CatalogJoin<Read: Equatable & Sendable> {
    /// The last join that succeeded on a catalog with this game's products. Nil until one did.
    var read: Read?
    /// The latest join threw (the catalog could not be read): `read` stays as it was, and the next appearance of the
    /// screen tries again.
    var failed = false
    /// The catalog has products of this game. Without, the screen lists its rows alone.
    var catalogHasProducts = false
    /// What the latest join that ended read: a join with the same inputs is not done again (a return from another
    /// screen), unless it failed (`CollectionList.joinIsDue`).
    var joined: CollectionJoin?

    /// What a kept order depends on besides the person's own choices (`OrderKeeper`): new catalog rows and new prices sort
    /// the list again, a changed count does not.
    var orderKey: AnyHashable {
        [joined?.catalogVersion, joined?.priceDay, joined?.catalogSettled, failed, catalogHasProducts] as [AnyHashable]
    }

    /// What a join of the game reads now.
    static func key(game: String, model: AppModel) -> CollectionJoin {
        CollectionJoin(game: game, libraryVersion: model.library.version, catalogVersion: model.catalogVersion,
                       priceDay: model.prices.day(game: game), catalogSettled: model.catalogSettled(game: game))
    }

    /// Joins once per `key`: when `key` differs from the last join or the last one failed, and only once the folder is
    /// read (`loaded`; before, the screen shows its loading layout). `read` reads through `reader` (off the main thread)
    /// with the game; then the join asks whether the game has products.
    /// - A read that throws keeps the last good read (a read error never turns rows into unknown ones), marks the join
    ///   failed with its key, and the next appearance of the screen tries again.
    /// - A cancelled join (the screen went away, or its key changed meanwhile) stores nothing.
    /// - Without products of the game nothing is kept: every product would be missing, the screen lists its rows alone.
    /// - The read is stored only when it differs, so a return to the screen with the same rows redraws nothing.
    /// Returns the read when the join stored it (a catalog with the game's products); else nil.
    @discardableResult
    func run(_ key: CollectionJoin, loaded: Bool, reader: CatalogStore,
             read reading: (CatalogStore, String) async throws -> Read) async -> Read? {
        guard loaded, CollectionList.joinIsDue(key, last: joined, lastFailed: failed) else { return nil }
        let value: Read, hasProducts: Bool
        do {
            value = try await reading(reader, key.game)
            hasProducts = try await reader.hasProducts(game: key.game)
        } catch {
            guard !Task.isCancelled else { return nil }
            failed = true
            joined = key
            return nil
        }
        guard !Task.isCancelled else { return nil }
        failed = false
        catalogHasProducts = hasProducts
        joined = key
        guard hasProducts else {
            read = nil
            return nil
        }
        if read != value { read = value }
        return value
    }
}

/// The game's collection rows joined with the catalog and the prices: what the Collection lists, and what For Sale lays
/// its printings on (`SaleList.entries`).
typealias RowsJoin = CatalogJoin<[CollectionEntry]>

extension CatalogJoin where Read == [CollectionEntry] {
    /// The joined entries, in the file's order (`read`).
    var entries: [CollectionEntry]? {
        get { read }
        set { read = newValue }
    }

    /// What a list screen lists (`CollectionList.content`); nil until a join of this game has ended. `listing` makes the
    /// screen's entries from the joined ones (For Sale: `SaleList.entries`); `rows` are what it lists without them. The
    /// catalog counts as settled as it was for the join that made the entries (`joined`), not as it is now: when a step
    /// ends, its last batch's products are not in the entries until the next join, and would read as "not in the catalog
    /// any more".
    func content(rows: [CollectionRow], listing: ([CollectionEntry]) -> [CollectionEntry] = { $0 }) -> CollectionContent? {
        guard let joined else { return nil }
        return CollectionList.content(rows: rows, joined: entries.map(listing), joinFailed: failed,
                                      catalogHasProducts: catalogHasProducts, catalogSettled: joined.catalogSettled)
    }

    /// Joins the game's rows with the catalog (products and set names through `reader`) and the prices (`run`). Filtering
    /// and sorting then run in memory on every keystroke. Returns the products and sets it read when it stored the
    /// entries (the Collection's Filter menu comes from them); else nil.
    @discardableResult
    func run(_ key: CollectionJoin, model: AppModel) async -> (products: [Int: ProductRecord], sets: [SetRecord])? {
        let rows = model.library.rows(game: key.game), prices = model.prices
        var menu: (products: [Int: ProductRecord], sets: [SetRecord])?
        let stored = await run(key, loaded: model.library.isLoaded, reader: model.reader) { reader, game in
            let products = try await reader.products(ids: rows.map(\.productID), game: game)
            let sets = try await reader.sets(game: game)
            menu = (products, sets)
            let names = Dictionary(sets.map { ($0.groupID, $0.name) }, uniquingKeysWith: { first, _ in first })
            let codes = Dictionary(sets.map { ($0.groupID, $0.abbreviation) }, uniquingKeysWith: { first, _ in first })
            return CollectionList.entries(rows: rows, products: products, setNames: names, setCodes: codes) { prices.shown(game: game, key: $0) }
        }
        return stored == nil ? nil : menu
    }
}

/// What a list screen shows.
enum ListPhase {
    /// The folder is still read, or the first join of the game runs.
    case loading
    /// Nothing can be shown or changed (the folder is missing, the game's file is refused): the problem line says why.
    case unavailable
    case empty
    case list

    /// `listed`: what the screen lists, nil until a join of the game has ended.
    static func of(_ listed: CollectionContent?, game: String, library: UserLibrary) -> ListPhase {
        of(listing: listed.map { !$0.entries.isEmpty }, game: game, library: library)
    }

    /// `listing`: whether the screen lists anything (Wanted lists cards, not `CollectionContent`); nil until a join of the
    /// game has ended.
    static func of(listing: Bool?, game: String, library: UserLibrary) -> ListPhase {
        if listing == true { return .list }
        if library.canChange(game: game) { return listing == nil ? .loading : .empty }
        return library.problem(game: game) == nil ? .loading : .unavailable
    }
}

extension EnvironmentValues {
    /// The side margin of a list's lines and cells: a page with a header has the header's (`listPage`).
    @Entry var pageMargin = Theme.margin
}

extension View {
    /// The frame of a list screen: the catalog's line (`note`, identifier `<name>-catalog-note`) and the library's lines
    /// above the content, the ground, and the identifier `<name>-screen`. The library's lines are on the screen and on the
    /// pages it opens (`cardDestinations`); the sidebar shows them only on other screens (`Screen.isList`).
    func listScreen(_ name: String, note: String?) -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .top, spacing: 0) { CatalogNote(text: note, identifier: "\(name)-catalog-note") }
            .safeAreaInset(edge: .top, spacing: 0) { LibraryLines(inSidebar: false) }
            .background { Theme.ground.ignoresSafeArea() }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("\(name)-screen")
    }

    /// The pages a card opens (`CardPage`), on the root of a stack. `lines`: the library's lines stand on them too.
    ///
    /// Outside `cardInspector`, as every page of a stack must be: on macOS 27 a stack made in place of another (`.id`: a
    /// game switch, another deck) does not know the pages declared under an inspector, and shows an empty page for them.
    func cardDestinations(lines: Bool = true) -> some View {
        navigationDestination(for: CardTarget.self) { target in
            CardPageView(cardKey: target.cardKey, startProductID: target.startProductID).libraryLines(lines)
        }
        .navigationDestination(for: UnknownPrinting.self) { UnknownPrintingPage(printing: $0).libraryLines(lines) }
        .navigationDestination(for: UnknownCard.self) { UnknownCardPage(card: $0).libraryLines(lines) }
    }

    private func libraryLines(_ shown: Bool) -> some View {
        safeAreaInset(edge: .top, spacing: 0) { if shown { LibraryLines(inSidebar: false) } }
            .coversInspector()
    }
}

/// What the catalog cannot give yet (`CollectionContent.note`): one muted line above a list's gallery. A deck page also
/// says with it that cards of the deck cannot be read (final fix B8).
struct CatalogNote: View {
    let text: String?
    let identifier: String
    @Environment(AppModel.self) private var model
    @Environment(\.pageMargin) private var margin

    /// B7 (final fix): while nothing can download (the catalog's gate is closed: no folder chosen, the first-run question
    /// open) "The catalog is still downloading…" is not said: nothing. Any other note is said.
    static func shown(_ text: String?, downloads: Bool) -> String? {
        text == CollectionList.catalogDownloading && !downloads ? nil : text
    }

    var body: some View {
        if let text = Self.shown(text, downloads: model.catalogMayStart) {
            Text(text)
                .font(Theme.lineFont)
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, margin)
                .padding(.top, Theme.ruleSpacing)
                .accessibilityIdentifier(identifier)
        }
    }
}

/// A list screen while the folder is read or its first join runs: the final layout with flat `surface` blocks where the
/// pictures will be. No shimmer.
struct LoadingGallery: View {
    /// About one window of the gallery.
    private static let placeholders = 12

    var body: some View {
        ScrollView {
            GalleryGrid(minimum: Theme.plainCellMinWidth) { ForEach(0..<Self.placeholders, id: \.self) { _ in PlaceholderCell() } }
        }
    }
}

extension View {
    /// A pending cell cannot be selected: on the Mac no press and no hover reach it. On the iPhone it has no button, and its
    /// long press must stay: that menu is the only way to its count (`contextMenu` needs the cell's hit shape).
    func takesNoPress() -> some View {
        #if os(iOS)
        contentShape(Rectangle())
        #else
        allowsHitTesting(false)
        #endif
    }
}

/// A list's cell of one printing (`CardCell`): a press selects it. A pending one (`selection` nil) cannot be selected and
/// takes no hover. The caller gives it its identifier.
struct PrintingCell: View {
    let entry: CollectionEntry
    let selection: CardSelection?
    @Binding var selected: CardSelection?
    /// The Mac's Collection (`SelectableCell`).
    var pick: ((CardPick) -> Void)?
    var isPicked: Bool?

    var body: some View {
        let isSelected = isPicked ?? (selection != nil && selection?.id == selected?.id)
        let cell = CardCell(content: CellContent(product: entry.product, name: entry.name, left: entry.countText,
                                                 price: entry.price, isCount: true), selected: isSelected)
        if let selection {
            SelectableCell(selection: selection, selected: $selected, pick: pick, isPicked: isPicked) { cell }
                .accessibilityLabel(entry.accessibilityText)
        } else {
            cell
                .takesNoPress()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(entry.accessibilityText)
        }
    }
}

extension CollectionContent {
    /// The entry as a list selects it: its printing in its finish. One that left a settled catalog keeps its saved name;
    /// nil while the entry is pending.
    func selection(of entry: CollectionEntry, game: String) -> CardSelection? {
        let id = "\(entry.id.productID)|\(entry.id.finish)"
        switch (link(for: entry), entry.product) {
        case (.card, let product?):
            return CardSelection(id: id, product: product, cardKey: entry.cardKey, name: entry.name, finish: entry.id.finish,
                                 offersPrintings: false)
        case (.unknownPrinting, _):
            return CardSelection(id: id, unknownPrinting: UnknownPrinting(gameID: game, key: entry.id, name: entry.name))
        default:
            return nil
        }
    }
}

#if os(iOS)
/// "Make PDF…" in "…": makes the PDF of the screen's whole list (`job`), then the share sheet opens (`pdfSaving`). While the
/// export runs, its label is the progress ("Making PDF… 12 / 40") and a press cancels it. Off until the screen has read its
/// list (`enabled`). The Mac's: `PDFMenuItem`, `PDFProgressButton`.
struct PDFButton: View {
    let export: PDFExport
    let identifier: String
    let enabled: Bool
    let job: () -> PDFJob?
    @Environment(AppModel.self) private var model

    var body: some View {
        if let progress = export.progress {
            Button { export.cancel() } label: {
                Text(progress.label).monospacedDigit()
            }
            .help("Cancel the PDF")
            .accessibilityIdentifier(identifier)
        } else {
            Button {
                if let job = job() { export.start(job, pictures: model.pictures) { model.pdfEnded($0) } }
            } label: {
                Label("Make PDF…", systemImage: "doc.richtext")
            }
            .help("Make PDF…")
            .disabled(!enabled)
            .accessibilityIdentifier(identifier)
        }
    }
}
#endif

extension View {
    /// `-exportPDF`, on a list screen's root: once `ready` (`PDFExport.launchReady`: the list is read by a join on a settled
    /// catalog with the game's prices), the PDF of `job` is written to the launch's file, once, instead of the save panel.
    func launchPDF(_ export: PDFExport, screen: Screen, ready: Bool, model: AppModel, job: @escaping () -> PDFJob?) -> some View {
        onChange(of: ready, initial: true) { _, ready in
            guard ready, let file = model.takeLaunchPDF(for: screen), let job = job() else { return }
            export.start(job, pictures: model.pictures, writingTo: file) { model.pdfEnded($0) }
        }
    }

    /// The save step and the lifetime of a list's PDF, on the list's navigation stack (`RootView`), which stays while card
    /// pages are pushed on it. A made PDF opens the system's save panel (`fileExporter`, with the job's file name); one made
    /// while a card page is open opens when the list is on show again (macOS 27 does not present it over a pushed page). A
    /// failed save is said in the status line (`AppModel.pdfSaveEnded`). The stack going away (another screen, another
    /// game, the window closing) cancels a running export, which then writes nothing and drops a PDF not yet saved; a card
    /// page pushed on the stack does not. A made PDF dropped that way is said once: "The PDF was not saved: you left the
    /// list." (`PDFExport.leave`).
    ///
    /// On the iPhone (A51) the made PDF opens the system's share sheet instead (`PhonePDF.swift`), with the job's file name.
    #if os(macOS)
    func pdfSaving(_ export: PDFExport, model: AppModel) -> some View {
        fileExporter(isPresented: Binding(get: { export.made != nil }, set: { if !$0 { export.made = nil } }),
                     document: export.made.map { PDFFile(data: $0.data) }, contentType: .pdf,
                     defaultFilename: export.made?.fileName) { result in
            export.made = nil
            model.pdfSaveEnded(result)
        }
        .onDisappear {
            if let notice = export.leave() { model.pdfEnded(notice) }
        }
    }
    #endif
}

extension CollectionSort {
    var title: String {
        switch self {
        case .name: "Name"
        case .priceHigh: "Price high to low"
        case .priceLow: "Price low to high"
        case .count: "Copies"
        }
    }
}

/// What a list's Sort menu holds: Name, Price high to low, Price low to high, Copies.
struct SortPicker: View {
    @Binding var sort: CollectionSort

    var body: some View {
        Picker("Sort", selection: $sort) {
            ForEach(CollectionSort.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        .pickerStyle(.inline)
        .labelsHidden()
    }
}

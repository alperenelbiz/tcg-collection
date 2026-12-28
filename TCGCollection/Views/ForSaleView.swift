import SwiftUI

/// What For Sale shows for one game: the search text, the sort, the gallery's scroll position, the open pages, and the
/// last join of the collection with the catalog. The window keeps it (`ForSaleMemory`), so a visit to another screen loses
/// none of it.
@Observable
final class ForSaleScreenState: GameScreenState, PicksForImage {
    let gameID: String
    var text = ""
    /// The most valuable first.
    var sort: CollectionSort = .priceHigh
    var path = NavigationPath()
    /// The printing at the top of the gallery.
    var scrolledTo: PrintingKey?
    var selected: CardSelection?
    @ObservationIgnored let order = OrderKeeper<PrintingKey>()
    /// The game's collection rows joined with the catalog; the for-sale printings are laid on it.
    let join = RowsJoin()
    /// "Export PDF…" (C10, C11): kept with the screen, so a card page opened on its stack does not stop it; the stack going
    /// away cancels it (`pdfSaving`).
    let export = PDFExport()
    /// "Export Image…": the cards picked so far; nil while none are being picked.
    var picks: ImagePicks<PrintingKey>?
    var imageExport: ImageExport?

    init(gameID: String) {
        self.gameID = gameID
    }

    /// True when the search text has a word to match.
    var searching: Bool { !CardName.searchKey(text).isEmpty }

    /// As `CollectionScreenState.orderKey`.
    var orderKey: AnyHashable { [text, sort, join.orderKey] as [AnyHashable] }

    /// What For Sale lists: the for-sale printings on the last join (`SaleList.entries`), with the Collection's catalog
    /// states (`RowsJoin.content`: a printing the catalog lacks is pending while the game's catalog downloads); without a
    /// join's entries, the for-sale printings alone, by their saved names. A printing the last join did not read is
    /// pending until the next one (`uncovered`). Nil until a join of this game has ended.
    func content(sale: [SaleEntry]) -> CollectionContent? {
        guard var content = join.content(rows: SaleList.entries(sale: sale, collection: []).map(\.row), listing: {
            SaleList.entries(sale: sale, collection: $0)
        }) else { return nil }
        content.uncovered = Set(sale.map(\.key)).subtracting((join.entries ?? []).map(\.id))
        return content
    }
}

extension ForSaleScreenState {
    /// The totals line; the shown part of the whole while the search text is on.
    func totals(_ phase: ListPhase, all: [CollectionEntry], shown: [CollectionEntry]) -> String {
        phase != .list ? "" : searching ? SaleList.totals(shown, of: all) : SaleList.totals(all)
    }
}

/// The window's For Sale state.
typealias ForSaleMemory = ScreenMemory<ForSaleScreenState>

/// The printings the user has for sale in the selected game (C3), the dearest first, as Collection cells (A10) with their
/// for-sale count and "Sold" (C6): under the pointer on the Mac (`SaleListCell`). What stands around the gallery is
/// `forSaleChrome`'s. A press on a cell's picture or name selects that printing: the card panel shows its counts. The
/// cells follow the catalog as the Collection's do: a printing the catalog lacks is pending while
/// the game's catalog downloads (it cannot be selected; its controls still work), and is a printing that left the
/// catalog once the catalog is settled.
struct ForSaleView: View {
    @Environment(AppModel.self) private var model
    @Bindable var state: ForSaleScreenState
    /// The Sold dialog (C7, A1): the one on show, and the generation its choices and reopens are checked against.
    @State private var sold = SoldDialogState()
    #if os(macOS)
    @State private var place = WindowPlace()
    #endif

    var body: some View {
        let library = model.library
        // Nil until a join of this game has ended. The for-sale counts are read here, so a change shows at once.
        let listed = state.content(sale: library.forSale(game: state.gameID))
        let all = listed?.entries ?? []
        let shown = listed.map {
            CollectionList.shown($0, text: state.text, groupID: nil, rarity: nil, price: .any, playset: .any,
                                 playsetSize: model.game.playset, sort: state.sort)
        }.map { state.order.ordered($0, for: state.orderKey) } ?? []
        let phase = ListPhase.of(listed, game: state.gameID, library: library)
        // The list is read (also an empty one): its PDF can be made.
        let pdfReady = phase == .list || phase == .empty
        let launchReady = PDFExport.launchReady(listRead: pdfReady, joined: state.join.joined, offline: model.options.offline)
        let join = RowsJoin.key(game: state.gameID, model: model)
        // The dialog follows the live for-sale count of its printing (a reload, another window): it opens again with the
        // new numbers, and closes when nothing is for sale any more (`follow`).
        let dialog = sold.dialog
        let live = dialog.map { library.forSaleCount(game: state.gameID, key: $0.key) }
        content(phase, shown: shown, listed: listed)
            .picksForImage(state, all: all, shown: shown, job: imageJob)
            .listScreen("for-sale", note: phase == .list ? listed?.note : nil)
            .forSaleChrome(state, phase: phase, all: all, shown: shown, pdfReady: pdfReady) { pdfJob(all) }
            .cardInspector($state.selected)
            .dropsLostCard($state.selected, isRead: pdfReady) { card in
                library.forSale(game: state.gameID).contains { "\($0.productID)|\($0.finish)" == card.id }
            }
            #if os(macOS)
            .environment(\.reachesWindowTop, true)
            .background { WindowPlaceMark(place: place).accessibilityHidden(true) }
            #endif
            .launchPDF(state.export, screen: .forSale, ready: launchReady, model: model) { pdfJob(all) }
            // Plain buttons: selling is what the dialog is for, not a mistake to warn about (the system's destructive red
            // on its dark fill reads badly).
            .coversUndo(sold.isOpen)
            .confirmationDialog(dialog?.title ?? "", isPresented: Binding(get: { sold.isOpen }, set: { if !$0 { sold.dismissed() } }),
                                titleVisibility: .visible, presenting: dialog) { dialog in
                ForEach(dialog.choices, id: \.self) { choice in
                    Button(choice.label) { sell(choice) }
                }
                Button("Cancel", role: .cancel) { sold.cancel() }
            } message: { dialog in
                // E9: the decks the sale leaves short; made at each opening (the dialog does not redraw while open).
                if let message = dialog.message { Text(message) }
            }
            .onChange(of: live) { _, live in follow(live) }
            .task(id: join) { await state.join.run(join, model: model) }
    }

    @ViewBuilder private func content(_ phase: ListPhase, shown: [CollectionEntry], listed: CollectionContent?) -> some View {
        switch phase {
        case .loading:
            LoadingGallery()
        case .unavailable:
            Color.clear
        case .empty:
            EmptyMessage(sentence: "Nothing for sale.") {
                Button("Open the collection") { model.showRoot(of: .collection) }
                    .accessibilityIdentifier("for-sale-open-collection")
            }
        case .list:
            if shown.isEmpty {
                EmptyMessage(sentence: "No card matches \"\(state.text)\".")
            } else {
                let canChange = model.library.canChange(game: state.gameID)
                ScrollView {
                    GalleryGrid {
                        ForEach(shown) { entry in
                            if let picks = state.picks {
                                PickCell(isPicked: picks.ids.contains(entry.id), label: entry.accessibilityText,
                                         identifier: "for-sale-pick-\(entry.row.productID)-\(entry.row.finish)",
                                         content: CellContent(product: entry.product, name: entry.name, left: entry.countText, price: entry.price,
                                                              isCount: true)) { state.pick(entry.id, extends: $0, shown: shown) }
                            } else { SaleListCell(entry: entry, selection: listed?.selection(of: entry, game: state.gameID),
                                         selected: $state.selected, owned: model.library.count(game: state.gameID, key: entry.id),
                                         canChange: canChange, isAsking: sold.isOpen,
                                         pick: { state.startPicking($0, entry.id, from: state.selected?.id, shown: shown) { listed?.selection(of: $0, game: state.gameID)?.id } }) {
                                step(by: $0, entry: entry)
                            } sold: {
                                sold.ask(key: entry.id, name: entry.name, forSale: entry.row.count,
                                         message: soldMessage(entry, forSale: entry.row.count))
                            } }
                        }
                    }
                }
                .keepsPlace($state.scrolledTo)
                .accessibilityIdentifier("for-sale-gallery")
                .followsSelection(shown, selected: $state.selected) { listed?.selection(of: $0, game: state.gameID) }
            }
        }
    }

    /// The PDF of the whole list, whatever the search text and the sort (it orders by price itself, C10).
    private func pdfJob(_ all: [CollectionEntry]) -> PDFJob? {
        guard let game = Games.game(state.gameID) else { return nil }
        return PDFJob(list: .forSale, game: game, items: PDFSource.forSale(all, game: game, ygo: model.ygoIndex),
                      date: Date(), timeZone: .current)
    }

    private func imageJob(_ picked: [CollectionEntry]) -> ImageJob? {
        guard let game = Games.game(state.gameID) else { return nil }
        return ImageJob(.forSale(picked, game: game, ygo: model.ygoIndex), list: .forSale, gameID: game.id, date: Date(), timeZone: .current)
    }

    /// As on the card page: the step goes onto the library's current count, so two clicks before the next render both
    /// count; the library keeps it within the owned count, and 0 takes the printing off the list.
    private func step(by delta: Int, entry: CollectionEntry) {
        let library = model.library, game = state.gameID
        library.setForSale(library.forSaleCount(game: game, key: entry.id) + delta, game: game, key: entry.id, name: entry.name)
    }

    /// How long a closed dialog is given to go before it opens again. Measured on macOS 27: a dialog closed and opened
    /// again at once stays open with its first numbers (SwiftUI keeps it presented); after this pause it opens anew. Too
    /// short on some Mac, the old numbers stay; a choice clicked there sells what it shows, or is refused and said.
    private static let reopenPause = Duration.milliseconds(400)

    /// The open dialog's printing has a new for-sale count (`live`): the dialog closes, and opens again with the count of
    /// that moment after `reopenPause`; at 0 it only closes. A cancel, a choice or another dialog during the pause, or a
    /// sheet open at its end, means no reopen (`SoldDialogState.reopen`).
    private func follow(_ live: Int?) {
        guard let live, let shown = sold.dialog?.count, shown != live else { return }
        Task { @MainActor in
            guard let token = closeForNewCount() else { return }
            try? await Task.sleep(for: Self.reopenPause)
            let sheetOpen = model.showsSheet || state.export.made != nil
            let entries = state.content(sale: model.library.forSale(game: state.gameID))?.entries ?? []
            _ = sold.reopen(token, sheetOpen: sheetOpen, live: { model.library.forSaleCount(game: state.gameID, key: $0) },
                            message: { key, count in
                                entries.first { $0.id == key }.flatMap { soldMessage($0, forSale: count) }
                            })
        }
    }

    /// Closes the dialog when its count is not the live one any more; the generation a reopen needs, nil for none. In a turn
    /// of the main loop of its own (`DialogClosing`).
    private func closeForNewCount() -> Int? {
        guard let key = sold.dialog?.key else { return nil }
        let live = model.library.forSaleCount(game: state.gameID, key: key)
        var token: Int?
        #if os(macOS)
        place.drawnNow { token = sold.follow(live: live) }
        #else
        token = sold.follow(live: live)
        #endif
        return token
    }

    /// E9: the Sold dialog's message for `entry` with `count` copies for sale: the active decks of the game that the sale
    /// leaves short (`SaleList.soldMessage`, with the library's decks and sharing answers), nil for none.
    private func soldMessage(_ entry: CollectionEntry, forSale count: Int) -> String? {
        guard let game = Games.game(state.gameID) else { return nil }
        let library = model.library
        // G7: no deck message without the player role (no deck in play).
        return SaleList.soldMessage(for: entry, forSale: count, game: game, decks: model.decksInPlay(game: state.gameID),
                                    sharing: library.sharing(game: state.gameID))
    }

    /// C7, a choice of the dialog: its copies of its printing leave the collection and the list, and one sold record is
    /// written at the price of this moment (`AppModel.sell`, which says why when the library refuses). One value carries
    /// both (A1); a second activation of the same dialog (a double click) sells nothing.
    private func sell(_ choice: SoldChoice) {
        guard let sale = sold.choose(choice) else { return }
        model.sell(sale.count, game: state.gameID, key: sale.key)
    }
}

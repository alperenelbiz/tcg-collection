import SwiftUI

extension WantedList {
    /// C12, the price of a wanted card from the price table, for `WantedList.cards`: its pin's price for the pinned finish
    /// (`PriceTable.shown`), and when that finish has none the pinned printing's cheapest finish (B4: the price is that
    /// printing's; the pin stays as it is); without a pin the cheapest over the printings it is given
    /// (`PriceTable.cheapest`).
    @MainActor static func price(_ prices: PriceTable, game: String) -> (WantedEntry, [ProductRecord]) -> ShownPrice? {
        { entry, printings in
            if let pin = entry.pin {
                return prices.shown(game: game, key: pin) ?? prices.cheapest(game: game, productIDs: [pin.productID])
            }
            return prices.cheapest(game: game, productIDs: printings.map(\.productID))
        }
    }
}

/// The Wanted list joined with the catalog (`CatalogJoin`): the printings of every wanted card and the set names. The
/// live list is laid on it on every render (`content`), so a count or a pin shows at once.
typealias WantedJoin = CatalogJoin<WantedRead>

extension CatalogJoin where Read == WantedRead {
    /// What Wanted lists (`WantedList.content`): the hand-added entries and the cards the active `decks` miss (E5); nil
    /// until a join of this game has ended. The catalog counts as settled as it was for the join that made `read`, as for
    /// the Collection.
    func content(wanted: [WantedEntry], decks: [Deck], sharing: [String: Bool],
                 price: (WantedEntry, [ProductRecord]) -> ShownPrice?) -> WantedContent? {
        guard let joined else { return nil }
        return WantedList.content(wanted, decks: decks, sharing: sharing, read: read, joinFailed: failed,
                                  catalogHasProducts: catalogHasProducts, catalogSettled: joined.catalogSettled, price: price)
    }

    /// Reads the printings of the game's wanted cards and of every card of its active decks (one store call) and its set
    /// names, and counts the copies owned of each of those cards and finds the basic ones (`run`; the join's key changes
    /// with every change of the collection, the decks and the sharing answers).
    func run(_ key: CollectionJoin, model: AppModel) async {
        guard let definition = Games.game(key.game) else { return }
        let library = model.library
        let keys = WantedList.joinKeys(wanted: library.wanted(game: key.game), decks: model.decksInPlay(game: key.game))
        let rows = library.rows(game: key.game)
        await run(key, loaded: library.isLoaded, reader: model.reader) { reader, game in
            let printings = try await reader.printings(game: game, cardKeys: Array(keys))
            let sets = try await reader.sets(game: game)
            let names = Dictionary(sets.map { ($0.groupID, $0.name) }, uniquingKeysWith: { first, _ in first })
            return WantedList.read(game: definition, printings: printings, keys: keys, rows: rows, setNames: names)
        }
    }
}

/// What Wanted shows for one game: the search text, the sort, the gallery's scroll position, the open pages, and the last
/// join with the catalog. The window keeps it (`WantedMemory`), so a visit to another screen loses none of it.
@Observable
final class WantedScreenState: GameScreenState, PicksForImage {
    let gameID: String
    var text = ""
    var sort: CollectionSort = .name
    var path = NavigationPath()
    /// The card at the top of the gallery.
    var scrolledTo: String?
    var selected: CardSelection?
    @ObservationIgnored let order = OrderKeeper<String>()
    let join = WantedJoin()
    /// "Export PDF…" (C10, C11): kept with the screen, so a card page opened on its stack does not stop it; the stack going
    /// away cancels it (`pdfSaving`).
    let export = PDFExport()
    /// "Export Image…": the cards picked so far; nil while none are being picked.
    var picks: ImagePicks<String>?
    var imageExport: ImageExport?
    /// The pending cards when "Decisions (n)…" was clicked: the rows of the sheet it opens (`SharingSheet`).
    var sharingNeeds: [CardNeed] = []

    init(gameID: String) {
        self.gameID = gameID
    }

    /// True when the search text has a word to match.
    var searching: Bool { !CardName.searchKey(text).isEmpty }

    /// As `CollectionScreenState.orderKey`.
    var orderKey: AnyHashable { [text, sort, join.orderKey] as [AnyHashable] }

    /// Final fix A1: the sheet "Sharing decisions" closed (its `onDismiss`), or Wanted went away under it (its
    /// `onDisappear`: a game switch, another screen): the model's flag and the sheet's rows go with it, so `showsSheet`
    /// never stays true for a sheet that is not there.
    func endSharing(model: AppModel) {
        model.showsSharing = false
        sharingNeeds = []
    }
}

/// The window's Wanted state.
typealias WantedMemory = ScreenMemory<WantedScreenState>

/// Where the cell of a wanted card that is not in the catalog any more opens (Review Focus 4).
nonisolated struct UnknownCard: Hashable, Sendable {
    let gameID: String
    let cardKey: String
    let name: String
}

/// The cards the user wants in the selected game and those the active decks miss, as `CardCell`s with their wanted count
/// (C6): under the pointer on the Mac (`WantedListCell`). What stands around the gallery is `wantedChrome`'s. A cell shows the
/// card's cheapest printing and price, or the pinned printing with its set and price (C12). A press on a cell's
/// picture or name selects the card on that printing: the card panel shows its counts. The cells follow the catalog as the
/// Collection's do: a card without a printing is pending while the game's catalog downloads (it cannot be selected; its
/// control still works), and is a card that left the catalog once the catalog is settled.
struct WantedView: View {
    @Environment(AppModel.self) private var model
    @Bindable var state: WantedScreenState

    var body: some View {
        let library = model.library, game = state.gameID
        // Nil until a join of this game has ended. The wanted counts and pins are read here, so a change shows at once.
        // G7: the decks in play (none without the player role: the hand-added list, nothing pending, no "Decisions…").
        let listed = state.join.content(wanted: library.wanted(game: game), decks: model.decksInPlay(game: game),
                                        sharing: library.sharing(game: game), price: WantedList.price(model.prices, game: game))
        let all = listed?.cards ?? []
        let shown = state.order.ordered(WantedList.sorted(WantedList.filtered(all, text: state.text), by: state.sort),
                                        for: state.orderKey)
        let phase = ListPhase.of(listing: listed.map { !$0.cards.isEmpty }, game: game, library: library)
        // The list is read (also an empty one): its PDF can be made.
        let pdfReady = phase == .list || phase == .empty
        let launchReady = PDFExport.launchReady(listRead: pdfReady, joined: state.join.joined, offline: model.options.offline)
        let join = WantedJoin.key(game: game, model: model)
        content(phase, shown: shown, listed: listed)
            .picksForImage(state, all: all, shown: shown, job: imageJob)
            .listScreen("wanted", note: phase == .list ? listed?.note : nil)
            .wantedChrome(state, phase: phase, all: all, shown: shown, pdfReady: pdfReady, pdf: { pdfJob(all) },
                          decide: { openSharing(Set(all.filter(\.pending).map(\.id))) })
            .cardInspector($state.selected)
            .dropsLostCard($state.selected, isRead: pdfReady && state.join.joined == join) { card in all.contains { $0.id == card.id } }
            #if os(macOS)
            .environment(\.reachesWindowTop, true)
            #endif
            .launchPDF(state.export, screen: .wanted, ready: launchReady, model: model) { pdfJob(all) }
            .task(id: join) { await state.join.run(join, model: model) }
            .sheet(isPresented: Bindable(model).showsSharing, onDismiss: { state.endSharing(model: model) }) {
                SharingSheet(gameID: game, needs: state.sharingNeeds)
                    .launchPhoneWidth(model)
                    .environment(model)
                    .preferredColorScheme(.dark)
            }
            .onDisappear { state.endSharing(model: model) }
    }

    /// "Decisions (n)…": the sheet on the cards the cells show as pending (`pending`, their keys), with their needs made as
    /// the list makes them (the library's decks and answers, the last join's read).
    private func openSharing(_ pending: Set<String>) {
        let library = model.library, game = state.gameID
        state.sharingNeeds = WantedList.needs(decks: model.decksInPlay(game: game), sharing: library.sharing(game: game),
                                              read: state.join.read).values.filter { pending.contains($0.cardKey) }
        model.afterCardSheet { model.showsSharing = true }
    }

    /// The PDF of the whole list, whatever the search text and the sort (it orders by price itself, C10).
    private func pdfJob(_ all: [WantedCard]) -> PDFJob? {
        guard let game = Games.game(state.gameID) else { return nil }
        return PDFJob(list: .wanted, game: game, items: PDFSource.wanted(all, game: game, ygo: model.ygoIndex),
                      date: Date(), timeZone: .current)
    }

    private func imageJob(_ picked: [WantedCard]) -> ImageJob? {
        guard let game = Games.game(state.gameID) else { return nil }
        return ImageJob(.wanted(picked, game: game, ygo: model.ygoIndex), list: .wanted, gameID: game.id, date: Date(), timeZone: .current)
    }

    @ViewBuilder private func content(_ phase: ListPhase, shown: [WantedCard], listed: WantedContent?) -> some View {
        switch phase {
        case .loading:
            LoadingGallery()
        case .unavailable:
            Color.clear
        case .empty:
            EmptyMessage(sentence: "Nothing on your wanted list.") {
                Button("Search a card") { model.showRoot(of: .allCards) }
                    .accessibilityIdentifier("wanted-search-catalog")
            }
        case .list:
            // `.list` comes only with a listing (`listed`).
            if let listed, !shown.isEmpty {
                let canChange = model.library.canChange(game: state.gameID)
                ScrollView {
                    // Only a pending cell has the extra row: cells of one grid row align at the top.
                    GalleryGrid(alignment: .top) {
                        ForEach(shown) { card in
                            if let picks = state.picks {
                                PickCell(isPicked: picks.ids.contains(card.id), label: listed.accessibilityText(for: card),
                                         identifier: "wanted-pick-\(card.id)",
                                         content: CellContent(product: card.shown, name: card.name, left: listed.countText(for: card),
                                                              price: card.price, isCount: true)) { state.pick(card.id, extends: $0, shown: shown) }
                            } else {
                                WantedListCell(card: card, listed: listed, game: state.gameID, canChange: canChange,
                                               selected: $state.selected,
                                               pick: { state.startPicking($0, card.id, from: state.selected?.id, shown: shown) { $0.id } })
                            }
                        }
                    }
                }
                .keepsPlace($state.scrolledTo)
                .accessibilityIdentifier("wanted-gallery")
                .followsSelection(shown, selected: $state.selected) { listed.selection(of: $0, game: state.gameID) }
            } else {
                EmptyMessage(sentence: "No card matches \"\(state.text)\".")
            }
        }
    }

    /// As on the card page: the step goes onto the library's current hand-added count, so two clicks before the next render
    /// both count; 0 takes the hand entry off the list. A new entry (`+` on a card only from decks) saves the shown
    /// printing's card name (the card page's title form) when there is a printing, else the deck card's saved name
    /// (`card.entry.name`; final fix A5: never the card key that `CardNeed.name` falls back to when a real name exists).
    static func step(by delta: Int, card: WantedCard, game: String, library: UserLibrary) {
        library.setWanted(library.wantedCount(game: game, cardKey: card.id) + delta, game: game, cardKey: card.id,
                          name: card.shown?.cardName ?? card.entry.name)
    }
}

/// A pending Wanted cell's row (E7): "Decision pending" (12 pt `muted`), then "Share" (writes the answer true) and "Buy
/// more" (false), each `FieldButtonStyle`; one row when the cell is wide enough, else the buttons under the text. A click
/// writes the answer even when the card stopped being pending since the render: an answer on a card that is not in
/// conflict changes no number (Review Focus 1).
struct PendingRow: View {
    @Environment(AppModel.self) private var model
    let gameID: String
    let cardKey: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                label
                buttons
            }
            VStack(alignment: .leading, spacing: 6) {
                label
                HStack(spacing: 8) { buttons }
            }
        }
    }

    private var label: some View {
        Text("Decision pending")
            .font(Theme.lineFont)
            .foregroundStyle(Theme.muted)
            .lineLimit(1)
            .fixedSize()
            .accessibilityIdentifier("wanted-pending-\(cardKey)")
    }

    @ViewBuilder private var buttons: some View {
        answer("Share", shared: true, identifier: "wanted-share-\(cardKey)")
        answer("Buy more", shared: false, identifier: "wanted-buy-\(cardKey)")
    }

    private func answer(_ title: String, shared: Bool, identifier: String) -> some View {
        Button(title) { model.library.setShared([cardKey: shared], game: gameID) }
            .buttonStyle(FieldButtonStyle())
            .fixedSize()
            .accessibilityIdentifier(identifier)
    }
}

/// A Wanted cell (`CardCell`): the card's name, `left` (`×n`, `×n · 2 for decks`, `… · <set>` when pinned) and its price.
/// A press selects it; a pending one (`selection` nil) cannot be selected and takes no hover. The caller gives it its
/// identifier.
struct WantedCell: View {
    let card: WantedCard
    let left: String
    let label: String
    let selection: CardSelection?
    @Binding var selected: CardSelection?
    var pick: ((CardPick) -> Void)?

    var body: some View {
        let isSelected = selection != nil && selection?.id == selected?.id
        let cell = CardCell(content: CellContent(product: card.shown, name: card.name, left: left, price: card.price, isCount: true),
                            selected: isSelected)
        if let selection {
            SelectableCell(selection: selection, selected: $selected, pick: pick) { cell }
                .accessibilityLabel(label)
        } else {
            cell
                .takesNoPress()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
        }
    }
}

extension WantedContent {
    /// The card as the list selects it: on its shown printing, in the pin's finish when that is the pinned one. A card that
    /// left a settled catalog keeps its saved name; nil while the card is pending.
    func selection(of card: WantedCard, game: String) -> CardSelection? {
        switch (link(for: card), card.shown) {
        case (.card, let shown?):
            return CardSelection(id: card.id, product: shown, cardKey: card.id, name: card.name,
                                 finish: card.showsPin ? card.entry.pin?.finish : nil, offersPrintings: true)
        case (.unknownCard, _):
            return CardSelection(id: card.id, unknownCard: UnknownCard(gameID: game, cardKey: card.id, name: card.name))
        default:
            return nil
        }
    }
}

extension WantedScreenState {
    /// The totals line; the shown part of the whole while the search text is on.
    func totals(_ phase: ListPhase, all: [WantedCard], shown: [WantedCard]) -> String {
        phase != .list ? "" : searching ? WantedList.totals(shown, of: all) : WantedList.totals(all)
    }
}

/// The page of a wanted card that is not in the catalog any more (Review Focus 4): its saved name, one sentence, and its
/// wanted count, so the entry can be changed or removed by hand. No pin: there is no printing to pin.
struct UnknownCardPage: View {
    let card: UnknownCard
    @Environment(AppModel.self) private var model

    var body: some View {
        GoneCardPage(name: card.name, sentence: "This card is not in the catalog any more.") {
            VStack(alignment: .leading, spacing: Theme.pageHeadingGap) {
                WantedLine(gameID: card.gameID, cardKey: card.cardKey, name: card.name, pin: nil, hasPrinting: false)
                if let locked = model.library.countsLocked(game: card.gameID) { CountsLockedLine(text: locked) }
            }
        }
    }
}

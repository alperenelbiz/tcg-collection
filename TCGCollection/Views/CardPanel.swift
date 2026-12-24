import SwiftUI

/// What the catalog says of the selected card beyond its cell: every printing of it and the set names.
@Observable
final class CardPanelRead {
    private struct Key: Equatable {
        let game: String
        let cardKey: String
    }

    /// Of the card read last. Read them through `printings(of:)`: for a moment the panel shows the next card already.
    private(set) var printings: [ProductRecord]?
    private(set) var setNames: [Int: String] = [:]
    private var read: Key?
    @ObservationIgnored private var asked: Key?

    /// Every printing of the selection's card, in the catalog's order; nil until they are read, or when they cannot be.
    func printings(of selection: CardSelection) -> [ProductRecord]? {
        read == Key(game: selection.gameID, cardKey: selection.cardKey) ? printings : nil
    }

    func read(_ selection: CardSelection, reader: CatalogStore) async {
        await read(selection) {
            (try await reader.printings(game: selection.gameID, cardKey: selection.cardKey),
             try await reader.sets(game: selection.gameID))
        }
    }

    /// A read overtaken by a newer selection stores nothing. A printing that left the catalog has no card to look up.
    func read(_ selection: CardSelection, from catalog: () async throws -> ([ProductRecord], [SetRecord])) async {
        let key = Key(game: selection.gameID, cardKey: selection.cardKey)
        asked = key
        guard selection.product != nil, let (found, sets) = try? await catalog(), asked == key else { return }
        printings = found
        setNames = Dictionary(sets.map { ($0.groupID, $0.name) }, uniquingKeysWith: { first, _ in first })
        read = key
    }
}

/// The counts of a list's selected card, to change them where the card is seen: the Mac's inspector and the iPhone's sheet
/// show it. The pin, the lines per deck and the sharing answers are on the card page only.
struct CardPanel: View {
    let selection: CardSelection
    /// Another printing was chosen: the list's selection becomes it.
    let choose: (CardSelection) -> Void

    @Environment(AppModel.self) private var model
    @Environment(\.openCardPage) private var openCardPage
    @Environment(\.dynamicTypeSize) private var typeSize
    #if os(macOS)
    @Environment(\.deckOnShow) private var deckOnShow
    #endif
    @State private var catalog = CardPanelRead()

    private struct ReadKey: Equatable {
        let game: String
        let cardKey: String
        let catalogVersion: Int
    }

    #if os(macOS)
    /// In a low window the picture leaves room under it, always the same, so that it does not jump from card to card.
    static func pictureSize(in panel: CGSize) -> CGSize {
        let ratio = PictureSize.page.aspectRatio
        let width = min(max(panel.width - 2 * Theme.panelMargin, 0), max(panel.height - Theme.panelUnderPicture, Theme.panelPictureMinHeight) * ratio)
        return CGSize(width: width, height: width / ratio)
    }

    var body: some View {
        GeometryReader { panel($0.size) }
    }
    #else
    var body: some View { panel(.zero) }
    #endif

    private func panel(_ size: CGSize) -> some View {
        let library = model.library, game = selection.gameID
        // A refused file reads as no rows: its counts are not known, so none is shown (not a false 0).
        let locked = library.countsLocked(game: game)
        let printings = catalog.printings(of: selection)
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(printings, panel: size)
                counts(locked: locked != nil, printings: printings)
                    .disabled(locked != nil)
                if let locked {
                    CountsLockedLine(text: locked)
                        .padding(.top, Theme.tableRowSpacing)
                }
                if !pinsButtons {
                    #if os(iOS)
                    rule
                    #else
                    Color.clear.frame(height: Theme.margin)
                    #endif
                    buttons(printings, locked: locked != nil)
                }
            }
            .font(Theme.panelFont)
            .foregroundStyle(Theme.text)
            #if os(iOS)
            .padding(Theme.margin)
            // Room for the sheet's grabber.
            .padding(.top, pinsButtons ? Theme.lineGap * 2 : 0)
            #else
            .padding([.horizontal, .bottom], Theme.panelMargin)
            #endif
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if pinsButtons {
                buttons(printings, locked: locked != nil)
                    .padding(Theme.margin)
                    .background(Theme.surface)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("card-panel")
        .task(id: ReadKey(game: game, cardKey: selection.cardKey, catalogVersion: model.catalogVersion)) {
            await catalog.read(selection, reader: model.reader)
        }
    }

    /// The half-height sheet is shorter than the panel: its buttons stay in sight and the counts scroll above them. Not at
    /// the largest text sizes, where the buttons alone would fill it.
    private var pinsButtons: Bool {
        #if os(iOS)
        !typeSize.isAccessibilitySize
        #else
        false
        #endif
    }

    // MARK: The card

    @ViewBuilder private func header(_ printings: [ProductRecord]?, panel: CGSize) -> some View {
        #if os(iOS)
        HStack(alignment: .top, spacing: Theme.margin) {
            picture
            VStack(alignment: .leading, spacing: Theme.lineGap) {
                texts
                if let price = Self.price(selection, prices: model.prices) { priceText(price) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("Close", systemImage: "xmark") { model.cardSheet = nil }
                .buttonStyle(RoundButtonStyle())
                .accessibilityIdentifier("card-panel-close")
        }
        if selection.offersPrintings, let printings, printings.count > 1 {
            printingMenu(printings)
                .padding(.top, Theme.lineGap * 2)
        }
        #else
        VStack(alignment: .leading, spacing: Theme.lineGap) {
            let size = Self.pictureSize(in: panel)
            picture
                .frame(width: size.width)
                .frame(maxWidth: .infinity)
                .padding(.bottom, Theme.deckRowGap)
            Text(selection.name)
                .font(Theme.panelTitleFont)
                // Where the picture is smaller for want of room, a name of three lines would push the rows out again.
                .lineLimit(size.width < panel.width - 2 * Theme.panelMargin ? 2 : nil)
                .help(selection.name)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("card-panel-title")
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                place(printings)
                Spacer(minLength: Theme.lineGap * 2)
                if let price = Self.price(selection, prices: model.prices) {
                    priceText(price)
                        .fixedSize()
                }
            }
        }
        #endif
    }

    #if os(macOS)
    /// `Secrets of Strixhaven Commander · 7`: a long set is cut, not the number.
    @ViewBuilder private func place(_ printings: [ProductRecord]?) -> some View {
        Group {
            if let product = selection.product {
                let set = catalog.setNames[product.groupID] ?? "", number = Self.number(product, among: printings ?? [])
                if !set.isEmpty {
                    Text(set)
                        .lineLimit(1)
                        .accessibilityIdentifier("card-panel-set")
                    if !number.isEmpty { Text(verbatim: " · ").accessibilityHidden(true) }
                }
                Text(number)
                    .lineLimit(1)
                    .layoutPriority(1)
                    .accessibilityIdentifier("card-panel-facts")
            } else {
                Text(goneText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("card-panel-facts")
            }
        }
        .foregroundStyle(Theme.muted)
        .help(selection.product.map { Self.printingName($0, set: catalog.setNames[$0.groupID] ?? "") } ?? "")
    }
    #endif

    private var goneText: String {
        selection.productID == nil ? "This card is not in the catalog any more." : "This printing is not in the catalog any more."
    }

    /// Nothing for a card that left the catalog: there is no picture to wait for.
    @ViewBuilder private var picture: some View {
        if let product = selection.product {
            #if os(iOS)
            let picture = CardImage(product: product, size: .cell).frame(width: Theme.panelPictureWidth)
            #else
            let picture = CardImage(product: product, size: .page)
            #endif
            picture
                .accessibilityHidden(true)
        }
    }

    #if os(iOS)
    @ViewBuilder private var texts: some View {
        Text(selection.name)
            .font(Theme.panelTitleFont)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("card-panel-title")
        Group {
            if let product = selection.product {
                if let set = catalog.setNames[product.groupID], !set.isEmpty {
                    Text(set)
                        .accessibilityIdentifier("card-panel-set")
                }
                Text(Self.facts(product))
                    .accessibilityIdentifier("card-panel-facts")
            } else {
                Text(goneText)
                    .accessibilityIdentifier("card-panel-facts")
            }
        }
        .foregroundStyle(Theme.muted)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func printingMenu(_ printings: [ProductRecord]) -> some View {
        Menu {
            printingItems(printings) { choose(selection.showing($0)) }
        } label: {
            Text("\(printings.count) printings")
                .padding(.trailing, Theme.margin)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(FieldButtonStyle(font: Theme.panelFont))
        .fixedSize()
        // Not in the label: the Mac makes a second menu button of an image there, and VoiceOver reads both.
        .overlay(alignment: .trailing) {
            Image(systemName: "chevron.up.chevron.down")
                .imageScale(.small)
                .foregroundStyle(Theme.muted)
                .padding(.trailing, Theme.lineGap * 2)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .accessibilityIdentifier("card-panel-printing")
    }
    #endif

    private func printingItems(_ printings: [ProductRecord], pick: @escaping (ProductRecord) -> Void) -> some View {
        Picker("Printing", selection: Binding(get: { selection.productID ?? 0 }, set: { id in
            if id != selection.productID, let printing = printings.first(where: { $0.productID == id }) { pick(printing) }
        })) {
            ForEach(printings, id: \.productID) { printing in
                Text(Self.printingChoice(printing, set: catalog.setNames[printing.groupID] ?? "", prices: model.prices)).tag(printing.productID)
            }
        }
        .pickerStyle(.inline)
        .labelsHidden()
    }

    private func priceText(_ price: ShownPrice) -> some View {
        Text(CardFacts.priceText(price))
            .fontWeight(.semibold)
            .monospacedDigit()
            .accessibilityIdentifier("card-panel-price")
    }

    // MARK: The counts

    @ViewBuilder private func counts(locked: Bool, printings: [ProductRecord]?) -> some View {
        let library = model.library, game = selection.gameID
        #if os(macOS)
        Color.clear.frame(height: Theme.lineGap * 2)
        if let deck = deckOnShow, let copies = deck.copies(library) {
            row("In this deck") {
                CountControl(count: locked ? nil : copies, label: "\(selection.name) in this deck", maximum: DeckRules.maxCount,
                             prefix: "deck-line-count", key: "", spoken: (remove: "Take one \(selection.name) off this deck",
                                                                           add: "Add one \(selection.name) to this deck"),
                             font: Theme.panelFont, isApart: true) { deck.changeSelected(by: $0 - copies, model: model) }
            }
        }
        #endif
        if let id = selection.productID {
            let rows = library.rows(game: game).filter { $0.productID == id }
            let sale = library.forSale(game: game).filter { $0.productID == id }
            let finishes = Self.finishes(selection, prices: model.prices, rows: rows, sale: sale)
            let owned = Dictionary(rows.map { ($0.finish, $0.count) }, uniquingKeysWith: +)
            let forSale = Dictionary(sale.map { ($0.finish, $0.count) }, uniquingKeysWith: +)
            #if os(iOS)
            rule
            #endif
            Group {
                ForEach(finishes, id: \.self) { finish in
                    #if os(iOS)
                    if finish != finishes.first { rule }
                    #endif
                    let count = owned[finish, default: 0]
                    row(Self.ownTitle(finish, of: finishes), identifier: "card-finish-\(finish)") {
                        CountControl(count: locked ? nil : count, label: Self.controlName(selection, finish), key: finish,
                                     font: Theme.panelFont, isApart: Self.controlsApart) {
                            library.addCopies($0 - count, game: game, key: PrintingKey(productID: id, finish: finish), name: selection.savedName)
                        }
                    }
                }
            }
            #if os(macOS)
            // The copies over all finishes.
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Owned")
            .accessibilityValue(locked ? "—" : String(CollectionRules.copies(rows)))
            .accessibilityIdentifier("card-panel-owned")
            #endif
            #if os(iOS)
            rule
            #endif
            ForEach(CardPanelRules.forSaleRows(finishes: finishes, owned: owned, forSale: forSale), id: \.finish) { line in
                let count = forSale[line.finish, default: 0]
                row(line.title) {
                    CountControl(count: locked ? nil : count, label: Self.controlName(selection, line.finish, forSale: true),
                                 maximum: owned[line.finish, default: 0], prefix: "sale", key: line.finish,
                                 font: Theme.panelFont, isApart: Self.controlsApart) {
                        library.addForSale($0 - count, game: game, key: PrintingKey(productID: id, finish: line.finish),
                                           name: selection.savedName)
                    }
                }
                #if os(iOS)
                rule
                #endif
            }
        } else {
            #if os(iOS)
            rule
            #endif
        }
        // A printing that left the catalog names no card to want.
        if !selection.cardKey.isEmpty { wantedRow(locked: locked, printings: printings) }
    }

    @ViewBuilder private func wantedRow(locked: Bool, printings: [ProductRecord]?) -> some View {
        let library = model.library, game = selection.gameID, key = selection.cardKey
        let count = library.wantedCount(game: game, cardKey: key)
        // The decks' part needs every printing: the copies owned of the card.
        let forDecks: String? = if !locked, let printings, let definition = Games.game(game) {
            WantedLine.decksText(key, decks: model.decksInPlay(game: game), sharing: library.sharing(game: game),
                                 owned: Self.ownedCopies(printings, rows: library.rows(game: game)),
                                 isBasic: DeckMaths.isBasic(game: definition, printings: [key: printings])(key),
                                 hasPrinting: true)
        } else { nil }
        row("Wanted", note: forDecks) {
            CountControl(count: locked ? nil : count, label: "wanted", prefix: "wanted", key: "",
                         spoken: (remove: "Want one fewer \(selection.name)", add: "Want one more \(selection.name)"),
                         font: Theme.panelFont, isApart: Self.controlsApart) {
                library.addWanted($0 - count, game: game, cardKey: key, name: selection.product?.cardName ?? selection.name)
            }
        }
    }

    private static var controlsApart: Bool {
        #if os(macOS)
        true
        #else
        false
        #endif
    }

    /// A name at the left, its control at the right; at the largest text sizes the control is under the name. The Mac: with a
    /// hairline under it.
    private func row(_ title: String, identifier: String? = nil, note: String? = nil,
                     @ViewBuilder control: () -> some View) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.lineGap))
                                                  : AnyLayout(HStackLayout(spacing: Theme.deckRowGap))
        return layout {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    #if os(macOS)
                    .foregroundStyle(Theme.body)
                    #endif
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier(identifier ?? "", isEnabled: identifier != nil)
                if let note {
                    Text(note)
                        .font(Theme.panelLineFont)
                        .foregroundStyle(Theme.muted)
                        .accessibilityIdentifier("wanted-for-decks")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            control()
        }
        #if os(macOS)
        .frame(minHeight: Theme.panelRowHeight)
        .overlay(alignment: .bottom) { Theme.ruleStrong.frame(height: 1).accessibilityHidden(true) }
        #endif
    }

    #if os(iOS)
    private var rule: some View {
        Theme.rule
            .frame(height: 1)
            .padding(.vertical, Theme.tableRowSpacing)
            .accessibilityHidden(true)
    }
    #endif

    // MARK: The buttons

    #if os(macOS)
    /// Printings and Card page; Add to deck where no deck is on show.
    private func buttons(_ printings: [ProductRecord]?, locked: Bool) -> some View {
        VStack(spacing: Theme.lineGap * 2) {
            HStack(spacing: Theme.lineGap * 2) {
                if let pick = pickPrinting {
                    let found = printings ?? []
                    Menu { printingItems(found, pick: pick) } label: { Text("Printings").lineLimit(1) }
                        .menuStyle(.button)
                        .menuIndicator(.hidden)
                        // A deck's row is a change of the file; elsewhere it is only what the panel shows.
                        .disabled(found.count < 2 || (!selection.offersPrintings && (deckLine == nil || locked)))
                        .help(found.isEmpty ? "" : "\(found.count) printings")
                        .accessibilityIdentifier("card-panel-printing")
                } else if deckOnShow == nil {
                    addToDeck(printings, locked: locked)
                }
                Button { openCardPage(selection.page) } label: { Text("Card page").lineLimit(1) }
                    .accessibilityIdentifier("card-panel-page")
            }
            if pickPrinting != nil, deckOnShow == nil { addToDeck(printings, locked: locked) }
        }
        .fontWeight(.semibold)
        .buttonStyle(FieldButtonStyle.quickAdd(fills: true))
    }

    @ViewBuilder private func addToDeck(_ printings: [ProductRecord]?, locked: Bool) -> some View {
        if let product = selection.product, GameSections.showsDecks(model.profile(of: selection.gameID)),
           let game = Games.game(selection.gameID) {
            // The card's kind, and with it a new deck's section, comes from all its printings.
            AddToDeckMenu(gameID: game.id, card: DeckCardToAdd(cardKey: selection.cardKey, name: product.cardName,
                                                               kind: model.deckKind(game: game, printings: printings ?? [product]),
                                                               productID: product.productID)) {
                Text("Add to deck").lineLimit(1)
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .disabled(locked || printings == nil)
        }
    }

    /// The selected row of the deck on show; nil for a search result, and for a row that is gone.
    private var deckLine: DeckCard? { deckOnShow?.selectedCard(model.library) }

    /// What "Printings" does: a deck's row gets the printing in the file, and the selection follows it; where a cell is a card
    /// the panel shows another one. Nil where a cell is one printing.
    private var pickPrinting: ((ProductRecord) -> Void)? {
        if selection.offersPrintings { return { choose(selection.showing($0)) } }
        guard let deck = deckOnShow else { return nil }
        guard let line = deckLine else { return { _ in } }
        return { model.library.setDeckPrinting($0.productID, game: deck.gameID, deck: deck.deckID, key: line.key) }
    }
    #else
    private func buttons(_ printings: [ProductRecord]?, locked: Bool) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Theme.lineGap * 2))
                                                  : AnyLayout(HStackLayout(spacing: Theme.lineGap * 2))
        let style = FieldButtonStyle(font: Theme.panelFont, fills: true)
        return layout {
            // The message after a change, and its Undo, would lie under the sheet.
            let step = model.library.undoName(game: selection.gameID)
            Button(step.map { "Undo \($0.menu)" } ?? "Undo", systemImage: "arrow.uturn.backward") { model.undo() }
                .buttonStyle(RoundButtonStyle())
                .disabled(step == nil)
                .accessibilityIdentifier("card-panel-undo")
            if let product = selection.product, GameSections.showsDecks(model.profile(of: selection.gameID)),
               let game = Games.game(selection.gameID) {
                // The card's kind, and with it a new deck's section, comes from all its printings.
                AddToDeckMenu(gameID: game.id, card: DeckCardToAdd(cardKey: selection.cardKey, name: product.cardName,
                                                                   kind: model.deckKind(game: game, printings: printings ?? [product]),
                                                                   productID: product.productID)) {
                    Text("Add to deck").lineLimit(1)
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(style)
                .disabled(locked || printings == nil)
            }
            Button { openCardPage(selection.page) } label: { Text("Card page").lineLimit(1) }
                .buttonStyle(style)
                .accessibilityIdentifier("card-panel-page")
        }
    }
    #endif

    // MARK: Pure parts

    /// The iPhone's row is named by its finish; the Mac's "Own", with the finish only where there are several.
    static func ownTitle(_ finish: String, of finishes: [String]) -> String {
        #if os(iOS)
        finish
        #else
        finishes.count > 1 ? "Own · \(finish)" : "Own"
        #endif
    }

    /// The printing's number, with the rarity where another printing of the card has the same number in the same set (Yu-Gi-Oh!).
    static func number(_ product: ProductRecord, among printings: [ProductRecord]) -> String {
        let isShared = printings.contains { $0.productID != product.productID && $0.groupID == product.groupID && $0.number == product.number }
        return isShared && !product.rarity.isEmpty ? [product.number, product.rarity].filter { !$0.isEmpty }.joined(separator: " · ") : product.number
    }

    /// What VoiceOver reads on a count's `−` and `+` ("Add one Dockside Lock-Up, Normal"), as on the lists' cells.
    static func controlName(_ selection: CardSelection, _ finish: String, forSale: Bool = false) -> String {
        "\(selection.name), \(finish)" + (forSale ? ", for sale" : "")
    }

    /// `21 · Rare · Creature`, without what the printing lacks.
    static func facts(_ product: ProductRecord) -> String {
        [product.number, product.rarity, product.cardType].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    static func printingName(_ product: ProductRecord, set: String) -> String {
        [set, product.number, product.rarity].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// A line of the printing menu.
    static func printingChoice(_ product: ProductRecord, set: String, prices: PriceTable) -> String {
        printingName(product, set: set) + " · " + CardFacts.priceText(prices.cheapest(game: product.gameID, productIDs: [product.productID]))
    }

    /// The finish lines of the card page (B5); a printing that left the catalog has at least the cell's.
    static func finishes(_ selection: CardSelection, prices: PriceTable, rows: [CollectionRow], sale: [SaleEntry]) -> [String] {
        let offered: [String] = if let product = selection.product {
            prices.prices(game: selection.gameID, productID: product.productID).map(\.finish)
        } else {
            [selection.finish].compactMap { $0 }
        }
        return CollectionRules.finishes(priced: offered, owned: rows.map(\.finish) + sale.map(\.finish))
    }

    /// The price of the cell's finish; the printing's cheapest where a cell is a card, or its pinned finish has none.
    static func price(_ selection: CardSelection, prices: PriceTable) -> ShownPrice? {
        guard let id = selection.product?.productID else { return nil }
        let own = selection.finish.flatMap { prices.shown(game: selection.gameID, key: PrintingKey(productID: id, finish: $0)) }
        if own == nil, selection.finish == nil || selection.offersPrintings {
            return prices.cheapest(game: selection.gameID, productIDs: [id])
        }
        return own
    }

    static func ownedCopies(_ printings: [ProductRecord], rows: [CollectionRow]) -> Int {
        let ids = Set(printings.map(\.productID))
        return CollectionRules.copies(rows.filter { ids.contains($0.productID) })
    }
}

#if os(iOS)
/// A symbol in a `raised` circle, a touch target: the sheet's Close and Undo. `isMain`: the inverted one.
struct RoundButtonStyle: ButtonStyle {
    var isMain = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.touchTarget) private var target

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .font(Theme.bodyFont)
            .foregroundStyle(isMain ? Theme.ground : isEnabled ? Theme.text : Theme.faint)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .frame(width: target, height: target)
            .background(isMain ? Theme.text : Theme.raised, in: Circle())
            .contentShape(Circle())
    }
}
#endif

/// A count control sends the count it shows ± 1. Two clicks before the next render would both send the same number, so the
/// step goes onto the library's current count.
extension UserLibrary {
    func addCopies(_ delta: Int, game: String, key: PrintingKey, name: String) {
        setCount(count(game: game, key: key) + delta, game: game, key: key, name: name)
    }

    func addForSale(_ delta: Int, game: String, key: PrintingKey, name: String) {
        setForSale(forSaleCount(game: game, key: key) + delta, game: game, key: key, name: name)
    }

    func addWanted(_ delta: Int, game: String, cardKey: String, name: String) {
        setWanted(wantedCount(game: game, cardKey: cardKey) + delta, game: game, cardKey: cardKey, name: name)
    }
}

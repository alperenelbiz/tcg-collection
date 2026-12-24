import SwiftUI

/// Where a card page opens: the game, the card, and optionally the printing shown first.
nonisolated struct CardTarget: Hashable, Sendable {
    let gameID: String
    let cardKey: String
    let startProductID: Int?
}

/// The page of one card: large picture, facts, prices of the shown printing, rules text, and every printing.
struct CardPageView: View {
    let cardKey: String
    let startProductID: Int?

    @Environment(AppModel.self) private var model
    /// Nil until the lookup has ended.
    @State private var printings: [ProductRecord]?
    @State private var setNames: [Int: String] = [:]
    @State private var shownID: Int?

    init(cardKey: String, startProductID: Int?) {
        self.cardKey = cardKey
        self.startProductID = startProductID
        _shownID = State(initialValue: startProductID)
    }

    private var shown: ProductRecord? {
        printings?.first { $0.productID == shownID } ?? printings?.first
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .cardPageBar(shown?.cardName ?? "")
            .task(id: cardKey) { await load() }
    }

    @ViewBuilder private var content: some View {
        if let printings, printings.isEmpty {
            EmptyMessage(sentence: "This card is not in the catalog.")
        } else if let shown, let game = Games.game(shown.gameID), let printings {
            CardPageScroll { width in layout(width: width, shown: shown, game: game, printings: printings) }
                .accessibilityIdentifier("card-page")
        } else {
            // A view with no content gets no lifecycle events, and the lookup starts from `task`.
            Color.clear
        }
    }

    @ViewBuilder private func layout(width: CGFloat, shown: ProductRecord, game: GameDefinition, printings: [ProductRecord]) -> some View {
        #if os(macOS)
        // In a narrow page the picture gives way, not the counts.
        let picture = min(max(width - Theme.pageMargin - Theme.pageDetailsMinWidth, Theme.pagePictureMinWidth), Theme.pagePictureWidth)
        HStack(alignment: .top, spacing: Theme.pageMargin) {
            CardImage(product: shown, size: .page).frame(width: picture)
            details(shown: shown, game: game, printings: printings)
                .frame(maxWidth: Theme.pageDetailsMaxWidth)
                .environment(\.pageIsWide, width - Theme.pageMargin - picture >= Theme.pageWideWidth)
        }
        #else
        VStack(alignment: .leading, spacing: Theme.pageGroupGap) {
            CardImage(product: shown, size: .page).frame(maxWidth: .infinity)
            details(shown: shown, game: game, printings: printings)
        }
        #endif
    }

    /// The card's name and facts, what the user owns, sells, wants and plays of it, its prices, its text, its printings.
    private func details(shown: ProductRecord, game: GameDefinition, printings: [ProductRecord]) -> some View {
        let finishes = model.prices.prices(game: game.id, productID: shown.productID)
        return VStack(alignment: .leading, spacing: Theme.pageGroupGap) {
            CardPageHeader(product: shown, setName: setNames[shown.groupID] ?? "", stats: CardFacts.stats(shown, game: game),
                           price: model.prices.cheapest(game: game.id, productIDs: [shown.productID]))
            // A new wanted entry saves the card's name (the title), not the printing's bracketed product name. What each
            // printing is names a pin on another printing.
            // The "Decks" block is card-level: the same on every printing's page (the kind from all the printings); only its
            // printing buttons and "Add to deck" use the printing on screen (A18).
            OwnedFinishes(gameID: game.id, productID: shown.productID, name: shown.name, offered: finishes.map(\.finish),
                          prices: finishes, wanted: (cardKey: cardKey, name: shown.cardName, printings: pinPrintings(printings, game: game),
                                                     owned: ownedCopies(printings, game: game),
                                                     isBasic: DeckMaths.isBasic(game: game, printings: [cardKey: printings])(cardKey)),
                          deckCard: DeckCardToAdd(cardKey: cardKey, name: shown.cardName,
                                                  kind: model.deckKind(game: game, printings: printings),
                                                  productID: shown.productID))
            // A39: the price history after the Decks block, before the rules text. One state per printing (`id`): the
            // finish picked on one printing is not carried to another.
            historyBlock(shown: shown, game: game, offered: finishes.map(\.finish))
                .id("\(game.id)|\(shown.productID)")
            if !shown.rulesText.isEmpty {
                VStack(alignment: .leading, spacing: Theme.pageHeadingGap) {
                    Text("Rules text").pageHeading()
                    // Selection is set on single texts only: on a container it takes the taps of the printing rows.
                    Text(shown.rulesText)
                        .font(Theme.bodyFont)
                        .foregroundStyle(Theme.body)
                        .lineSpacing(Theme.pageTextLineSpacing)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("card-rules-text")
                }
            }
            if printings.count > 1 { otherPrintings(printings, shown: shown, game: game) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The price history of the shown printing over the page's finish lines (the same lines as `OwnedFinishes`: the price
    /// table's finishes, then every owned or for-sale finish it does not list), with the copies owned per finish.
    private func historyBlock(shown: ProductRecord, game: GameDefinition, offered: [String]) -> some View {
        let library = model.library
        let rows = library.rows(game: game.id).filter { $0.productID == shown.productID }
        let sale = library.forSale(game: game.id).filter { $0.productID == shown.productID }
        let lines = CollectionRules.finishes(priced: offered, owned: rows.map(\.finish) + sale.map(\.finish))
        let owned = Dictionary(rows.map { ($0.finish, $0.count) }, uniquingKeysWith: +)
        return PriceHistoryView(gameID: game.id, productID: shown.productID, finishes: lines, owned: owned)
    }

    /// Each printing of the card as the pin line names it: set, number, rarity, and its first finish line (the price
    /// table's first finish, `Normal` when it has none).
    private func pinPrintings(_ printings: [ProductRecord], game: GameDefinition) -> [Int: PinPrinting] {
        Dictionary(printings.map { printing in
            (printing.productID,
             PinPrinting(set: setNames[printing.groupID] ?? "", number: printing.number, rarity: printing.rarity,
                         firstFinish: model.prices.prices(game: game.id, productID: printing.productID).first?.finish ?? "Normal"))
        }, uniquingKeysWith: { first, _ in first })
    }

    /// The copies owned of the card over all its printings and finishes, for the decks' part of its Wanted line.
    private func ownedCopies(_ printings: [ProductRecord], game: GameDefinition) -> Int {
        let ids = Set(printings.map(\.productID))
        return CollectionRules.copies(model.library.rows(game: game.id).filter { ids.contains($0.productID) })
    }

    private func otherPrintings(_ printings: [ProductRecord], shown: ProductRecord, game: GameDefinition) -> some View {
        // Copies owned per product, over its finishes.
        let owned = Dictionary(model.library.rows(game: game.id).map { ($0.productID, $0.count) }, uniquingKeysWith: +)
        return VStack(alignment: .leading, spacing: 0) {
            Text("Printings \(Text("\(printings.count)").fontWeight(.regular).foregroundStyle(Theme.faint))")
                .monospacedDigit()
                .pageHeading()
            ForEach(printings, id: \.productID) { printing in
                let isShown = printing.productID == shown.productID
                Button { shownID = printing.productID } label: {
                    PrintingRow(printing: printing, setName: setNames[printing.groupID] ?? "", owned: owned[printing.productID],
                                price: model.prices.cheapest(game: game.id, productIDs: [printing.productID]), isShown: isShown)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isShown ? .isSelected : [])
                .accessibilityIdentifier("printing-row-\(printing.productID)")
            }
        }
    }

    private func load() async {
        let store = model.reader, game = model.gameID, key = cardKey
        let found = (try? await store.printings(game: game, cardKey: key)) ?? []
        let sets = (try? await store.sets(game: game)) ?? []
        setNames = Dictionary(sets.map { ($0.groupID, $0.name) }, uniquingKeysWith: { first, _ in first })
        if shownID == nil || !found.contains(where: { $0.productID == shownID }) { shownID = found.first?.productID }
        printings = found
    }
}

// MARK: The parts of a card's pages

extension EnvironmentValues {
    /// A card page's rows stand on one line each; else what they hold is on two.
    @Entry var pageIsWide = false
}

/// The scrolling column of a card's page. `content` gets its width.
struct CardPageScroll<Content: View>: View {
    @ViewBuilder let content: (CGFloat) -> Content

    var body: some View {
        #if os(macOS)
        GeometryReader { page in scroll(width: max(page.size.width - 2 * Theme.pageMargin, 0)) }
        #else
        scroll(width: 0)
        #endif
    }

    private func scroll(width: CGFloat) -> some View {
        ScrollView {
            content(width)
                .padding(.horizontal, Theme.pageMargin)
                .padding(.top, Theme.pageTop)
                .padding(.bottom, Theme.pageMargin)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The page of a card or a printing that left the catalog: its saved name, one sentence, and the counts it still has.
struct GoneCardPage<Counts: View>: View {
    let name: String
    let sentence: String
    @ViewBuilder let counts: Counts

    var body: some View {
        CardPageScroll { _ in
            VStack(alignment: .leading, spacing: Theme.pageGroupGap) {
                VStack(alignment: .leading, spacing: Theme.lineGap) {
                    CardPageTitle(name: name)
                    Text(sentence)
                        .font(Theme.bodyFont)
                        .foregroundStyle(Theme.muted)
                }
                counts
            }
            .frame(maxWidth: Theme.pageDetailsMaxWidth, alignment: .leading)
        }
        .cardPageBar(name)
    }
}

private struct CardPageTitle: View {
    let name: String

    var body: some View {
        Text(name)
            .font(Theme.pageNameFont)
            .foregroundStyle(Theme.text)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("card-title")
    }
}

/// The name; set, number and rarity with the price; the stats in one line.
private struct CardPageHeader: View {
    let product: ProductRecord
    let setName: String
    let stats: [CardStat]
    let price: ShownPrice?

    @Environment(\.openURL) private var openURL
    @Environment(\.pageIsWide) private var isWide

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.lineGap) {
            CardPageTitle(name: product.cardName)
            HStack(alignment: .firstTextBaseline, spacing: Theme.deckRowGap) {
                Text(CardFacts.line(setName: setName, product: product))
                    .foregroundStyle(Theme.muted)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("card-facts-line")
                if !isWide { Spacer(minLength: 0) }
                if let price {
                    Text(CardFacts.priceText(price))
                        .fontWeight(.semibold)
                        .foregroundStyle(Theme.text)
                        .monospacedDigit()
                        .fixedSize()
                        .accessibilityIdentifier("card-price")
                }
                if isWide {
                    Spacer(minLength: 0)
                    link
                }
            }
            if let line = CardFacts.statsLine(cardType: product.cardType, stats: stats) {
                Text(line)
                    .foregroundStyle(Theme.muted)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("card-stats")
            }
            if !isWide { link }
        }
        .font(Theme.bodyFont)
    }

    private var link: some View {
        let url = URL(string: product.url)
        return Button("Open on TCGplayer") { if let url { openURL(url) } }
            .buttonStyle(QuietButtonStyle())
            .disabled(url == nil)
            .fixedSize()
            .accessibilityIdentifier("open-tcgplayer")
    }
}

/// Only a text, which lights up under the pointer. The iPhone: a touch target high, without the room it takes.
private struct QuietButtonStyle: ButtonStyle {
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .underline(hovering && isEnabled)
            .foregroundStyle(hovering && isEnabled ? Theme.text : Theme.muted)
            .opacity(configuration.isPressed ? 0.6 : isEnabled ? 1 : 0.4)
            #if os(iOS)
            .frame(minHeight: CountControl.height)
            .contentShape(Rectangle())
            .padding(.vertical, -Theme.pageLinkOverlap)
            #else
            .contentShape(Rectangle())
            #endif
            .onHover { hovering = $0 }
    }
}

/// A row of "Printings": its set, number and rarity, the copies owned, its price. The shown one on `selectedRow`.
private struct PrintingRow: View {
    let printing: ProductRecord
    let setName: String
    let owned: Int?
    let price: ShownPrice?
    let isShown: Bool

    @Environment(\.pageIsWide) private var isWide
    @State private var hovering = false

    var body: some View {
        Group {
            if isWide {
                HStack(spacing: Theme.deckRowGap) {
                    set
                    place
                    Spacer(minLength: 0)
                    count
                    amount
                }
            } else {
                VStack(spacing: 2) {
                    HStack(spacing: Theme.deckRowGap) {
                        set
                        Spacer(minLength: 0)
                        amount
                    }
                    HStack(spacing: Theme.deckRowGap) {
                        place
                        Spacer(minLength: 0)
                        count
                    }
                }
                .padding(.vertical, Theme.tableRowSpacing)
            }
        }
        .font(Theme.bodyFont)
        .monospacedDigit()
        .lineLimit(1)
        .frame(minHeight: Theme.pagePrintingHeight)
        .overlay(alignment: .bottom) { Theme.rule.frame(height: 1).accessibilityHidden(true) }
        .padding(.horizontal, Theme.pageRowInset)
        .background {
            if isShown || hovering {
                RoundedRectangle(cornerRadius: Theme.pictureRadius).fill(isShown ? Theme.selectedRow : Theme.surface)
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .padding(.horizontal, -Theme.pageRowInset)
    }

    private var set: some View {
        Text(setName)
            .fontWeight(isShown ? .semibold : nil)
            .foregroundStyle(isShown ? Theme.text : Theme.body)
    }

    private var place: some View {
        Text([printing.number, printing.rarity].filter { !$0.isEmpty }.joined(separator: " · "))
            .foregroundStyle(Theme.muted)
            // A long set is cut, not the number.
            .layoutPriority(1)
    }

    @ViewBuilder private var count: some View {
        if let owned {
            Text("×\(owned)")
                .foregroundStyle(Theme.muted)
                .fixedSize()
        }
    }

    private var amount: some View {
        Text(CardFacts.priceText(price))
            .foregroundStyle(isShown ? Theme.text : Theme.faint)
            .fixedSize()
    }
}

extension View {
    /// A card page's ground and its bar: Back alone. The title stays the window's (Mission Control, the Window menu).
    func cardPageBar(_ title: String) -> some View {
        background { Theme.ground.ignoresSafeArea() }
            .navigationTitle(title)
            .toolbar(removing: .title)
            #if os(macOS)
            .toolbarBackground(Theme.ground, for: .windowToolbar)
            .toolbarBackgroundVisibility(.visible, for: .windowToolbar)
            #else
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.ground, for: .navigationBar)
            .toolbarBackgroundVisibility(.visible, for: .navigationBar)
            #endif
    }

    /// The heading of a card page's group, on a hairline.
    func pageHeading() -> some View {
        font(Theme.sectionFont)
            .foregroundStyle(Theme.text)
            .frame(maxWidth: .infinity, minHeight: Theme.pageHeadingHeight, alignment: .leading)
            .overlay(alignment: .bottom) { Theme.ruleStrong.frame(height: 1).accessibilityHidden(true) }
    }

    fileprivate func pageRow() -> some View {
        frame(maxWidth: .infinity, minHeight: Theme.pageRowHeight, alignment: .leading)
            .overlay(alignment: .bottom) { Theme.rule.frame(height: 1).accessibilityHidden(true) }
    }
}

extension FieldButtonStyle {
    /// A button in a card page's row: as high as the steppers beside it.
    static var cardPage: FieldButtonStyle {
        #if os(macOS)
        .quickAdd(height: Theme.quickAddStepHeight)
        #else
        FieldButtonStyle()
        #endif
    }
}

extension CountControl {
    /// The panel's stepper on the Mac; one field on the iPhone.
    fileprivate static var isApartOnPages: Bool {
        #if os(macOS)
        true
        #else
        false
        #endif
    }
}

/// What the user owns and has for sale of one product, and how to change it (B5): "In your collection: N" (`card-owned`, N
/// over every finish of the product), then a row per finish: its name, its price ("No price" when it has none; none at all
/// when `prices` is nil), its Own and For sale controls (`count-…-<finish>`, `sale-…-<finish>`; the second's `+` is off at the
/// owned count). The finishes are `offered` (the price table's, or `Normal` when there are none) and then every owned or
/// for-sale finish that `offered` does not list. Under them, for a card of the catalog, its Wanted row (`WantedLine`), whose
/// pin is this product and its first finish line, and its decks.
/// While the library refuses changes of the game, no number is shown (`—`), the controls are off, and one muted line
/// under them says why (`card-counts-locked`): the game's own problem, or "Reading your collection…".
struct OwnedFinishes: View {
    let gameID: String
    let productID: Int
    /// Saved in a new row: what a reader of the file sees, and what the Collection shows if the product leaves the catalog.
    let name: String
    let offered: [String]
    /// The price table's prices of the product; nil for a page without a price column (a product not in the catalog).
    let prices: [FinishPrice]?
    /// The card of the page, for its Wanted line: its key, the name a new entry saves, each of its printings as the pin
    /// line names it (by product id), the copies owned over all its printings and whether it is a basic card (for the
    /// decks' part). Nil: no Wanted line (a printing that left the catalog).
    var wanted: (cardKey: String, name: String, printings: [Int: PinPrinting], owned: Int, isBasic: Bool)? = nil
    /// The card of the page, for its "Decks" block (`DeckLines`). Nil: no block (a printing that left the catalog).
    var deckCard: DeckCardToAdd? = nil

    @Environment(AppModel.self) private var model
    @Environment(\.pageIsWide) private var isWide

    var body: some View {
        let library = model.library
        // A refused file reads as no rows: its counts are not known, so none is shown (not a false 0).
        let locked = library.countsLocked(game: gameID)
        let rows = library.rows(game: gameID).filter { $0.productID == productID }
        let sale = library.forSale(game: gameID).filter { $0.productID == productID }
        let finishes = CollectionRules.finishes(priced: offered, owned: rows.map(\.finish) + sale.map(\.finish))
        VStack(alignment: .leading, spacing: Theme.pageGroupGap) {
            VStack(alignment: .leading, spacing: 0) {
                let copies = Text(locked == nil ? String(CollectionRules.copies(rows)) : "—").fontWeight(.regular).foregroundStyle(Theme.faint)
                Text("In your collection: \(copies)")
                    .monospacedDigit()
                    .accessibilityIdentifier("card-owned")
                    .pageHeading()
                ForEach(finishes, id: \.self) { finish in
                    let key = PrintingKey(productID: productID, finish: finish)
                    row(finish, count: CollectionRules.count(rows, for: key), forSale: sale.first { $0.key == key }?.count ?? 0,
                        locked: locked != nil)
                }
                .disabled(locked != nil)
                // The pin of "Want this printing": this product and its first finish line (the price table's first finish,
                // `Normal` when it has none). The page has no selected finish.
                if let wanted, let first = finishes.first {
                    WantedLine(gameID: gameID, cardKey: wanted.cardKey, name: wanted.name,
                               pin: PrintingKey(productID: productID, finish: first), printings: wanted.printings,
                               owned: wanted.owned, isBasic: wanted.isBasic)
                }
                if let locked { CountsLockedLine(text: locked).padding(.top, Theme.pageHeadingGap) }
            }
            // G7: the "Decks" block (its lines, the sharing line, "Add to deck") only with the player role.
            if let deckCard, GameSections.showsDecks(model.profile(of: gameID)) {
                DeckLines(gameID: gameID, card: deckCard, owned: wanted?.owned ?? 0, isBasic: wanted?.isBasic ?? false)
            }
        }
    }

    /// One line, or the name and the price over the two controls.
    @ViewBuilder private func row(_ finish: String, count: Int, forSale: Int, locked: Bool) -> some View {
        let own = control("Own") {
            CountControl(count: locked ? nil : count, label: finish, isApart: CountControl.isApartOnPages) {
                model.library.addCopies($0 - count, game: gameID, key: PrintingKey(productID: productID, finish: finish), name: name)
            }
        }
        let sell = control("For sale") {
            CountControl(count: locked ? nil : forSale, label: "\(finish) for sale", maximum: count, prefix: "sale", key: finish,
                         isApart: CountControl.isApartOnPages) {
                model.library.addForSale($0 - forSale, game: gameID, key: PrintingKey(productID: productID, finish: finish), name: name)
            }
        }
        Group {
            if isWide {
                HStack(spacing: Theme.pageMargin) {
                    title(finish)
                    own
                    sell
                }
            } else {
                VStack(spacing: Theme.lineGap) {
                    title(finish)
                    HStack(spacing: 0) {
                        own
                        Spacer(minLength: Theme.lineGap)
                        sell
                    }
                }
                .padding(.vertical, Theme.pageHeadingGap)
            }
        }
        .font(Theme.bodyFont)
        .pageRow()
    }

    private func title(_ finish: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.deckRowGap) {
            Text(finish)
                .foregroundStyle(Theme.body)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("card-finish-\(finish)")
            Spacer(minLength: 0)
            if let prices {
                let price = prices.first { $0.finish == finish }?.price.shown
                Text(price.map { CardFacts.priceText($0) } ?? "No price")
                    .foregroundStyle(price == nil ? Theme.muted : Theme.text)
                    .monospacedDigit()
                    .fixedSize()
            }
        }
    }

    private func control(_ title: String, @ViewBuilder _ control: () -> CountControl) -> some View {
        HStack(spacing: Theme.pageHeadingGap) {
            Text(title)
                .foregroundStyle(Theme.muted)
                .fixedSize()
            control()
        }
    }
}

/// Why the count controls of a page are off (`UserLibrary.countsLocked`): one muted line under them.
struct CountsLockedLine: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Theme.lineFont)
            .foregroundStyle(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("card-counts-locked")
    }
}

/// A card's Wanted line (C2, C6), under the finish lines of its page: "Wanted" and one `CountControl` for the card
/// (`wanted-minus`, `wanted-value`, `wanted-plus`, read "Want one fewer" / "Want one more"; `−` at 1 takes the card and its
/// pin off the list), and from a count of 1 the pin, so it can be seen and cleared from any page of the card:
/// - no pin: "Want this printing" (`wanted-pin`) pins `pin`, the printing on screen with its first finish line;
/// - pinned to `pin`: "Any printing" (`wanted-pin`) takes the pin away;
/// - pinned to another printing or finish: one muted line (`wanted-pinned`, `pinnedText`) that names the pinned printing,
///   then "Want this printing" (`wanted-pin`, moves the pin here) and "Any printing" (`wanted-unpin`, clears it).
/// `pin` nil (a card not in the catalog): nothing to pin; a pin the entry still has is named and can be cleared. A new
/// entry saves `name`. While the game cannot change: no number (`—`), no pin, the control off; the page's locked line
/// says why. The control is the hand-added count only (A24); under "Wanted", when the active decks miss the card, "+ <n> for
/// decks" (`wanted-for-decks`; `WantedList.forDecks` from the library's decks and sharing answers and the
/// page's `owned` and `isBasic`), never on the page of a card without a printing (`hasPrinting` false, final fix A3).
struct WantedLine: View {
    let gameID: String
    let cardKey: String
    let name: String
    let pin: PrintingKey?
    /// Each printing of the card as the pin line names it, by product id.
    var printings: [Int: PinPrinting] = [:]
    /// The copies owned of the card over all its printings, and whether it is a basic card: for the decks' part.
    var owned: Int = 0
    var isBasic: Bool = false
    /// False on the page of a card without a printing (`UnknownCardPage`): no decks' part there (final fix A3).
    var hasPrinting: Bool = true

    @Environment(AppModel.self) private var model

    var body: some View {
        let library = model.library
        let locked = library.countsLocked(game: gameID) != nil
        let entry = library.wanted(game: gameID).first { $0.cardKey == cardKey }
        let count = entry?.count ?? 0
        // The pin choices need a count (an entry) and a game that can change.
        let pinned = locked || count == 0 ? nil : entry?.pin
        let offersPin = !locked && count > 0
        let forDecks = locked ? nil : Self.decksText(cardKey, decks: model.decksInPlay(game: gameID),
                                                     sharing: library.sharing(game: gameID), owned: owned, isBasic: isBasic,
                                                     hasPrinting: hasPrinting)
        let pinChoice: (title: String, key: PrintingKey?)? = if offersPin, let pin, pinned == nil || pinned == pin {
            (pinned == pin ? "Any printing" : "Want this printing", pinned == pin ? nil : pin)
        } else { nil }
        VStack(alignment: .leading, spacing: Theme.pageHeadingGap) {
            // One row when it fits the column, else the pin button goes under it, whole.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.deckRowGap) {
                    title(forDecks: forDecks)
                    if let pinChoice { pinButton(pinChoice.title, to: pinChoice.key, identifier: "wanted-pin") }
                    control(count: count, locked: locked)
                }
                VStack(alignment: .leading, spacing: Theme.pageHeadingGap) {
                    HStack(spacing: Theme.deckRowGap) {
                        title(forDecks: forDecks)
                        control(count: count, locked: locked)
                    }
                    if let pinChoice { pinButton(pinChoice.title, to: pinChoice.key, identifier: "wanted-pin") }
                }
            }
            if let pinned, pinned != pin {
                // It names set, number and rarity: it wraps rather than cut.
                Text(Self.pinnedText(pinned, shown: pin, printings: printings))
                    .font(Theme.lineFont)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("wanted-pinned")
                HStack(spacing: Theme.pageHeadingGap) {
                    if let pin { pinButton("Want this printing", to: pin, identifier: "wanted-pin") }
                    pinButton("Any printing", to: nil, identifier: "wanted-unpin")
                }
            }
        }
        .padding(.vertical, Theme.lineGap)
        .font(Theme.bodyFont)
        .pageRow()
        .disabled(locked)
    }

    private func title(forDecks: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Wanted")
                .foregroundStyle(Theme.body)
            if let forDecks {
                Text(forDecks)
                    .font(Theme.lineFont)
                    .foregroundStyle(Theme.muted)
                    .accessibilityIdentifier("wanted-for-decks")
            }
        }
        .lineLimit(1)
        .fixedSize()
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func control(count: Int, locked: Bool) -> some View {
        CountControl(count: locked ? nil : count, label: "wanted", prefix: "wanted", key: "",
                     spoken: (remove: "Want one fewer", add: "Want one more"), isApart: CountControl.isApartOnPages) {
            model.library.addWanted($0 - count, game: gameID, cardKey: cardKey, name: name)
        }
    }

    /// "+ 2 for decks" beside the control; nil when the decks miss none.
    static func forDecksText(_ forDecks: Int) -> String? {
        forDecks > 0 ? "+ \(forDecks) for decks" : nil
    }

    /// The decks' part beside the control (`forDecksText` of `WantedList.forDecks`). Final fix A3: a card without a printing
    /// (`UnknownCardPage`) has none, whatever the decks use: its owned copies cannot be known.
    static func decksText(_ cardKey: String, decks: [Deck], sharing: [String: Bool], owned: Int, isBasic: Bool,
                          hasPrinting: Bool) -> String? {
        guard hasPrinting else { return nil }
        return forDecksText(WantedList.forDecks(cardKey, decks: decks, sharing: sharing, owned: owned, isBasic: isBasic))
    }

    /// What the pin line says of `pinned`, seen from the printing `shown` (nil: the page of a card that left the catalog):
    /// - another finish of the product shown: "Pinned to <finish> of this printing";
    /// - another printing: "Pinned to <set> · <number> · <rarity>" (a part the product lacks is left out), then
    ///   " · <finish>" when the pinned finish is not that printing's first finish line; "Pinned to another printing" when
    ///   it has none of them;
    /// - a product that is not a printing of the card any more: "Pinned to a printing that left the catalog".
    static func pinnedText(_ pinned: PrintingKey, shown: PrintingKey?, printings: [Int: PinPrinting]) -> String {
        if let shown, pinned.productID == shown.productID { return "Pinned to \(pinned.finish) of this printing" }
        guard let printing = printings[pinned.productID] else { return "Pinned to a printing that left the catalog" }
        var parts = [printing.set, printing.number, printing.rarity].filter { !$0.isEmpty }
        if parts.isEmpty { return "Pinned to another printing" }
        if pinned.finish != printing.firstFinish { parts.append(pinned.finish) }
        return "Pinned to " + parts.joined(separator: " · ")
    }

    private func pinButton(_ title: String, to key: PrintingKey?, identifier: String) -> some View {
        Button(title) { model.library.setPin(key, game: gameID, cardKey: cardKey) }
            .buttonStyle(FieldButtonStyle.cardPage)
            .fixedSize()
            .accessibilityIdentifier(identifier)
    }
}

/// A card's "Decks" block (D10), under its Wanted line: "Decks", then one line per (deck, section) that holds the card
/// (`DeckPage.cardLines`: deck order, then the format's section order): the deck's name, the section's name in `muted`, a
/// `CountControl` (`deck-line-…-<deckID>-<section>`; `−` at 1 takes the card out of that section, `+` is off at 999 or
/// more); then the menu "Add to deck" (`card-add-to-deck`): every deck of the game (one copy to the card's default
/// section, also for a deck that holds it already) and, after a divider, "New Deck…" (the New Deck sheet; after Create the
/// card is added to the new deck). With no deck in the game, the heading and the menu. Card-level: the same on every printing's page,
/// except for the printing (A18): "Add to deck" and the new deck save the page's printing on a line new in its section, and
/// each line has one button (`deck-line-printing-<deckID>-<section>`) says "Use this printing" (stores
/// the page's printing on the line) or, when the line's stored printing is the page's, "Any printing" (clears it).
/// Under the lines, above "Add to deck", the sharing line (E7, `DeckPage.sharingLine`) when 2 or more active decks use the
/// card: pending, "Decision pending" (`card-sharing`, `muted`) with "Share" (`card-sharing-share`, writes true) and "Buy
/// more" (`card-sharing-buy`, false); answered, "Shared between decks" / "Bought for each deck" with "Change"
/// (`card-sharing-change`, the other answer).
/// While the game cannot change: no numbers (`—`), everything off; the page's locked line says why.
struct DeckLines: View {
    let gameID: String
    let card: DeckCardToAdd
    /// The copies owned of the card over all its printings, and whether it is a basic card: for the sharing line.
    var owned: Int = 0
    var isBasic: Bool = false

    @Environment(AppModel.self) private var model
    @Environment(\.pageIsWide) private var isWide

    var body: some View {
        let library = model.library
        let locked = library.countsLocked(game: gameID) != nil
        let game = Games.game(gameID) ?? Games.all[0]
        let decks = model.decksInPlay(game: gameID)
        let lines = DeckPage.cardLines(decks: decks, cardKey: card.cardKey, game: game)
        VStack(alignment: .leading, spacing: 0) {
            Text("Decks").pageHeading()
            ForEach(lines) { line in
                row(line, locked: locked)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("deck-line-\(line.id)")
            }
            let need = WantedList.need(card.cardKey, decks: decks, sharing: library.sharing(game: gameID), owned: owned,
                                       isBasic: isBasic)
            if let sharing = DeckPage.sharingLine(need) {
                sharingLine(sharing)
            }
            AddToDeckMenu(gameID: gameID, card: card)
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(FieldButtonStyle.cardPage)
                .fixedSize()
                .padding(.top, Theme.deckRowGap)
        }
        .font(Theme.bodyFont)
        .disabled(locked)
    }

    /// The deck's name and the section's, the printing button, the control; in a narrow page the button stands under them, so
    /// the deck's name has the room.
    @ViewBuilder private func row(_ line: DeckCardLine, locked: Bool) -> some View {
        let names = HStack(alignment: .firstTextBaseline, spacing: Theme.pageHeadingGap) {
            Text(line.deckName)
                .foregroundStyle(Theme.body)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(line.deckName)
                .accessibilityIdentifier("deck-line-name-\(line.id)")
            Text(line.sectionName)
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .fixedSize()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        let control = CountControl(count: locked ? nil : line.count, label: "\(line.deckName), \(line.sectionName)",
                                   maximum: DeckRules.maxCount, prefix: "deck-line", key: line.id, isApart: CountControl.isApartOnPages) {
            step(by: $0 - line.count, line: line)
        }
        Group {
            if isWide {
                HStack(spacing: Theme.deckRowGap) {
                    names
                    if let page = card.productID { printingButton(line, page: page) }
                    control
                }
            } else {
                VStack(alignment: .leading, spacing: Theme.lineGap) {
                    HStack(spacing: Theme.deckRowGap) {
                        names
                        control
                    }
                    if let page = card.productID { printingButton(line, page: page) }
                }
                .padding(.vertical, Theme.lineGap)
            }
        }
        .pageRow()
    }

    /// One row when it fits the column, else the buttons under the text.
    private func sharingLine(_ line: SharingLine) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.pageHeadingGap) {
                sharingText(line)
                Spacer(minLength: 0)
                sharingButtons(line)
            }
            VStack(alignment: .leading, spacing: Theme.lineGap) {
                sharingText(line)
                HStack(spacing: Theme.pageHeadingGap) { sharingButtons(line) }
            }
        }
        .padding(.vertical, Theme.lineGap)
        .pageRow()
    }

    private func sharingText(_ line: SharingLine) -> some View {
        Text(line.text)
            .foregroundStyle(Theme.muted)
            .lineLimit(1)
            .fixedSize()
            .accessibilityIdentifier("card-sharing")
    }

    /// The answer a click writes is the one the button said at render ("Change": the other one of the answer shown).
    @ViewBuilder private func sharingButtons(_ line: SharingLine) -> some View {
        switch line {
        case .pending:
            sharingButton("Share", shared: true, identifier: "card-sharing-share")
            sharingButton("Buy more", shared: false, identifier: "card-sharing-buy")
        case .shared, .each:
            sharingButton("Change", shared: line == .each, identifier: "card-sharing-change")
        }
    }

    private func sharingButton(_ title: String, shared: Bool, identifier: String) -> some View {
        Button(title) { model.library.setShared([card.cardKey: shared], game: gameID) }
            .buttonStyle(FieldButtonStyle.cardPage)
            .fixedSize()
            .accessibilityIdentifier(identifier)
    }

    /// A18: "Any printing" when the line is stored on the page's printing (clears it, also a value this build cannot read),
    /// else "Use this printing" (stores it). It keeps its width.
    private func printingButton(_ line: DeckCardLine, page: Int) -> some View {
        let choice = DeckPage.printingChoice(stored: line.productID, page: page)
        let key = DeckCardKey(cardKey: card.cardKey, section: line.section)
        return Button(choice.title) {
            // What the button said at render, and only while the line still holds what it saw then (fix round 2).
            let library = model.library
            let current = library.deck(game: gameID, id: line.deckID)?.cards.first { $0.key == key }?.productID
            guard let target = DeckPage.printingToApply(choice, current: current) else { return }
            library.setDeckPrinting(target, game: gameID, deck: line.deckID, key: key)
        }
        .buttonStyle(FieldButtonStyle.cardPage)
        .fixedSize()
        .accessibilityIdentifier("deck-line-printing-\(line.id)")
    }

    /// As on the deck page: the step goes onto the deck's current count of the card in that section, so two clicks before
    /// the next render both count; 0 takes the card out of the section.
    private func step(by delta: Int, line: DeckCardLine) {
        model.library.changeDeck(game: gameID, id: line.deckID) { deck in
            guard let now = deck.cards.first(where: { $0.cardKey == card.cardKey && $0.section == line.section }) else { return deck }
            return DeckRules.setting(deck, count: now.count + delta, cardKey: card.cardKey, name: now.name, section: line.section)
        }
    }
}

/// "Add to deck" (A78): each deck of the game is a submenu of its format's sections, and a click adds one copy to that
/// section, on `card`'s printing when the line is new there; then "New Deck…". `label` is how the button looks.
struct AddToDeckMenu<Label: View>: View {
    let gameID: String
    let card: DeckCardToAdd
    @ViewBuilder let label: Label
    @Environment(AppModel.self) private var model

    var body: some View {
        let game = Games.game(gameID) ?? Games.all[0], decks = model.decksInPlay(game: gameID)
        Menu {
            ForEach(decks) { deck in
                Menu(deck.name) {
                    ForEach(game.format(deck.format).sections) { section in
                        Button(section.name) {
                            model.library.changeDeck(game: gameID, id: deck.id) {
                                DeckRules.addingOne($0, cardKey: card.cardKey, name: card.name, section: section.id,
                                                    productID: card.productID)
                            }
                        }
                        .accessibilityIdentifier("card-add-to-deck-\(deck.id)-\(section.id)")
                    }
                }
                .accessibilityIdentifier("card-add-to-deck-\(deck.id)")
            }
            if !decks.isEmpty { Divider() }
            Button("New Deck…") { model.openNewDeck(game: gameID, card: card) }
                .accessibilityIdentifier("card-add-to-deck-new")
        } label: {
            label
        }
        .accessibilityIdentifier("card-add-to-deck")
    }
}

extension AddToDeckMenu where Label == Text {
    init(gameID: String, card: DeckCardToAdd) {
        self.init(gameID: gameID, card: card) { Text("Add to deck") }
    }
}

/// One printing of a card as the pin line names it (`WantedLine.pinnedText`).
nonisolated struct PinPrinting: Equatable, Sendable {
    let set: String
    let number: String
    let rarity: String
    /// The printing's first finish line on its page: the price table's first finish, `Normal` when it has none.
    let firstFinish: String
}

import Foundation
import Testing
@testable import TCGCollection2

@MainActor struct CardPanelTests {
    private let old = product(id: 1, groupID: 10, name: "Twin", number: "7", rarity: "Rare", cardType: "Unit")
    private let new = product(id: 2, groupID: 20, name: "Twin (Alternate Art)", number: "7a", rarity: "Epic", cardType: "Unit")
    private let sets = [SetRecord(groupID: 10, gameID: "riftbound", name: "First", abbreviation: "", publishedOn: nil),
                        SetRecord(groupID: 20, gameID: "riftbound", name: "Second", abbreviation: "", publishedOn: nil)]

    private func cell(_ product: ProductRecord, finish: String? = nil, offersPrintings: Bool = false) -> CardSelection {
        CardSelection(id: "\(product.productID)", product: product, cardKey: product.searchKey, name: product.name,
                      finish: finish, offersPrintings: offersPrintings)
    }

    private let gone = CardSelection(id: "gone", unknownPrinting: UnknownPrinting(
        gameID: "riftbound", key: PrintingKey(productID: 999, finish: "Foil"), name: "Old Promo"))

    private var prices: PriceTable {
        get throws {
            let table = PriceTable()
            let price = { (amount: Double) in Price(market: amount, low: nil, mid: nil, high: nil) }
            let folder = tempDir()
            try table.replace("riftbound", with: GamePrices(day: "2026-01-02", finishes: ["Normal", "Foil"], rows: [
                1: [0: price(2), 1: price(5)], 2: [1: price(9)], 999: [1: price(100)]]),
                              paths: AppPaths(root: folder))
            return table
        }
    }

    // MARK: The read

    @Test func aReadOvertakenByANewerSelectionStoresNothing() async {
        let read = CardPanelRead(), other = product(id: 3, name: "Other")
        await read.read(cell(old)) {
            await read.read(self.cell(other)) { ([other], self.sets) }
            return ([self.new, self.old], self.sets)
        }
        #expect(read.printings(of: cell(old)) == nil)
        #expect(read.printings(of: cell(other)) == [other])
    }

    /// For a moment the panel shows the next card while the last one's printings are still here: they are not that card's.
    @Test func thePrintingsOfTheLastCardAreNotTheNextOnes() async {
        let read = CardPanelRead(), other = product(id: 3, name: "Other")
        await read.read(cell(old)) { ([self.new, self.old], self.sets) }
        #expect(read.printings(of: cell(old)) == [new, old])
        #expect(read.setNames[10] == "First")
        #expect(read.printings(of: cell(other)) == nil)
        struct Unreadable: Error {}
        await read.read(cell(other)) { throw Unreadable() }
        #expect(read.printings(of: cell(other)) == nil)
    }

    @Test func theCatalogIsNotAskedForAPrintingThatLeftIt() async {
        let read = CardPanelRead()
        await read.read(gone) {
            Issue.record("asked")
            return ([], [])
        }
        #expect(read.printings(of: gone) == nil)
    }

    @Test func thePrintingsComeFromTheStore() async throws {
        let store = try await filledStore(), read = CardPanelRead()
        let card = try #require(try await store.search(game: "yu-gi-oh", text: "swiftwind", filter: CardFilter(), limit: 1).first)
        let selection = CardSelection(id: card.id, product: card.cover, cardKey: card.id, name: card.name, finish: nil,
                                      offersPrintings: true)
        await read.read(selection, reader: store)
        #expect(read.printings(of: selection)?.count == 2)
    }

    // MARK: What it shows

    /// Not the newest printing of the card, and that printing's own prices.
    @Test func thePanelShowsTheCellsPrinting() throws {
        let prices = try prices
        #expect(CardPanel.price(cell(old, finish: "Foil"), prices: prices)?.amount == 5)
        #expect(CardPanel.price(cell(old), prices: prices)?.amount == 2)
        #expect(CardPanel.price(cell(new), prices: prices)?.amount == 9)
        #expect(CardPanel.finishes(cell(old), prices: prices, rows: [], sale: []) == ["Normal", "Foil"])
        #expect(CardPanel.finishes(cell(new), prices: prices, rows: [], sale: []) == ["Foil"])
        #expect(CardPanel.printingName(new, set: "Second") == "Second · 7a · Epic")
    }

    /// A Collection cell without a price says so; a wanted card's pin falls back to its printing's cheapest finish, as its
    /// cell does.
    @Test func aFinishWithoutAPrice() throws {
        let prices = try prices
        #expect(CardPanel.price(cell(new, finish: "Normal"), prices: prices) == nil)
        #expect(CardPanel.price(cell(new, finish: "Normal", offersPrintings: true), prices: prices)?.amount == 9)
    }

    @Test func aPrintingThatLeftTheCatalogHasItsSavedName() throws {
        #expect(gone.name == "Old Promo")
        #expect(CardPanel.price(gone, prices: try prices) == nil, "the price of a product the catalog lacks")
        #expect(CardPanel.finishes(gone, prices: try prices, rows: [], sale: []) == ["Foil"])
    }

    @Test func theFactsLeaveOutWhatIsMissing() {
        #expect(CardPanel.facts(product(number: "21", rarity: "Rare")) == "21 · Rare")
        #expect(CardPanel.facts(product(number: "21", rarity: "Rare", cardType: "Unit")) == "21 · Rare · Unit")
        #expect(CardPanel.facts(product()) == "")
    }

    @Test func theCopiesOfACardAreCountedOverItsPrintings() {
        let rows = [(1, "Normal"), (2, "Foil"), (3, "Normal")].map {
            CollectionRow(productID: $0.0, finish: $0.1, count: 2, condition: "", name: "")
        }
        #expect(CardPanel.ownedCopies([old, new], rows: rows) == 4)
    }

    #if os(macOS)
    /// As wide as the panel where there is height; else smaller in its shape, and never nothing.
    @Test func thePictureLeavesRoomInALowPanel() {
        let ratio = PictureSize.page.aspectRatio
        #expect(CardPanel.pictureSize(in: CGSize(width: 304, height: 846)).width == 272)
        let low = CardPanel.pictureSize(in: CGSize(width: 304, height: 396))
        #expect(abs(low.height - (396 - Theme.panelUnderPicture)) < 0.01 && abs(low.width / low.height - ratio) < 0.001)
        #expect(CardPanel.pictureSize(in: CGSize(width: 304, height: 100)).height == Theme.panelPictureMinHeight)
        #expect(CardPanel.pictureSize(in: .zero).width == 0)
    }

    @Test func theOwnRowsAreNamedByTheirFinish() {
        #expect(CardPanel.ownTitle("Foil", of: ["Foil"]) == "Own")
        #expect(CardPanel.ownTitle("Foil", of: ["Normal", "Foil"]) == "Own · Foil")
    }
    #endif

    /// Two printings of a Yu-Gi-Oh! card differ only in their rarity.
    @Test func theRarityIsSaidWhereTheNumberDoesNotTell() {
        #expect(CardPanel.number(old, among: [new, old]) == "7")
        let twin = product(id: 4, groupID: 10, name: "Twin (Secret Rare)", number: "7", rarity: "Secret", cardType: "Unit")
        #expect(CardPanel.number(old, among: [twin, old]) == "7 · Rare")
        #expect(CardPanel.number(old, among: []) == "7")
    }

    /// What VoiceOver reads on a control names the card: the list beside the panel has controls too.
    @Test func theControlsNameTheCard() {
        #expect(CardPanel.controlName(gone, "Foil") == "Old Promo, Foil")
        #expect(CardPanel.controlName(gone, "Foil", forSale: true) == "Old Promo, Foil, for sale")
    }
}

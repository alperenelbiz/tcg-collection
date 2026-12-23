import Testing
@testable import TCGCollection2

struct CardSelectionTests {
    private func rows(_ finishes: [String], owned: [String: Int] = [:], forSale: [String: Int] = [:]) -> [ForSaleRow] {
        CardPanelRules.forSaleRows(finishes: finishes, owned: owned, forSale: forSale)
    }

    @Test func oneOwnedFinishOrNoneHasOneForSaleRow() {
        #expect(rows(["Normal", "Foil"]) == [ForSaleRow(title: "For sale", finish: "Normal")])
        #expect(rows(["Normal", "Foil"], owned: ["Foil": 2]) == [ForSaleRow(title: "For sale", finish: "Foil")])
        #expect(rows([]) == [])
    }

    @Test func severalOwnedFinishesHaveARowEach() {
        #expect(rows(["Normal", "Foil", "Etched"], owned: ["Normal": 1, "Foil": 2])
                == [ForSaleRow(title: "For sale · Normal", finish: "Normal"), ForSaleRow(title: "For sale · Foil", finish: "Foil")])
    }

    /// A finish for sale is never without its row, whatever is owned.
    @Test func aFinishForSaleKeepsItsRow() {
        #expect(rows(["Normal", "Foil"], owned: ["Normal": 1], forSale: ["Foil": 1]).map(\.finish) == ["Normal", "Foil"])
    }

    @Test func anotherPrintingKeepsTheCell() {
        let cell = CardSelection(id: "twin", product: product(id: 1, name: "Twin"), cardKey: "twin", name: "Twin",
                                 finish: "Foil", offersPrintings: true)
        let other = cell.showing(product(id: 2, name: "Twin (Borderless)"))
        #expect(other.id == cell.id)
        #expect(other.productID == 2)
        #expect(other.finish == nil)
        #expect(other.page == .card(CardTarget(gameID: "riftbound", cardKey: "twin", startProductID: 2)))
    }
}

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

    // MARK: Following the cell

    private func cell(_ id: String = "twin", printing: Int) -> CardSelection {
        CardSelection(id: id, product: product(id: printing, name: "Twin"), cardKey: "twin", name: "Twin", finish: nil,
                      offersPrintings: true)
    }

    @Test func aSelectionIsWhatItsCellShows() {
        #expect(cell(printing: 1).following(cell(printing: 2)) == cell(printing: 2))
        #expect(cell(printing: 1).following(nil) == cell(printing: 1), "a card without its cell stays")
        #expect(cell(printing: 1).following(cell("other", printing: 2)) == cell(printing: 1))
        // A row that comes back into the catalog, and one that leaves it.
        let gone = CardSelection(id: "twin", unknownCard: UnknownCard(gameID: "riftbound", cardKey: "twin", name: "Twin"))
        #expect(gone.following(cell(printing: 1)) == cell(printing: 1))
        #expect(cell(printing: 1).following(gone) == gone)
    }

    @Test func aPickedPrintingIsNotTheCells() {
        let picked = cell(printing: 1).showing(product(id: 2, name: "Twin"))
        #expect(picked.following(cell(printing: 1)) == picked)
        #expect(picked.following(cell(printing: 3)) == picked)
    }

    /// A press on the selected cell keeps the printing picked in the panel; on another cell it takes that one.
    @Test func aPressOnTheSelectedCellKeepsThePickedPrinting() {
        let picked = cell(printing: 1).showing(product(id: 2, name: "Twin"))
        #expect(CardSelection.pressing(cell(printing: 1), selected: picked) == picked)
        #expect(CardSelection.pressing(cell("other", printing: 1), selected: picked) == cell("other", printing: 1))
        #expect(CardSelection.pressing(cell(printing: 1), selected: nil) == cell(printing: 1))
        #expect(CardSelection.pressing(cell(printing: 3), selected: cell(printing: 1)) == cell(printing: 3))
    }
}

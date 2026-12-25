import Testing
@testable import TCGCollection2

struct ListFactsTests {
    private func entry(_ id: Int, count: Int, price: Double? = nil, isLow: Bool = false) -> CollectionEntry {
        CollectionEntry(row: CollectionRow(productID: id, finish: "Normal", count: count, condition: "", name: "Card \(id)"),
                        product: nil, setName: "", price: price.map { ShownPrice(amount: $0, isLow: isLow) }, copiesOfCard: count)
    }

    private func wanted(_ key: String, count: Int, forDecks: Int = 0, price: Double? = nil) -> WantedCard {
        WantedCard(entry: WantedEntry(cardKey: key, name: key, count: count), shown: nil,
                   price: price.map { ShownPrice(amount: $0, isLow: false) }, owned: 0, forDecks: forDecks)
    }

    private func numbers(owned: Int, total: Int, sum: Double? = nil, unpriced: Int = 0) -> SetNumbers {
        SetNumbers(owned: owned, total: total, missingSum: sum, missingUnpriced: unpriced)
    }

    // MARK: The Collection

    @Test func theCollectionCountsCopiesAndPrintings() {
        let entries = [entry(0, count: 379)] + (1...905).map { entry($0, count: 1) }
        let facts = ListFacts.collection(entries, found: false)
        #expect(facts == [ListFact(number: "1,284", word: "cards"), ListFact(number: "906", word: "printings")])
        #expect(ListFacts.text(facts) == "1,284 cards · 906 printings")
        #expect(ListFacts.text(ListFacts.collection([entry(1, count: 1)], found: false)) == "1 card · 1 printing")
    }

    @Test func whatWasFoundSaysSoAndNeverOf() {
        #expect(ListFacts.text(ListFacts.collection([entry(1, count: 9), entry(2, count: 3)], found: true)) == "12 cards · 2 printings · found")
        #expect(ListFacts.text(ListFacts.sale([entry(1, count: 1, price: 5.12)], found: true)) == "1 card · $5.12 · found")
        #expect(ListFacts.text(ListFacts.wanted([wanted("a", count: 1, price: 2)], found: true)) == "1 card · $2.00 · found")
        #expect(ListFacts.text(ListFacts.sets(3, found: true)) == "3 sets · found")
    }

    // MARK: Wanted, For Sale

    @Test func wantedCountsTheDecksCopiesToo() {
        let facts = ListFacts.wanted([wanted("a", count: 1, forDecks: 2, price: 10), wanted("b", count: 2, price: 0.5)], found: false)
        #expect(facts == [ListFact(number: "5", word: "cards"), ListFact(number: "$31.00", word: "")])
        #expect(ListFacts.text(facts) == "5 cards · $31.00")
    }

    /// A low price counts as its amount.
    @Test func forSaleSumsThePriceOfEveryCopy() {
        let facts = ListFacts.sale([entry(1, count: 2, price: 20.5), entry(2, count: 1, price: 0.5, isLow: true)], found: false)
        #expect(ListFacts.text(facts) == "3 cards · $41.50")
        #expect(facts.allSatisfy { $0.note == nil })
    }

    /// The cards without a price are only in the note, not in the text.
    @Test func cardsWithoutAPriceAreANoteOnThePrice() {
        let facts = ListFacts.sale([entry(1, count: 1, price: 5), entry(2, count: 3), entry(3, count: 1)], found: false)
        #expect(facts == [ListFact(number: "5", word: "cards"), ListFact(number: "$5.00", word: "", note: "2 without a price")])
        #expect(ListFacts.text(facts) == "5 cards · $5.00")
    }

    @Test func withoutAnyPriceTheNoteIsOnTheCount() {
        #expect(ListFacts.wanted([wanted("a", count: 3), wanted("b", count: 1)], found: false)
                == [ListFact(number: "4", word: "cards", note: "2 without a price")])
    }

    // MARK: Sets, a set's page, All cards

    @Test func setsAreCounted() {
        #expect(ListFacts.text(ListFacts.sets(12, found: false)) == "12 sets")
        #expect(ListFacts.text(ListFacts.sets(1, found: false)) == "1 set")
    }

    @Test func aSetSaysWhatIsOwnedAndMissing() {
        let facts = ListFacts.set(numbers(owned: 187, total: 412, sum: 1240.5))
        #expect(facts == [ListFact(number: "187", word: "owned"),
                          ListFact(number: "225", word: "missing", isMissing: true, cost: "$1,240.50")])
        #expect(ListFacts.text(facts) == "187 owned · 225 missing $1,240.50")
    }

    @Test func aSetsMissingCardsWithoutAPriceAreANote() {
        let some = ListFacts.set(numbers(owned: 1, total: 5, sum: 3, unpriced: 2)), none = ListFacts.set(numbers(owned: 0, total: 4, unpriced: 4))
        #expect(some.last == ListFact(number: "4", word: "missing", isMissing: true, cost: "$3.00", note: "2 without a price"))
        #expect(none.last == ListFact(number: "4", word: "missing", isMissing: true, note: "4 without a price"))
        #expect(ListFacts.text(none) == "0 owned · 4 missing")
    }

    @Test func aCompleteSetSaysSo() {
        let facts = ListFacts.set(numbers(owned: 412, total: 412))
        #expect(ListFacts.text(facts) == "412 owned · Complete")
        #expect(!facts.contains { $0.isMissing })
    }

    @Test func theCatalogSaysWhenThereIsMore() {
        #expect(ListFacts.text(ListFacts.catalog(300, hasMore: true, found: false)) == "300+ cards")
        #expect(ListFacts.text(ListFacts.catalog(300, hasMore: false, found: false)) == "300 cards")
        #expect(ListFacts.text(ListFacts.catalog(1, hasMore: false, found: false)) == "1 card")
        #expect(ListFacts.text(ListFacts.catalog(300, hasMore: true, found: true)) == "300+ cards · found")
    }

    @Test func anEmptyListHasNoFacts() {
        for found in [false, true] {
            #expect(ListFacts.collection([], found: found).isEmpty)
            #expect(ListFacts.sale([], found: found).isEmpty)
            #expect(ListFacts.wanted([], found: found).isEmpty)
            #expect(ListFacts.sets(0, found: found).isEmpty)
        }
        #expect(ListFacts.set(numbers(owned: 0, total: 0)).isEmpty)
        #expect(ListFacts.catalog(0, hasMore: false, found: false).isEmpty)
        #expect(ListFacts.text([]) == "")
    }
}

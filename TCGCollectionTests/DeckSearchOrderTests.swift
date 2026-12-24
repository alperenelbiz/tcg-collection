import Testing
@testable import TCGCollection2

struct DeckSearchOrderTests {
    private func cards(_ names: [String]) -> [CardSummary] {
        names.enumerated().map { index, name in
            let cover = product(id: index + 1, game: "magic-the-gathering", name: name)
            return CardSummary(id: cover.searchKey, name: name, cover: cover, productIDs: [cover.productID])
        }
    }

    @Test func theTypedNameComesFirst() {
        let found = cards(["Angelic Anger", "Anger", "Anger of the Gods", "Danger Close", "Pact of Anger"])
        #expect(DeckSearchOrder.ranked(found, text: "anger").map(\.name)
                == ["Anger", "Anger of the Gods", "Angelic Anger", "Pact of Anger", "Danger Close"])
        #expect(DeckSearchOrder.ranked(found, text: " ANGER ").first?.name == "Anger")
        #expect(DeckSearchOrder.ranked(found, text: "  ").map(\.name) == found.map(\.name))
    }

    @Test func theBestNamesOfTheWholeGameStandBeforeTheRest() {
        let found = cards(["Adopt", "Adoption", "Optimal"])
        let opt = [product(id: 9, game: "magic-the-gathering", name: "Opt"), product(id: 8, game: "magic-the-gathering", name: "Opt")]
        let merged = DeckSearchOrder.merged(best: [opt, [found[2].cover]], rest: found)
        #expect(merged.map(\.name) == ["Opt", "Optimal", "Adopt", "Adoption"])
        #expect(merged[0].id == "opt" && merged[0].cover.productID == 9 && merged[0].productIDs == [9, 8])
        #expect(DeckSearchOrder.merged(best: [], rest: found) == found)
    }
}

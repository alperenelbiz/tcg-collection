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

    @Test func anExactNameThatTheLimitCutOffIsPutFirst() {
        let found = cards(["Adopt", "Adoption"]), opt = product(id: 9, game: "magic-the-gathering", name: "Opt")
        #expect(DeckSearchOrder.with(exact: [opt], in: found).map(\.name) == ["Opt", "Adopt", "Adoption"])
        #expect(DeckSearchOrder.with(exact: [found[1].cover], in: found) == found)
        #expect(DeckSearchOrder.with(exact: [], in: found) == found)
    }
}

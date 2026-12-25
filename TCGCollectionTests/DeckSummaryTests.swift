import Foundation
import Testing
@testable import TCGCollection2

@MainActor
struct DeckSummaryTests {
    private let yugioh = Games.game("yu-gi-oh")!
    private let magic = Games.game("magic-the-gathering")!
    private let riftbound = Games.game("riftbound")!
    private let cyberpunk = Games.game("cyberpunk")!

    /// A card with a price of 2 in the group `group`, `owned` copies of it owned.
    private struct Entry {
        var key: String
        var section: String
        var count: Int
        var group = "Units"
        var owned = 0
        var price: Double? = 2
        var isKnown = true
    }

    private func sections(_ entries: [Entry], _ format: String, _ game: GameDefinition) -> [DeckSectionView] {
        let deck = Deck(id: "d", name: "Deck", format: format, active: true,
                        cards: entries.map { DeckCard(cardKey: $0.key, name: $0.key, section: $0.section, count: $0.count) })
        let known = entries.filter(\.isKnown)
        let printings = Dictionary(known.enumerated().map { ($0.element.key, [product(id: $0.offset, game: game.id, name: $0.element.key)]) },
                                   uniquingKeysWith: { a, _ in a })
        let prices = Dictionary(known.map { ($0.key, $0.price) }, uniquingKeysWith: { a, _ in a })
        let groups = Dictionary(known.map { ($0.key, $0.group) }, uniquingKeysWith: { a, _ in a })
        return DeckMaths.sections(deck, format: game.format(format), game: game, printings: printings,
                                  ownedByCard: Dictionary(entries.map { ($0.key, $0.owned) }, uniquingKeysWith: { a, _ in a }),
                                  ownedByPrinting: [:], isBasic: { _ in false },
                                  kindOf: { groups[$0].map { CardKind(group: $0, flags: []) } },
                                  price: { list in list.first.flatMap { prices[$0.name] ?? nil }.map { ShownPrice(amount: $0, isLow: false) } })
    }

    private func summary(_ entries: [Entry], _ format: String, _ game: GameDefinition, showsWorth: Bool = true) -> DeckSummary {
        DeckSummary(sections: sections(entries, format, game), format: game.format(format), showsWorth: showsWorth)
    }

    private func summary(_ entries: [Entry], _ game: GameDefinition) -> DeckSummary { summary(entries, "standard", game) }

    private func headline(_ summary: DeckSummary) -> String { "\(summary.count) \(summary.text)" }
    private func parts(_ summary: DeckSummary) -> [String] { summary.parts.map { "\($0.name) \($0.count) \($0.text)" } }

    // MARK: How full

    @Test func commanderCountsBothSectionsToAHundred() {
        let part = summary([Entry(key: "a", section: "commander", count: 1), Entry(key: "b", section: "deck", count: 48)], "commander", magic)
        #expect(headline(part) == "49 of 100 · 51 to go")
        #expect(part.parts.isEmpty)
        let full = summary([Entry(key: "a", section: "commander", count: 1), Entry(key: "b", section: "deck", count: 99)], "commander", magic)
        #expect(headline(full) == "100 of 100")
        let over = summary([Entry(key: "a", section: "commander", count: 1), Entry(key: "b", section: "deck", count: 102)], "commander", magic)
        #expect(headline(over) == "103 of 100 · 3 too many")
        let empty = summary([], "commander", magic)
        #expect(headline(empty) == "0 of 100 · 100 to go")
        #expect(empty.price == nil)
        #expect(empty.warnings.isEmpty)
    }

    /// The count is right and the deck is not: the section that breaks its own rule is named.
    @Test func aHundredCardsWithoutOrWithTooManyCommanders() {
        let none = summary([Entry(key: "b", section: "deck", count: 100)], "commander", magic)
        #expect(headline(none) == "100 of 100 · 1 to go")
        #expect(parts(none) == ["Commander 0 of 1–2"])
        #expect(none.sentence.hasPrefix("100 of 100, 1 to go, Commander 0 of 1–2"))
        let three = summary([Entry(key: "a", section: "commander", count: 3), Entry(key: "b", section: "deck", count: 97)], "commander", magic)
        #expect(headline(three) == "100 of 100 · 1 too many")
        #expect(parts(three) == ["Commander 3 of 1–2 · 1 too many"])
        let two = summary([Entry(key: "a", section: "commander", count: 2), Entry(key: "b", section: "deck", count: 98)], "commander", magic)
        #expect(headline(two) == "100 of 100" && two.parts.isEmpty)
    }

    @Test func constructedHasOnlyAMinimum() {
        let part = summary([Entry(key: "a", section: "deck", count: 49), Entry(key: "b", section: "sideboard", count: 3)], "constructed", magic)
        #expect(headline(part) == "49 of at least 60")
        #expect(parts(part) == ["Sideboard 3 of at most 15"])
        let more = summary([Entry(key: "a", section: "deck", count: 75), Entry(key: "b", section: "sideboard", count: 16)], "constructed", magic)
        #expect(headline(more) == "75 of at least 60")
        #expect(parts(more) == ["Sideboard 16 of at most 15 · 1 too many"])
    }

    @Test func yugiohCountsTheMainDeck() {
        let part = summary([Entry(key: "a", section: "main", count: 38), Entry(key: "b", section: "extra", count: 5)], yugioh)
        #expect(headline(part) == "38 of 40–60 · 2 to go")
        #expect(parts(part) == ["Extra Deck 5 of at most 15"])
        #expect(headline(summary([Entry(key: "a", section: "main", count: 45)], yugioh)) == "45 of 40–60")
        #expect(headline(summary([Entry(key: "a", section: "main", count: 62)], yugioh)) == "62 of 40–60 · 2 too many")
    }

    @Test func riftboundCountsSectionBySection() {
        let part = summary([Entry(key: "l", section: "legend", count: 1), Entry(key: "u", section: "main", count: 30),
                            Entry(key: "r", section: "runes", count: 13)], riftbound)
        // 10 of the Main Deck and 3 Battlefields; the 13th rune fills nothing.
        #expect(headline(part) == "44 cards · 13 to go · 1 too many")
        #expect(parts(part) == ["Legend 1 of 1", "Champion 0 of 1", "Main Deck with its Champion 30 of 40",
                                "Runes 13 of 12 · 1 too many", "Battlefields 0 of 3"])
        let full = summary([Entry(key: "l", section: "legend", count: 1), Entry(key: "c", section: "champion", count: 1),
                            Entry(key: "u", section: "main", count: 39), Entry(key: "r", section: "runes", count: 12),
                            Entry(key: "b", section: "battlefields", count: 3)], riftbound)
        #expect(headline(full) == "56 cards")
        #expect(headline(summary([], riftbound)) == "0 cards · 56 to go")
    }

    /// 40 cards without a Champion: the total is reached, a card is still needed.
    @Test func aFullMainDeckStillNeedsItsChampion() {
        let one = summary([Entry(key: "l", section: "legend", count: 1), Entry(key: "u", section: "main", count: 40),
                           Entry(key: "r", section: "runes", count: 12), Entry(key: "b", section: "battlefields", count: 3)], riftbound)
        #expect(headline(one) == "56 cards · 1 to go")
    }

    @Test func cyberpunkCountsSectionBySection() {
        let part = summary([Entry(key: "l", section: "legends", count: 2), Entry(key: "u", section: "main", count: 40),
                            Entry(key: "s", section: "side", count: 3)], cyberpunk)
        #expect(headline(part) == "45 cards · 1 to go")
        #expect(parts(part) == ["Legends 2 of 3", "Main Deck 40 of 40–50", "Side Deck 3 of 7"])
        #expect(parts(summary([Entry(key: "u", section: "main", count: 1)], cyberpunk))
                == ["Legends 0 of 3", "Main Deck 1 of 40–50"])
        #expect(headline(summary([Entry(key: "u", section: "main", count: 1)], cyberpunk)) == "1 card · 42 to go")
        #expect(parts(summary([Entry(key: "s", section: "side", count: 8)], cyberpunk)).last == "Side Deck 8 of 7 · 1 too many")
    }

    @Test func aSectionTheFormatLacksIsNamedAndCounted() {
        let odd = summary([Entry(key: "a", section: "main", count: 40), Entry(key: "b", section: "attic", count: 2)], yugioh)
        #expect(parts(odd) == ["attic 2 cards"])
    }

    /// No format of any game is forgotten: an empty deck of each wants cards, and says how many.
    @Test func everyFormatOfEveryGameStartsAtNothing() {
        for game in Games.all {
            for format in game.formats {
                let empty = summary([], format.id, game)
                #expect(empty.count == 0)
                #expect(empty.text.contains("to go") || empty.text.contains("at least"), "\(game.id) \(format.id)")
            }
        }
    }

    // MARK: Prices and missing copies

    @Test func theNumbersAreTheTotalsLines() {
        let entries = [Entry(key: "a", section: "deck", count: 4, owned: 1, price: 12.5), Entry(key: "b", section: "deck", count: 2, owned: 2),
                       Entry(key: "c", section: "deck", count: 1, owned: 1, price: nil)]
        let shown = summary(entries, "constructed", magic)
        #expect(DeckMaths.totals(sections(entries, "constructed", magic))
                == "7 cards · $54.00 total + 1 without a price · 3 missing · $37.50 to complete")
        #expect(shown.price == "$54.00")
        #expect(shown.priceNote == "+ 1 without a price")
        #expect(shown.missing == 3)
        #expect(shown.missingText == "3 missing · $37.50")
        #expect(shown.sentence == "7 of at least 60, $54.00 total, 1 without a price, 3 missing, $37.50 to complete")
    }

    @Test func nothingIsSaidOfWhatIsNotKnown() {
        let waiting = summary([Entry(key: "a", section: "deck", count: 1, owned: 1)], "commander", magic, showsWorth: false)
        #expect(waiting.price == nil && waiting.priceNote == nil && waiting.missingText == nil)
        #expect(waiting.sentence == "1 of 100, 99 to go, Commander 0 of 1–2")
        let unpriced = summary([Entry(key: "a", section: "deck", count: 2, price: nil)], "commander", magic)
        #expect(unpriced.price == nil && unpriced.priceNote == nil)
        #expect(unpriced.missingText == "2 missing")
        #expect(unpriced.sentence == "2 of 100, 98 to go, Commander 0 of 1–2, 2 missing")
    }

    @Test func theWarningsKeepTheirWords() {
        let over = summary([Entry(key: "a", section: "main", count: 40)], yugioh)
        #expect(over.warnings == ["Main Deck: more than 3 copies: a"])
        #expect(summary([Entry(key: "a", section: "commander", count: 1), Entry(key: "b", section: "deck", count: 1)], "commander", magic).warnings
                == ["Commander deck: needs 100 cards"])
    }

    @Test func aFocusFadesTheOtherCards() {
        let entries = [Entry(key: "s", section: "extra", count: 1, group: "Monsters", owned: 1), Entry(key: "m", section: "main", count: 3, group: "Monsters"),
                       Entry(key: "t", section: "main", count: 2, group: "Traps", owned: 2)]
        let shown = summary(entries, yugioh)
        let lines = sections(entries, "standard", yugioh).flatMap { $0.groups.flatMap(\.lines) }
        func bright(_ focus: DeckFocus?) -> [String] { lines.filter { !shown.fades($0, focus: focus) }.map(\.name).sorted() }
        #expect(bright(nil) == ["m", "s", "t"])
        #expect(bright(.missing) == ["m"])
        #expect(shown.valid(.missing) == .missing)
        // The last missing copy bought ends it.
        #expect(summary([Entry(key: "t", section: "main", count: 1, owned: 1)], yugioh).valid(.missing) == nil)
    }
}

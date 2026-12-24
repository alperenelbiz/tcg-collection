import AppKit
import SwiftUI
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
        DeckSummary(sections: sections(entries, format, game), format: game.format(format), game: game, showsWorth: showsWorth)
    }

    private func summary(_ entries: [Entry], _ game: GameDefinition) -> DeckSummary { summary(entries, "standard", game) }

    private func headline(_ summary: DeckSummary) -> String { "\(summary.count) \(summary.text)" }
    private func parts(_ summary: DeckSummary) -> [String] { summary.parts.map { "\($0.name) \($0.count) \($0.text)" } }

    // MARK: How full

    @Test func commanderCountsBothSectionsToAHundred() {
        let part = summary([Entry(key: "a", section: "commander", count: 1), Entry(key: "b", section: "deck", count: 48)], "commander", magic)
        #expect(headline(part) == "49 of 100 · 51 to go")
        #expect(abs(part.progress - 0.49) < 0.0001)
        #expect(part.parts.isEmpty)
        let full = summary([Entry(key: "a", section: "commander", count: 1), Entry(key: "b", section: "deck", count: 99)], "commander", magic)
        #expect(headline(full) == "100 of 100")
        #expect(full.progress == 1)
        let over = summary([Entry(key: "a", section: "commander", count: 1), Entry(key: "b", section: "deck", count: 102)], "commander", magic)
        #expect(headline(over) == "103 of 100 · 3 too many")
        #expect(over.progress == 1)
        let empty = summary([], "commander", magic)
        #expect(headline(empty) == "0 of 100 · 100 to go")
        #expect(empty.progress == 0)
        #expect(empty.buttons.isEmpty)
        #expect(empty.price == nil)
        #expect(empty.warnings.isEmpty)
    }

    /// The count is right and the deck is not: the section that breaks its own rule is named.
    @Test func aHundredCardsWithoutOrWithTooManyCommanders() {
        let none = summary([Entry(key: "b", section: "deck", count: 100)], "commander", magic)
        #expect(headline(none) == "100 of 100 · 1 to go")
        #expect(parts(none) == ["Commander 0 of 1–2"])
        #expect(none.progress < 1)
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
        #expect(abs(part.progress - 49.0 / 60) < 0.0001)
        #expect(parts(part) == ["Sideboard 3 of at most 15"])
        let more = summary([Entry(key: "a", section: "deck", count: 75), Entry(key: "b", section: "sideboard", count: 16)], "constructed", magic)
        #expect(headline(more) == "75 of at least 60")
        #expect(more.progress == 1)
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
        #expect(abs(part.progress - 43.0 / 56) < 0.0001)
        #expect(parts(part) == ["Legend 1 of 1", "Champion 0 of 1", "Main Deck with its Champion 30 of 40",
                                "Runes 13 of 12 · 1 too many", "Battlefields 0 of 3"])
        let full = summary([Entry(key: "l", section: "legend", count: 1), Entry(key: "c", section: "champion", count: 1),
                            Entry(key: "u", section: "main", count: 39), Entry(key: "r", section: "runes", count: 12),
                            Entry(key: "b", section: "battlefields", count: 3)], riftbound)
        #expect(headline(full) == "56 cards")
        #expect(full.progress == 1)
        #expect(summary([], riftbound).progress == 0)
        #expect(headline(summary([], riftbound)) == "0 cards · 56 to go")
    }

    /// 40 cards without a Champion: the total is reached, a card is still needed.
    @Test func aFullMainDeckStillNeedsItsChampion() {
        let one = summary([Entry(key: "l", section: "legend", count: 1), Entry(key: "u", section: "main", count: 40),
                           Entry(key: "r", section: "runes", count: 12), Entry(key: "b", section: "battlefields", count: 3)], riftbound)
        #expect(headline(one) == "56 cards · 1 to go")
        #expect(one.progress < 1)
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
        #expect(odd.buttons.map(\.focus) == [.type("Units"), .section("attic")])
    }

    /// No format of any game is forgotten: an empty deck of each wants cards, and says how many.
    @Test func everyFormatOfEveryGameStartsAtNothing() {
        for game in Games.all {
            for format in game.formats {
                let empty = summary([], format.id, game)
                #expect(empty.progress == 0, "\(game.id) \(format.id)")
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

    @Test func theCopyWarningsAreWithoutTheSizes() {
        let deck = summary([Entry(key: "a", section: "main", count: 4), Entry(key: "b", section: "extra", count: 1)], yugioh)
        #expect(deck.warnings == ["Main Deck: needs 40–60 cards · more than 3 copies: a"])
        #expect(deck.copyWarnings == ["more than 3 copies: a"])
        #expect(summary([Entry(key: "a", section: "main", count: 1)], yugioh).copyWarnings.isEmpty)
    }

    // MARK: The buttons

    @Test func everyCardIsInOneButton() {
        let deck = summary([Entry(key: "s", section: "extra", count: 1, group: "Monsters"), Entry(key: "m", section: "main", count: 3, group: "Monsters"),
                            Entry(key: "t", section: "main", count: 2, group: "Traps"), Entry(key: "p", section: "main", count: 1, group: "Spells"),
                            Entry(key: "x", section: "main", count: 1, isKnown: false), Entry(key: "m", section: "side", count: 1, group: "Monsters")], yugioh)
        #expect(deck.buttons.map { "\($0.name) \($0.count)" } == ["Monsters 3", "Spells 1", "Traps 2", "Other 1", "Extra Deck 1", "Side Deck 1"])
        #expect(deck.buttons.reduce(0) { $0 + $1.count } == 9)
    }

    @Test func aFocusFadesTheOtherCards() {
        let entries = [Entry(key: "s", section: "extra", count: 1, group: "Monsters", owned: 1), Entry(key: "m", section: "main", count: 3, group: "Monsters"),
                       Entry(key: "t", section: "main", count: 2, group: "Traps", owned: 2)]
        let shown = summary(entries, yugioh)
        let lines = sections(entries, "standard", yugioh).flatMap { $0.groups.flatMap(\.lines) }
        func bright(_ focus: DeckFocus?) -> [String] { lines.filter { !shown.fades($0, focus: focus) }.map(\.name).sorted() }
        #expect(bright(nil) == ["m", "s", "t"])
        #expect(bright(.type("Monsters")) == ["m"])
        #expect(bright(.section("extra")) == ["s"])
        #expect(bright(.missing) == ["m"])
        // A focus whose button is gone fades nothing.
        #expect(bright(.type("Spells")) == ["m", "s", "t"])
        #expect(shown.valid(.type("Spells")) == nil)
        #expect(shown.valid(.missing) == .missing)
        #expect(summary([Entry(key: "t", section: "main", count: 1, owned: 1)], yugioh).valid(.missing) == nil)
    }

    // MARK: The view

    /// Also writes the pictures when `TCG_SUMMARY_LOOK_DIR` names a folder.
    @Test func theSummaryKeepsItsWidth() throws {
        let decks = [("commander", summary([Entry(key: "a", section: "commander", count: 1, group: "Creatures", owned: 1), Entry(key: "b", section: "deck", count: 27, group: "Creatures"),
                                            Entry(key: "c", section: "deck", count: 21, group: "Lands", owned: 21), Entry(key: "d", section: "deck", count: 5, group: "Enchantments", owned: 5, price: nil)], "commander", magic)),
                     ("riftbound", summary([Entry(key: "l", section: "legend", count: 1, group: "Legends", owned: 1), Entry(key: "u", section: "main", count: 30, owned: 12),
                                            Entry(key: "r", section: "runes", count: 12, group: "Runes", owned: 12)], riftbound))]
        for (name, summary) in decks {
            for width in [260.0, 420.0] {
                let view = DeckSummaryView(summary: summary, focus: .constant(.missing), showsWarnings: true)
                    .frame(width: width).padding(16).background(Theme.ground).environment(\.colorScheme, .dark)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                let image = try #require(renderer.cgImage)
                #expect(image.width == Int(width + 32) * 2)
                if let dir = ProcessInfo.processInfo.environment["TCG_SUMMARY_LOOK_DIR"] {
                    let rep = NSBitmapImageRep(cgImage: image)
                    try rep.representation(using: .png, properties: [:])?.write(to: URL(filePath: dir).appending(path: "\(name)-\(Int(width)).png"))
                }
            }
        }
    }
}

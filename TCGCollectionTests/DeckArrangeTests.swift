#if os(macOS)
import AppKit
#endif
import Testing
@testable import TCGCollection2

@MainActor
struct DeckArrangeTests {
    private struct Entry {
        var name: String
        var section: String
        var count = 1
        var type = ""
        var price: Double?
        var isLow = false
        var fields: [String: String] = [:]
        var isKnown = true
    }

    private func headings(_ entries: [Entry], _ gameID: String, _ format: String = "standard", grouping: DeckGrouping = .type,
                          sort: DeckSort = .name) -> [DeckHeading] {
        let game = Games.game(gameID)!, format = game.format(format)
        let deck = Deck(id: "d", name: "Deck", format: format.id, active: true, cards: entries.map {
            DeckCard(cardKey: $0.name.lowercased(), name: $0.name, section: $0.section, count: $0.count)
        })
        var printings: [String: [ProductRecord]] = [:], prices: [Int: ShownPrice] = [:], types: [String: String] = [:]
        for (id, entry) in entries.enumerated() where entry.isKnown && printings[entry.name.lowercased()] == nil {
            let key = entry.name.lowercased()
            printings[key] = [product(id: id, game: gameID, name: entry.name, cardType: entry.type, fields: entry.fields)]
            prices[id] = entry.price.map { ShownPrice(amount: $0, isLow: entry.isLow) }
            types[key] = entry.type
        }
        let sections = DeckMaths.sections(deck, format: format, game: game, printings: printings, ownedByCard: [:],
                                          ownedByPrinting: [:], isBasic: { _ in false },
                                          kindOf: { types[$0].map { game.kind(cardType: $0, ygoType: nil) } },
                                          price: { $0.first.flatMap { prices[$0.productID] } })
        return DeckArrange.headings(sections, game: game, format: format, grouping: grouping, sort: sort)
    }

    private func names(_ headings: [DeckHeading]) -> [[String]] { headings.map { $0.lines.map(\.name) } }

    private let commander = [
        Entry(name: "Shock", section: "deck", type: "Instant"),
        Entry(name: "Forest", section: "deck", count: 30, type: "Basic Land — Forest"),
        Entry(name: "Bear", section: "deck", type: "Creature — Bear"),
        Entry(name: "Atraxa", section: "commander", type: "Legendary Creature — Angel"),
    ]

    private let riftbound = [
        Entry(name: "Field", section: "battlefields", count: 3, type: "Battlefield"),
        Entry(name: "Calm Rune", section: "runes", count: 12, type: "Rune"),
        Entry(name: "Sword", section: "main", count: 2, type: "Gear"),
        Entry(name: "Bolt", section: "main", count: 3, type: "Spell"),
        Entry(name: "Yordle", section: "main", count: 3, type: "Unit"),
        Entry(name: "Jinx", section: "champion", type: "Champion Unit"),
        Entry(name: "Loose Cannon", section: "legend", type: "Legend"),
    ]

    // MARK: Headings

    @Test func theTypesOfTheMainSectionStandBesideTheOtherSections() {
        let magic = headings(commander, "magic-the-gathering", "commander")
        #expect(magic.map(\.name) == ["Commander", "Creatures", "Instants", "Lands"])
        #expect(magic.map(\.id) == ["commander", "deck|Creatures", "deck|Instants", "deck|Lands"])
        #expect(magic.map(\.count) == [1, 1, 1, 30])
        let yugioh = headings([
            Entry(name: "Stardust", section: "extra", type: "Synchro Monster"), Entry(name: "Hole", section: "main", type: "Trap Card"),
            Entry(name: "Pot", section: "main", type: "Spell Card"), Entry(name: "Ash", section: "main", type: "Effect Monster"),
        ], "yu-gi-oh")
        #expect(yugioh.map(\.name) == ["Monsters", "Spells", "Traps", "Extra Deck"])
        let rift = headings(riftbound, "riftbound")
        #expect(rift.map(\.name) == ["Legend", "Champion", "Units", "Spells", "Gear", "Runes", "Battlefields"])
        #expect(rift.reduce(0) { $0 + $1.count } == 25)
    }

    @Test func withoutGroupsTheHeadingsAreTheSectionsWithCards() {
        let magic = headings(commander, "magic-the-gathering", "commander", grouping: .none)
        #expect(magic.map(\.id) == ["commander", "deck"])
        #expect(magic.map(\.name) == ["Commander", "Deck"])
        #expect(names(magic) == [["Atraxa"], ["Bear", "Forest", "Shock"]], "by name across the types")
        #expect(headings(riftbound, "riftbound", grouping: .none).map(\.name)
                == ["Legend", "Champion", "Main Deck", "Runes", "Battlefields"])
        for grouping in DeckGrouping.allCases { #expect(headings([], "riftbound", grouping: grouping).isEmpty) }
    }

    /// The side of a deck is one heading, whatever types are in it; a section the format lacks is last, under its own name.
    @Test func anotherSectionIsOneHeadingAcrossItsTypes() {
        let all = headings([
            Entry(name: "Zap", section: "maybe", type: "Instant"), Entry(name: "Shock", section: "sideboard", type: "Instant"),
            Entry(name: "Wolf", section: "sideboard", type: "Creature — Wolf"), Entry(name: "Bear", section: "deck", type: "Creature — Bear"),
            Entry(name: "Gone", section: "deck", isKnown: false),
        ], "magic-the-gathering", "constructed")
        #expect(all.map(\.id) == ["deck|Creatures", "deck|Other", "sideboard", "maybe"])
        #expect(all.map(\.name) == ["Creatures", "Other", "Sideboard", "maybe"])
        #expect(names(all) == [["Bear"], ["Gone"], ["Shock", "Wolf"], ["Zap"]])
    }

    @Test func theWorthCountsEveryCopy() throws {
        let all = headings([
            Entry(name: "A", section: "main", count: 3, type: "Unit", price: 2), Entry(name: "B", section: "main", count: 2, type: "Unit"),
            Entry(name: "C", section: "main", type: "Unit", price: 0.5), Entry(name: "D", section: "main", type: "Spell"),
        ], "riftbound")
        #expect(all.map(\.worth) == [6.5, nil])
        #expect(all.map(\.count) == [6, 1])
    }

    // MARK: Orders

    @Test func byPriceTheDearestIsFirstAndNoPriceLast() {
        let cards = [Entry(name: "None B", section: "main", type: "Unit"), Entry(name: "cheap", section: "main", count: 3, type: "Unit", price: 1),
                     Entry(name: "Twin B", section: "main", type: "Spell", price: 2), Entry(name: "twin A", section: "main", type: "Unit", price: 2),
                     Entry(name: "Dear", section: "main", type: "Gear", price: 9), Entry(name: "none A", section: "main", type: "Unit")]
        #expect(names(headings(cards, "riftbound", grouping: .none, sort: .price))
                == [["Dear", "twin A", "Twin B", "cheap", "none A", "None B"]])
        #expect(names(headings(cards, "riftbound", sort: .price)) == [["twin A", "cheap", "none A", "None B"], ["Twin B"], ["Dear"]])
    }

    @Test func byCostTheLowestIsFirstAndNoCostLast() {
        func unit(_ name: String, _ cost: String?) -> Entry {
            Entry(name: name, section: "main", type: "Unit", fields: cost.map { ["Energy Cost": $0] } ?? [:])
        }
        let cards = [unit("Ten", "10"), unit("Two B", "2"), unit("Plain", nil), unit("two A", "2"), unit("Zero", "0"),
                     Entry(name: "Gone", section: "main", isKnown: false)]
        #expect(names(headings(cards, "riftbound", grouping: .none, sort: .cost)) == [["Zero", "two A", "Two B", "Ten", "Gone", "Plain"]])
    }

    @Test func inAGameWithoutCostsTheOrderByCostIsTheNames() {
        #expect(headings(commander, "magic-the-gathering", "commander", grouping: .none, sort: .cost)
                == headings(commander, "magic-the-gathering", "commander", grouping: .none))
        let yugioh = [Entry(name: "Pot", section: "main", type: "Spell Card", price: 1), Entry(name: "Ash", section: "main", type: "Effect Monster")]
        #expect(names(headings(yugioh, "yu-gi-oh", grouping: .none, sort: .cost)) == [["Ash", "Pot"]])
    }

    @Test func aFoldedHeadingShowsNoCards() {
        let all = headings(commander, "magic-the-gathering", "commander")
        #expect(DeckArrange.shown(all, folded: []).map(\.name) == ["Atraxa", "Bear", "Shock", "Forest"])
        #expect(DeckArrange.shown(all, folded: ["deck|Creatures", "gone"]).map(\.name) == ["Atraxa", "Shock", "Forest"])
        #expect(DeckArrange.shown(all, folded: Set(all.map(\.id))).isEmpty)
        // The selected card keeps its place, so the arrows go on from there.
        #expect(DeckArrange.shown(all, folded: ["deck|Creatures"], selected: "bear|deck").map(\.name) == ["Atraxa", "Bear", "Shock", "Forest"])
        #expect(DeckArrange.shown(all, folded: ["deck|Lands"], selected: "bear|deck").map(\.name) == ["Atraxa", "Bear", "Shock"])
    }

    // MARK: What opens a folded heading

    @Test func theMissingCardsHeadingsAreOpened() {
        // Nothing is owned; the lands' price does not matter.
        let all = headings(commander, "magic-the-gathering", "commander")
        #expect(DeckArrange.missing(all) == Set(all.map(\.id)))
        #expect(DeckArrange.missing(headings([Entry(name: "Gone", section: "deck", isKnown: false)], "magic-the-gathering", "commander")).isEmpty)
    }

    @Test func anAddedCardOpensItsHeading() {
        func places(_ entries: [Entry]) -> [String: DeckPlace] { DeckArrange.places(headings(entries, "magic-the-gathering", "commander")) }
        let old = places(commander)
        func opened(_ entries: [Entry]) -> Set<String> { DeckArrange.opened(from: old, to: places(entries)) }
        #expect(opened(commander).isEmpty)
        #expect(opened(commander + [Entry(name: "Ox", section: "deck", type: "Creature — Ox")]) == ["deck|Creatures"])
        // One copy more of a card that is there.
        var more = commander
        more[1].count = 31
        #expect(opened(more) == ["deck|Lands"])
        // One less, one gone: nothing to show.
        more[1].count = 3
        #expect(opened(more).isEmpty)
        #expect(opened(Array(commander.dropFirst())).isEmpty)
        // Back in the deck by an Undo, before the catalog was asked for it again; then it goes from Other to its type.
        var unread = commander
        unread[0].isKnown = false
        #expect(DeckArrange.opened(from: places(Array(commander.dropFirst())), to: places(unread)) == ["deck|Other"])
        #expect(DeckArrange.opened(from: places(unread), to: old) == ["deck|Instants"])
        // The deck as it is first read.
        #expect(DeckArrange.opened(from: nil, to: old).isEmpty)
    }

    @Test func anotherGroupingOpensNothing() {
        let old = DeckArrange.places(headings(commander, "magic-the-gathering", "commander"))
        let new = DeckArrange.places(headings(commander, "magic-the-gathering", "commander", grouping: DeckGrouping.none))
        #expect(DeckArrange.opened(from: old, to: new).isEmpty)
    }

    #if os(macOS)
    @Test func theWidestPrice() {
        let entries = [Entry(name: "A", section: "deck", type: "Instant", price: 0.5), Entry(name: "B", section: "deck", type: "Instant", price: 1250),
                       Entry(name: "C", section: "deck", type: "Instant")]
        #expect(DeckArrange.widestPrice(headings(entries, "magic-the-gathering", "commander")) == "0,000.00")
        #expect(DeckArrange.widestPrice([]) == "")
        // As drawn, not by its number of characters.
        func width(_ text: String) -> CGFloat {
            (text as NSString).size(withAttributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: Theme.bodySize, weight: .semibold)]).width
        }
        let mixed = [("~", 1250.0), ("", 12_345.5), ("~", 7), ("", 980)].enumerated().map {
            Entry(name: "\($0.offset)", section: "deck", type: "Instant", price: $0.element.1, isLow: $0.element.0 == "~")
        }
        let widest = width(DeckArrange.widestPrice(headings(mixed, "magic-the-gathering", "commander")))
        #expect(widest == ["~1,250.00", "12,345.50", "~7.00", "980.00"].map(width).max())
    }
    #endif

    /// "Cost" where the catalog has costs; elsewhere that choice, kept from another game, is the order by name.
    @Test func theOrdersOfAGame() {
        for game in ["riftbound", "cyberpunk"] {
            #expect(DeckSort.offered(game: game) == [.name, .price, .cost])
            #expect(DeckSort.allCases.map { $0.shown(game: game) } == [.name, .price, .cost])
        }
        for game in ["magic-the-gathering", "yu-gi-oh"] {
            #expect(DeckSort.offered(game: game) == [.name, .price])
            #expect(DeckSort.allCases.map { $0.shown(game: game) } == [.name, .price, .name])
        }
    }

    @Test func anUnknownStoredChoiceIsTypeAndName() {
        #expect(DeckGrouping(stored: nil) == .type && DeckGrouping(stored: "color") == .type && DeckGrouping(stored: "none") == .some(.none))
        #expect(DeckSort(stored: nil) == .name && DeckSort(stored: "rarity") == .name && DeckSort(stored: "cost") == .cost)
        #expect(DeckGrouping.key == "deckGrouping" && DeckSort.key == "deckSort")
    }
}

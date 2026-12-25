import Foundation
import Testing
@testable import TCGCollection2

/// Rows of the real catalog of 2026-12-23.
struct PlainPrintingTests {
    private static let day: [String: Double] = [
        "Origins": 0, "Riftbound Organized Play Promotional Cards": 0, "Vendetta": 270, "Radiance": 350, "Riftbound Bundles": 390,
        "Pre-Release Beta": 1, "Welcome to Night City - Beta": 1, "Edgerunner Open Season 1": 0, "Welcome to Night City - Retail": 50,
        "Set 1 Promos": 50, "Set 2": 200, "Fourth Edition": -9_000, "Double Masters 2022": -1_200, "30th Anniversary Edition": -1_000,
        "Commander: FINAL FANTASY": -140, "Promo Pack: Aetherdrift": -260, "Aetherdrift": -260, "Legendary Duelists: Season 3": -1_190,
        "Quarter Century Bonanza": -360, "Generation Force": -5_200, "Starter Deck: Yugi": -8_700,
    ]
    private struct Row {
        let id: Int, name: String, number: String, rarity: String, set: String
        init(_ id: Int, _ name: String, _ number: String, _ rarity: String, _ set: String) {
            (self.id, self.name, self.number, self.rarity, self.set) = (id, name, number, rarity, set)
        }
    }

    /// The ids in the order of the rule; the rows go in from both ends.
    private func order(_ gameID: String, _ rows: [Row]) throws -> [Int] {
        let game = try #require(Games.game(gameID)), sets = Array(Set(rows.map(\.set)))
        let printings = rows.map { row in
            product(id: row.id, game: gameID, groupID: sets.firstIndex(of: row.set)!, name: row.name, number: row.number, rarity: row.rarity)
        }
        #expect(Set(printings.map(\.searchKey)).count == 1, "not one card")
        let published: (Int) -> Date? = { Self.day[sets[$0]].map(Date.init(timeIntervalSinceReferenceDate:)) }
        let setName: (Int) -> String? = { sets[$0] }
        let result = PlainPrinting.order(printings, game: game, published: published, setName: setName)
        #expect(result == PlainPrinting.order(printings.reversed(), game: game, published: published, setName: setName))
        var plain = PlainPrinting(game: game, published: published, setName: setName)
        #expect(result.first == plain.shown(printings))
        return result.map(\.productID)
    }

    private static let promos = "Riftbound Organized Play Promotional Cards"

    @Test func riftboundShowsTheCardOfItsSet() throws {
        let daughter = "Kai'Sa, Daughter of the Void"
        #expect(try order("riftbound", [
            Row(732652, daughter, "003*/005", "Showcase", "Riftbound Bundles"),
            Row(653093, daughter + " (Overnumbered)", "299/298", "Showcase", "Origins"),
            Row(653094, daughter + " (Signature)", "299*/298", "Showcase", "Origins"),
            Row(662896, daughter, "247/298", "Promo", Self.promos),
            Row(669250, daughter + " (Metal) (Best Of)", "247/298", "Promo", Self.promos),
            Row(653045, daughter, "247/298", "Rare", "Origins"),
        ]) == [653045, 662896, 653093, 653094, 732652, 669250])
        #expect(try order("riftbound", [
            Row(707648, "Kai'Sa, Survivor", "SP1/006", "Showcase", "Vendetta"),
            Row(652813, "Kai'Sa, Survivor (Alternate Art)", "039a/298", "Showcase", "Origins"),
            Row(652812, "Kai'Sa, Survivor", "039/298", "Epic", "Origins"),
        ]) == [652812, 652813, 707648])
        #expect(try order("riftbound", [
            Row(722313, "Kai'Sa, Rebel (K/DA Special Art Card)", "SP4/005", "Showcase", "Radiance"),
            Row(721337, "Kai'Sa, Rebel", "063/167", "Rare", "Radiance"),
        ]).first == 721337)
    }

    /// The promo collection has the first set's date and holds later sets' cards at their own rarity; `151b` is another picture;
    /// "(Starter)" is the card's own set; a rune's first release has no letter.
    @Test func riftboundsPromosWithoutTheirRarity() throws {
        #expect(try order("riftbound", [Row(1, "Profiteer", "082/166", "Uncommon", Self.promos),
                                        Row(2, "Profiteer", "082/166", "Uncommon", "Vendetta")]) == [2, 1])
        #expect(try order("riftbound", [Row(1, "Lee Sin, Centered", "151b/298", "Rare", Self.promos),
                                        Row(2, "Lee Sin, Centered", "151/298", "Rare", "Origins")]) == [2, 1])
        #expect(try order("riftbound", [Row(1, "Annie, Dark Child", "017/024", "Promo", Self.promos),
                                        Row(2, "Annie, Dark Child (Starter)", "017/024", "Rare", "Origins")]) == [2, 1])
        #expect(try order("riftbound", [Row(1, "Calm Rune (A)", "042a/298", "Showcase", "Origins"), Row(2, "Calm Rune", "R02", "Common", "Radiance"),
                                        Row(3, "Calm Rune (R02a)", "R02a", "Common", "Radiance")]) == [2, 1, 3])
    }

    @Test func specialPrintingsOnlyShowTheMildest() throws {
        let name = "Baron Nashor"
        #expect(try order("riftbound", [
            Row(1, name + " (Serial Numbered)", "1/219", "Showcase", "Origins"), Row(2, name + " (Metal)", "147/219", "Rare", "Origins"),
            Row(3, name + " (Signature)", "221*/219", "Showcase", "Origins"), Row(4, name + " (Overnumbered)", "221/219", "Showcase", "Origins"),
            Row(5, name + " (Alternate Art)", "147a/219", "Showcase", "Origins"),
        ]) == [5, 4, 3, 1, 2])
    }

    @Test func cyberpunkShowsRetailThenBetaThenTheSpecialOnes() throws {
        let name = "Alt Cunningham - Soulkiller Architect"
        #expect(try order("cyberpunk", [
            Row(718555, name, "048", "NR", "Edgerunner Open Season 1"), Row(714317, name + " (ILegend)", "B155", "IL", "Welcome to Night City - Beta"),
            Row(717237, name, "009", "R", "Pre-Release Beta"), Row(715013, name + " (Rare)", "106", "R", "Welcome to Night City - Retail"),
            Row(714268, name + " (Rare)", "B106", "R", "Welcome to Night City - Beta"),
        ]) == [715013, 714268, 718555, 717237, 714317])
        // Retail has only the special picture: Beta.
        #expect(try order("cyberpunk", [Row(729836, name + " (ILegend)", "155", "IL", "Welcome to Night City - Retail"),
                                        Row(714268, name + " (Rare)", "B106", "R", "Welcome to Night City - Beta")]) == [714268, 729836])
        // A later set does not win over the first Retail one.
        #expect(try order("cyberpunk", [Row(3, "Chrome Fang", "010", "C", "Set 2"), Row(1, "Chrome Fang", "B002", "C", "Welcome to Night City - Beta"),
                                        Row(2, "Chrome Fang", "002", "C", "Welcome to Night City - Retail")]) == [2, 3, 1])
        // Beta only; both brackets are the ends of their numbers.
        #expect(try order("cyberpunk", [Row(1, "V - Streetkid", "013", "NR", "Edgerunner Open Season 1"),
                                        Row(3, "V - Streetkid (b)", "B005b", "R", "Welcome to Night City - Beta"),
                                        Row(2, "V - Streetkid (a)", "B005a", "R", "Welcome to Night City - Beta")]) == [2, 3, 1])
    }

    @Test func magicShowsTheNewestNormalPrinting() throws {
        #expect(try order("magic-the-gathering", [
            Row(1, "Sol Ring", "1", "U", "Fourth Edition"), Row(2, "Sol Ring", "270", "U", "30th Anniversary Edition"),
            Row(3, "Sol Ring (Foil Etched)", "538", "U", "Commander: FINAL FANTASY"), Row(4, "Sol Ring", "275", "U", "Double Masters 2022"),
            Row(5, "Sol Ring (0358)", "358", "U", "Commander: FINAL FANTASY"), Row(6, "Sol Ring", "1500", "R", "Secret Lair Drop Series"),
            Row(7, "Sol Ring", "12", "P", "Judge Promos"),
        ]) == [4, 1, 5, 7, 3, 6, 2])
        #expect(try order("magic-the-gathering", [Row(1, "Kolodin, Triumph Caster", "210", "R", "Promo Pack: Aetherdrift"),
                                                  Row(2, "Kolodin, Triumph Caster", "210", "R", "Aetherdrift")]) == [2, 1])
        // Collector's pieces with a bracket or a rarity of their own, and a sheet of special frames without either.
        #expect(try order("magic-the-gathering", [Row(1, "Karma (CE)", "", "U", "Collector's Edition"), Row(2, "Karma (IE)", "", "U", "International Edition"),
                                                  Row(3, "Karma (Borderless)", "9", "U", "Fourth Edition"), Row(4, "Karma", "", "S", "World Championship Decks"),
                                                  Row(5, "Karma", "5", "U", "Strixhaven: Mystical Archive"), Row(6, "Karma", "", "U", "Fourth Edition")])
                .prefix(3) == [6, 3, 5])
        // A bracket of the card's own name is no mark.
        let erase = try #require(Games.game("magic-the-gathering"))
        #expect(CardName.printingBrackets("Erase (Not the Urza's Legacy One)", game: erase).isEmpty)
        #expect(CardName.printingBrackets("Forest (Borderless) (0329)", game: erase) == ["0329", "Borderless"])
    }

    @Test func yugiohShowsTheNewestNormalPrinting() throws {
        #expect(try order("yu-gi-oh", [
            Row(1, "Quickdraw Synchron (Quarter Century Secret Rare)", "RA03-EN228", "Quarter Century Secret Rare", "Quarter Century Bonanza"),
            Row(2, "Quickdraw Synchron", "GENF-EN014", "Rare", "Generation Force"),
            Row(3, "Quickdraw Synchron (Red)", "LDS3-EN117", "Ultra Rare", "Legendary Duelists: Season 3"),
            Row(4, "Quickdraw Synchron", "LDS3-EN117", "Ultra Rare", "Legendary Duelists: Season 3"),
        ]) == [4, 2, 1, 3])
        // The name repeats a normal rarity.
        #expect(try order("yu-gi-oh", [Row(1, "Ash (UR)", "RA04-EN018", "Ultra Rare", "Quarter Century Bonanza"), Row(2, "Ash", "GENF-EN018", "Rare", "Generation Force"),
                                       Row(3, "Ash (UTR)", "RA04-EN018", "Ultimate Rare", "Quarter Century Bonanza")]) == [1, 2, 3])
        // "(C)" is a third picture, not "Common".
        #expect(try order("yu-gi-oh", [Row(1, "Ash (C)", "YGLD-ENC11", "Common", "Generation Force"), Row(2, "Ash (Gold Secret Rare)", "YGLD-ENC12", "Gold Secret Rare", "Generation Force")]) == [2, 1])
        // The kept bracket of a Skill's name.
        let game = try #require(Games.game("yu-gi-oh"))
        #expect(CardName.printingBrackets("Power Bond (Skill Card) (UR)", game: game) == ["UR"])
    }

    /// The lower number, then the product id.
    @Test func equalDates() throws {
        #expect(try order("yu-gi-oh", [Row(1, "Ash", "RA04-EN100", "Rare", "Quarter Century Bonanza"), Row(2, "Ash", "RA04-EN020", "Rare", "Quarter Century Bonanza"),
                                       Row(4, "Ash", "RA04-EN020", "Rare", "Quarter Century Bonanza")]) == [2, 4, 1])
    }
}

/// The search and the lists of a card's printings on a store, and the price beside the picture.
struct ShownPrintingTests {
    private func market(_ amount: Double) -> Price { Price(market: amount, low: nil, mid: nil, high: nil) }
    private func low(_ amount: Double) -> Price { Price(market: nil, low: amount, mid: nil, high: nil) }

    private func store() async throws -> CatalogStore {
        let store = try CatalogStore(url: tempDir().appending(path: "catalog.store"))
        try await store.upsertSets([SetRecord(groupID: 1, gameID: "riftbound", name: "Origins", abbreviation: "", publishedOn: Date(timeIntervalSince1970: 0)),
                                    SetRecord(groupID: 2, gameID: "riftbound", name: "Vendetta", abbreviation: "", publishedOn: Date(timeIntervalSince1970: 9_000_000))])
        try await store.replaceProducts(of: 1, with: [
            product(id: 10, groupID: 1, name: "Kai'Sa, Survivor", number: "039/298", rarity: "Epic", cardType: "Champion Unit"),
            product(id: 11, groupID: 1, name: "Kai'Sa, Survivor (Alternate Art)", number: "039a/298", rarity: "Showcase", cardType: "Champion Unit"),
        ], at: .now)
        try await store.replaceProducts(of: 2, with: [
            product(id: 20, groupID: 2, name: "Kai'Sa, Survivor", number: "SP1/006", rarity: "Showcase", cardType: "Champion Unit"),
        ], at: .now)
        return store
    }

    @Test func everyReadHasTheNormalPrintingFirst() async throws {
        let store = try await store(), key = "kai sa survivor"
        let found = try await store.search(game: "riftbound", text: "kai", filter: .init(), limit: 5)
        #expect(found.map(\.cover.productID) == [10] && found[0].productIDs == [10, 11, 20])
        #expect(try await store.printings(game: "riftbound", cardKey: key).map(\.productID) == [10, 11, 20])
        #expect(try await store.printings(game: "riftbound", cardKeys: [key])[key]?.map(\.productID) == [10, 11, 20])
        #expect(try await QuickAddSearch(reader: store).cards("kai", game: "riftbound", version: 0).first?.first?.productID == 10)
    }

    @Test func aFilterChoosesAmongItsPrintings() async throws {
        let store = try await store()
        func cover(_ filter: CardFilter) async throws -> Int? {
            try await store.search(game: "riftbound", text: "", filter: filter, limit: 5).first?.cover.productID
        }
        #expect(try await cover(.init(groupID: 2)) == 20)
        #expect(try await cover(.init(rarity: "Showcase")) == 11)
        #expect(try await cover(.init()) == 10)
    }

    @MainActor private func prices(_ rows: [Int: [Int: Price]]) throws -> PriceTable {
        let table = PriceTable()
        try table.replace("riftbound", with: GamePrices(day: "2026-12-23", finishes: ["Normal", "Foil"], rows: rows), paths: AppPaths(root: tempRoot()))
        return table
    }

    /// Never another printing's price: the alternate art here is the cheaper one.
    @MainActor @Test func thePriceIsThePictures() async throws {
        let card = try #require(try await store().search(game: "riftbound", text: "kai", filter: .init(), limit: 1).first)
        let prices = try prices([10: [0: market(9), 1: market(7)], 11: [1: market(2)]])
        #expect(card.price(prices)?.amount == 7)
        #expect(card.price(prices) == CardPanel.price(card.selection, prices: prices))
        #expect(CardFacts.priceText(card.price(try self.prices([11: [1: market(2)]]))) == "—")
    }

    @MainActor @Test func thePrintingMenuSaysEachPrice() async throws {
        let printings = try await store().printings(game: "riftbound", cardKey: "kai sa survivor")
        let prices = try prices([10: [0: market(9), 1: market(7)], 11: [1: low(2)]])
        #expect(printings.map { CardPanel.printingChoice($0, set: "S", prices: prices) }
                == ["S · 039/298 · Epic · $7.00", "S · 039a/298 · Showcase · ~$2.00", "S · SP1/006 · Showcase · —"])
    }

    /// Wanted and a deck's line: the price is the shown printing's, and without any price the normal printing shows.
    @MainActor @Test func wantedAndADecksLineKeepPictureAndPriceTogether() async throws {
        let key = "kai sa survivor", printings = try await store().printings(game: "riftbound", cardKey: key)
        let tables = [try prices([:]), try prices([10: [0: market(9)], 11: [0: market(2), 1: low(1)], 20: [0: low(1)]]),
                      try prices([20: [0: low(4)], 11: [1: low(5)]]), try prices([10: [0: market(2)], 11: [0: market(2)]])]
        let shown: [Int?] = tables.map { table in
            let price: (ProductRecord) -> ShownPrice? = { table.cheapest(game: "riftbound", productIDs: [$0.productID]) }
            let deckCard = DeckCard(cardKey: key, name: "Kai'Sa, Survivor", section: "main", count: 1)
            let onDeck = DeckMaths.shownPrinting(deckCard, printings: printings, ownedByPrinting: [:], price: price)
            let wanted = WantedList.cards([WantedEntry(cardKey: key, name: "Kai'Sa, Survivor", count: 1)], needs: [:], printings: [key: printings],
                                          ownedByCard: [:], price: WantedList.price(table, game: "riftbound"))[0]
            #expect(wanted.shown == onDeck)
            #expect(wanted.price == onDeck.flatMap(price))
            return onDeck?.productID
        }
        #expect(shown == [10, 11, 20, 10])
    }
}

/// A card's kind and basic state come from the type most of its printings have, whatever printing it shows.
struct KindAndOrderTests {
    private func kind(_ gameID: String, _ rows: [(name: String, rarity: String, type: String)]) throws -> (group: String?, sections: [String?], basic: Bool) {
        let game = try #require(Games.game(gameID))
        let printings = PlainPrinting.order(rows.enumerated().map { index, row in
            product(id: index + 1, game: gameID, groupID: index, name: row.name, rarity: row.rarity, cardType: row.type)
        }, game: game, published: { Date(timeIntervalSinceReferenceDate: Double($0)) })
        let kind = CardKinds.deckKind(game: game, printings: printings) { _ in nil }
        return (kind?.group, game.formats.map { format in kind.flatMap { game.defaultSection(format: format, kind: $0) } },
                DeckMaths.isBasic(game: game, printings: ["card": printings])("card"))
    }

    @Test func aSpecialPrintingOfAnotherTypeChangesNothing() throws {
        let magic = "magic-the-gathering"
        let rhythm = (name: "Rhythm of the Wild", rarity: "U", type: "Enchantment"), forest = (name: "Forest", rarity: "L", type: "Basic Land — Forest")
        #expect(try kind(magic, [rhythm, (rhythm.name + " (Borderless)", "M", "Sorcery")]) == kind(magic, [rhythm]))
        #expect(try kind(magic, [forest, (forest.name + " (Borderless)", "L", "Artifact")]) == kind(magic, [forest]))
        #expect(try kind(magic, [forest]).basic)
    }

    /// The newest normal printing, the one the card shows, has the wrong type.
    @Test func theShownPrintingsOddTypeChangesNothing() throws {
        let name = "Ignister Prominence, the Blasting Dracoslayer", synchro = "Synchro/Effect Monster"
        let rows = [(name: name, rarity: "Ultra Rare", type: synchro), (name: name, rarity: "Gold Rare", type: synchro)]
        #expect(try kind("yu-gi-oh", rows + [(name: name, rarity: "Rare", type: "Effect Monster")]) == kind("yu-gi-oh", rows))
        #expect(try kind("yu-gi-oh", rows).sections == ["extra"])
    }
}

/// Over a copy of a real store (`TCG_PLAIN_STORE`, its `support` folder is read): each card has the deck sections and the
/// basic state it had when its newest typed printing decided them, but for `corrected`. With `TCG_PLAIN_OUT` also a file of
/// each card's shown printing, the changed groups and the search's times.
struct PlainPrintingRealCatalogTests {
    static let root = ProcessInfo.processInfo.environment["TCG_PLAIN_STORE"]
    /// Their newest printing has a wrong type: "Effect Xyz Monster", "Effect Monster" of a Fusion, "Synchro/Tuner/Effect".
    static let corrected: Set<String> = ["loptr shadow of the generaider bosses", "dinoster power the mighty dracoslayer",
                                         "infernoble knight captain roland"]

    @Test(.enabled(if: root != nil), .timeLimit(.minutes(10))) func everyCardOfTheCatalog() async throws {
        let store = try CatalogStore(url: AppPaths(root: URL(filePath: Self.root!)).catalogStore)
        var lines: [String] = [], changed: Set<String> = []
        for game in Games.all {
            for text in ["a", "dragon", "lightning bolt", "the", "forest", ""] {
                var times: [Duration] = []
                for _ in 0..<9 {
                    let start = ContinuousClock.now
                    _ = try await store.search(game: game.id, text: text, filter: .init(), limit: 301)
                    times.append(.now - start)
                }
                lines.append("TIME\t\(game.id)\t\(text)\t\(times.sorted()[4])\t\(times.max()!)")
            }
            let cards = try await store.search(game: game.id, text: "", filter: .init(), limit: .max)
            lines += cards.map { "CARD\t\(game.id)\t\($0.id)\t\($0.cover.productID)" }
            let start = ContinuousClock.now
            let printings = try await store.printings(game: game.id, cardKeys: cards.map(\.id))
            lines.append("TIME\t\(game.id)\tprintings of \(cards.count) cards\t\(ContinuousClock.now - start)")
            let dates = Dictionary(try await store.sets(game: game.id).map { ($0.groupID, $0.publishedOn ?? .distantPast) }) { first, _ in first }
            for (key, new) in printings {
                let old = new.sorted { (dates[$0.groupID] ?? .distantPast, $0.productID) > (dates[$1.groupID] ?? .distantPast, $1.productID) }
                let deciding = [Array((old.filter { !$0.cardType.isEmpty } + old).prefix(1)), new]
                let kinds = deciding.map { CardKinds.deckKind(game: game, printings: $0) { _ in nil } }
                let sections = kinds.map { kind in game.formats.map { game.defaultSection(format: $0, kind: kind!) } }
                let basics = deciding.map { DeckMaths.isBasic(game: game, printings: [key: $0])(key) }
                if sections[0] != sections[1] || basics[0] != basics[1] { changed.insert(key) }
                if kinds[0]?.group != kinds[1]?.group || sections[0] != sections[1] || basics[0] != basics[1] {
                    lines.append("KIND\t\(game.id)\t\(key)\t\(kinds[0]!.group) \(sections[0]) \(basics[0])\t\(kinds[1]!.group) \(sections[1]) \(basics[1])")
                }
            }
        }
        #expect(changed == Self.corrected)
        if let out = ProcessInfo.processInfo.environment["TCG_PLAIN_OUT"] {
            try lines.joined(separator: "\n").write(toFile: out, atomically: true, encoding: .utf8)
        }
    }
}

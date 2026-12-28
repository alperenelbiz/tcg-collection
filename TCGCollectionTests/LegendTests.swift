import Foundation
import Testing
@testable import TCGCollection2

struct LegendTests {
    private static func legend(_ name: String) -> Legend {
        let record = product(name: name, cardType: "Legend")
        return Legend(id: record.searchKey, name: record.cardName, domains: [], product: record)
    }

    private let loose = legend("Jinx, Loose Cannon"), rebel = legend("Jinx, Rebel")
    private let kaisa = legend("Kai'Sa, Daughter of the Void"), teemo = legend("Téemo")

    @Test func theChampionIsWhatStandsBeforeTheComma() {
        #expect(Legends.champion("Jinx, Loose Cannon") == "Jinx")
        #expect(Legends.champion(" Jinx , Loose Cannon") == "Jinx")
        #expect(Legends.champion("Teemo") == "Teemo")
    }

    @Test func theShortNameIsWholeWhenTwoLegendsShareTheChampion() {
        #expect(Legends.shortName(loose, among: [loose, kaisa]) == "Jinx")
        #expect(Legends.shortName(loose, among: [loose, rebel, kaisa]) == "Jinx, Loose Cannon")
        #expect(Legends.shortName(teemo, among: [teemo]) == "Téemo")
    }

    @Test func textMatchesTheWholeNameOrTheOnlyChampion() {
        let all = [loose, rebel, kaisa, teemo]
        #expect(Legends.match("jinx, loose cannon", in: all) == loose)
        #expect(Legends.match("jinx", in: all) == nil)
        #expect(Legends.match("jinx", in: [loose, kaisa]) == loose)
        #expect(Legends.match("KAI'SA", in: all) == kaisa)
        #expect(Legends.match("teemo", in: all) == teemo)
        #expect(Legends.match("Kai", in: all) == nil)
        #expect(Legends.match("", in: all) == nil)
    }

    @Test func theSearchTakesEveryFoldedWord() {
        let all = [loose, rebel, kaisa]
        #expect(Legends.found("jinx", in: all) == [loose, rebel])
        #expect(Legends.found("cann JÍNX", in: all) == [loose])
        #expect(Legends.found("jinx void", in: all).isEmpty)
        #expect(Legends.found("", in: all) == all)
    }

    @Test func theCatalogsLegendsComeByNameWithTheirPlainPrinting() async throws {
        let game = Games.game("riftbound")!
        func record(_ id: Int, _ name: String, _ type: String, domain: String = "", number: String = "") -> ProductRecord {
            let cardName = CardName.base(name, game: game, cardType: type)
            return ProductRecord(productID: id, gameID: game.id, groupID: 1, name: name, cardName: cardName,
                                 searchKey: CardName.searchKey(cardName), number: number, rarity: "Rare", cardType: type,
                                 typeFacets: game.typeFacets(type), rulesText: "", url: "",
                                 fields: ["Card Type": type, "Domain": domain])
        }
        let store = try CatalogStore.inMemory()
        try await store.replaceProducts(of: 1, with: [
            record(1, "Jinx, Loose Cannon (Overnumbered)", "Legend", domain: "Fury;Chaos", number: "301/298"),
            record(2, "Jinx, Loose Cannon", "Legend", domain: "Fury;Chaos", number: "251/298"),
            record(3, "Darius, Hand of Noxus", "Legend", domain: "Fury;Order", number: "253/298"),
            record(4, "Fury Rune", "Rune", domain: "Fury"),
            record(5, "Jinx, Demolitionist", "Champion Unit", domain: "Fury"),
        ], at: .now)
        let legends = try await Legends.read(game: game, store: store)
        #expect(legends.map(\.name) == ["Darius, Hand of Noxus", "Jinx, Loose Cannon"])
        #expect(legends.map(\.id) == ["darius hand of noxus", "jinx loose cannon"])
        #expect(legends.map(\.product.productID) == [3, 2])
        #expect(legends.map(\.domains) == [[.fury, .order], [.fury, .chaos]])
    }
}

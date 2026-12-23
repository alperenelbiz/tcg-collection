import Testing
import Foundation
@testable import TCGCollection2

/// One test per row of the naming table, the changes made by the app's own rules where there is one.
struct ChangeNameTests {
    private let normal = PrintingKey(productID: 7, finish: "Normal")
    private let other = PrintingKey(productID: 8, finish: "Foil")

    private func row(_ key: PrintingKey, _ count: Int, name: String = "Anger") -> CollectionRow {
        CollectionRow(productID: key.productID, finish: key.finish, count: count, condition: "", name: name)
    }

    private func file(_ edit: (inout GameUserFile) -> Void) -> GameUserFile {
        var file = GameUserFile()
        edit(&file)
        return file
    }

    private func deck(id: String = "d", name: String = "Wind", cards: [DeckCard] = []) -> Deck {
        Deck(id: id, name: name, format: "constructed", active: false, cards: cards)
    }

    private func card(_ key: String, _ section: String, _ count: Int, name: String = "Anger") -> DeckCard {
        DeckCard(cardKey: key, name: name, section: section, count: count)
    }

    private func expect(_ before: GameUserFile, _ after: GameUserFile, _ menu: String, _ done: String,
                        _ subject: ChangeSubject? = nil, sourceLocation: SourceLocation = #_sourceLocation) {
        let name = ChangeName.of(before: before, after: after)
        #expect(name == ChangeName(menu: menu, done: done, subject: subject), sourceLocation: sourceLocation)
    }

    @Test func anOwnedCountNamesTheCardAndTheNumber() {
        let before = GameUserFile()
        var after = before
        after.collection = [row(normal, 3)]
        let name = ChangeName.of(before: before, after: after)
        #expect(name.menu == "Add 3 Anger")
        #expect(name.done == "Added 3 Anger")
        #expect(name.subject == .owned(normal))
        #expect(ChangeName.of(before: after, after: before).menu == "Remove 3 Anger")
    }

    @Test func oneOwnedCopyIsNotCounted() {
        let one = file { $0.collection = [row(normal, 1)] }
        let two = file { $0.collection = [row(normal, 2)] }
        expect(one, two, "Add Anger", "Added Anger", .owned(normal))
        expect(two, one, "Remove Anger", "Removed Anger", .owned(normal))
    }

    @Test func severalPrintingsAreCounted() {
        let after = file { $0.collection = [row(normal, 4), row(other, 1)] }
        expect(GameUserFile(), after, "Change 2 Cards", "Changed 2 cards")
    }

    @Test func aSaleWinsOverTheCountsItLowers() throws {
        let before = file {
            $0.collection = [row(normal, 3)]
            $0.forSale = [SaleEntry(productID: 7, finish: "Normal", count: 2, name: "Anger")]
        }
        let one = try #require(ListRules.selling(before, key: normal, count: 1, day: "2026-12-23", price: nil))
        expect(before, one, "Sell Anger", "Sold Anger")
        let two = try #require(ListRules.selling(before, key: normal, count: 2, day: "2026-12-23", price: nil))
        expect(before, two, "Sell 2 Anger", "Sold 2 Anger")
    }

    @Test func aForSaleCountLoweredWithTheOwnedOneIsNotNamed() {
        let before = file {
            $0.collection = [row(normal, 2)]
            $0.forSale = [SaleEntry(productID: 7, finish: "Normal", count: 2, name: "Anger")]
        }
        var after = before
        after.collection = [row(normal, 1)]
        after.forSale[0].count = 1
        expect(before, after, "Remove Anger", "Removed Anger", .owned(normal))
    }

    @Test func aDeckAddedOrRemovedIsNamed() {
        let with = file { $0.decks = [deck(cards: [card("anger", "deck", 4)])] }
        expect(GameUserFile(), with, "Add Deck Wind", "Added deck Wind")
        expect(with, GameUserFile(), "Delete Deck Wind", "Deleted deck Wind")
    }

    @Test func aDecksNewNameIsARename() {
        expect(file { $0.decks = [deck(name: "Deck")] }, file { $0.decks = [deck()] },
               "Rename Deck", "Renamed deck to Wind")
    }

    @Test func oneCardsCountInADeckIsNamed() {
        let empty = deck()
        let one = DeckRules.addingOne(empty, cardKey: "anger", name: "Anger", section: "deck", productID: 7)
        let three = DeckRules.setting(one, count: 3, cardKey: "anger", name: "Anger", section: "deck")
        let subject = ChangeSubject.deckCard(deck: "d", card: DeckCardKey(cardKey: "anger", section: "deck"))
        expect(file { $0.decks = [empty] }, file { $0.decks = [one] },
               "Add Anger to Wind", "Added Anger to Wind", subject)
        expect(file { $0.decks = [three] }, file { $0.decks = [one] },
               "Remove 2 Anger from Wind", "Removed 2 Anger from Wind", subject)
        expect(file { $0.decks = [one] }, file { $0.decks = [empty] },
               "Remove Anger from Wind", "Removed Anger from Wind", subject)
    }

    @Test func aCardMovedToAnotherSectionIsADeckChange() {
        let before = deck(cards: [card("anger", "deck", 2)])
        let moved = DeckRules.moving(before, cardKey: "anger", from: "deck", to: "sideboard")
        let one = DeckRules.movingOne(before, cardKey: "anger", from: "deck", to: "sideboard")
        for after in [moved, one] {
            expect(file { $0.decks = [before] }, file { $0.decks = [after] }, "Change Deck Wind", "Changed deck Wind")
        }
    }

    @Test func aCardsPrintingOrTheDecksStateIsADeckChange() {
        let before = deck(cards: [card("anger", "deck", 2)])
        let printing = DeckRules.settingPrinting(before, key: before.cards[0].key, productID: 7)
        var both = printing
        both.cards[0].count = 3
        var active = before
        active.active = true
        var renamedAndMore = active
        renamedAndMore.name = "Fire"
        for after in [printing, both, active] {
            expect(file { $0.decks = [before] }, file { $0.decks = [after] }, "Change Deck Wind", "Changed deck Wind")
        }
        expect(file { $0.decks = [before] }, file { $0.decks = [renamedAndMore] },
               "Change Deck Fire", "Changed deck Fire")
    }

    @Test func decksInAnotherOrderOrSeveralDecksAreADecksChange() {
        let a = deck(id: "a", name: "A"), b = deck(id: "b", name: "B")
        let before = file { $0.decks = [a, b] }
        expect(before, file { $0.decks = [b, a] }, "Change Decks", "Changed decks")
        expect(before, file { $0.decks = [deck(id: "a", name: "C"), deck(id: "b", name: "D")] },
               "Change Decks", "Changed decks")
        expect(before, GameUserFile(), "Change Decks", "Changed decks")
        expect(before, file { $0.decks = [deck(id: "a", name: "C"), b, deck(id: "c")] },
               "Change Decks", "Changed decks")
    }

    @Test func oneForSaleCountIsNamed() {
        let one = file { $0.forSale = [SaleEntry(productID: 7, finish: "Normal", count: 1, name: "Anger")] }
        let three = file { $0.forSale = [SaleEntry(productID: 7, finish: "Normal", count: 3, name: "Anger")] }
        expect(GameUserFile(), one, "Mark Anger for Sale", "Marked Anger for sale", .forSale(normal))
        expect(one, GameUserFile(), "Take Anger off Sale", "Took Anger off sale", .forSale(normal))
        expect(one, three, "Mark 2 Anger for Sale", "Marked 2 Anger for sale", .forSale(normal))
    }

    @Test func aLoweredForSaleCountTakesCopiesOffSale() {
        let three = file { $0.forSale = [SaleEntry(productID: 7, finish: "Normal", count: 3, name: "Anger")] }
        let two = file { $0.forSale = [SaleEntry(productID: 7, finish: "Normal", count: 2, name: "Anger")] }
        expect(three, two, "Take Anger off Sale", "Took Anger off sale", .forSale(normal))
    }

    @Test func severalForSaleCountsAreAChange() {
        let two = file {
            $0.forSale = [SaleEntry(productID: 7, finish: "Normal", count: 1, name: "Anger"),
                          SaleEntry(productID: 8, finish: "Foil", count: 1, name: "Anger")]
        }
        expect(GameUserFile(), two, "Change", "Changed")
    }

    @Test func oneWantedCountIsNamed() {
        let one = file { $0.wanted = [WantedEntry(cardKey: "anger", name: "Anger", count: 1)] }
        let pinned = file {
            $0.wanted = [WantedEntry(cardKey: "anger", name: "Anger", count: 1, pinProductID: 7, pinFinish: "Normal")]
        }
        expect(GameUserFile(), one, "Add Anger to Wanted", "Added Anger to Wanted", .wanted("anger"))
        expect(pinned, GameUserFile(), "Remove Anger from Wanted", "Removed Anger from Wanted", .wanted("anger"))
    }

    @Test func aLoweredWantedCountIsARemoval() {
        let three = file { $0.wanted = [WantedEntry(cardKey: "anger", name: "Anger", count: 3)] }
        let two = file { $0.wanted = [WantedEntry(cardKey: "anger", name: "Anger", count: 2)] }
        expect(three, two, "Remove Anger from Wanted", "Removed Anger from Wanted", .wanted("anger"))
    }

    @Test func aPinIsAPrintingChange() {
        let before = file { $0.wanted = [WantedEntry(cardKey: "anger", name: "Anger", count: 1)] }
        var after = before
        after.setPin(normal, cardKey: "anger")
        expect(before, after, "Change Printing", "Changed the wanted printing")
    }

    @Test func aSharingAnswerIsASharingChange() {
        expect(GameUserFile(), file { $0.sharing = [SharingEntry(cardKey: "anger", shared: true)] },
               "Change Sharing", "Changed sharing")
    }

    @Test func anythingElseIsAChange() {
        expect(GameUserFile(), file { $0.profile.player = false }, "Change", "Changed")
        let two = file {
            $0.wanted = [WantedEntry(cardKey: "a", name: "A", count: 1), WantedEntry(cardKey: "b", name: "B", count: 1)]
        }
        expect(GameUserFile(), two, "Change", "Changed")
    }

    @Test func aCardWithoutASavedNameSaysOneCard() {
        expect(GameUserFile(), file { $0.collection = [row(normal, 1, name: "")] },
               "Add 1 Card", "Added 1 card", .owned(normal))
        expect(GameUserFile(), file { $0.collection = [row(normal, 3, name: "")] },
               "Add 3 Cards", "Added 3 cards", .owned(normal))
    }

    @Test func anEntryThatLostItsNameTakesTheEarlierOne() {
        expect(file { $0.collection = [row(normal, 1)] }, file { $0.collection = [row(normal, 2, name: "")] },
               "Add Anger", "Added Anger", .owned(normal))
    }

    @Test func anImportCountsItsCards() {
        #expect(ChangeName.imported(cards: 12)
                == ChangeName(menu: "Import of 12 Cards", done: "Imported 12 cards", subject: nil))
        #expect(ChangeName.imported(cards: 1)
                == ChangeName(menu: "Import of 1 Card", done: "Imported 1 card", subject: nil))
    }
}

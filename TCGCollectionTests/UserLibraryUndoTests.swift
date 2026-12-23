import Foundation
import Testing
@testable import TCGCollection2

/// The clock of a library under test. It moves on by 10 s at every look, so no two changes join by accident; a test of
/// the joining stops it.
@MainActor private final class UndoClock {
    var date = Date(timeIntervalSince1970: 1_800_000_000)
    var step: TimeInterval = 10

    func now() -> Date {
        date += step
        return date
    }
}

/// Undo and redo in the library (efficiency step 1). The danger is another device's file: a step must never put an
/// earlier file over it.
@MainActor struct UserLibraryUndoTests {
    private static let rift = "riftbound"
    private static let anger = PrintingKey(productID: 7, finish: "Normal")
    private static let line = DeckCardKey(cardKey: "anger", section: "main")

    /// Every list has an entry, each level a key this build does not know; `odd` is a card and `9` a deck it cannot
    /// read.
    private static let full = Data(#"""
        {"version":1,"later":{"a":[1,2]},
         "collection":[{"productID":7,"finish":"Normal","count":3,"condition":"Mint","name":"Anger","grade":"PSA 9"},
                       {"productID":8,"finish":"Foil","count":1,"condition":"","name":"Calm"}],
         "wanted":[{"cardKey":"calm","name":"Calm","count":2,"note":"soon"}],
         "forSale":[{"productID":7,"finish":"Normal","count":2,"name":"Anger","where":"box"}],
         "sold":[],
         "decks":[{"id":"d1","name":"Wind","format":"standard","active":true,"colour":"red",
                   "cards":[{"cardKey":"anger","name":"Anger","section":"main","count":2,"foil":true},{"odd":1}]},
                  {"id":"d2","name":"Cheap","format":"standard","active":false,"cards":[]},
                  {"id":9}],
         "sharing":[{"cardKey":"anger","shared":true,"by":"me"}]}
        """#.utf8)

    /// What another device wrote.
    private static let theirs = Data(#"""
        {"collection":[{"count":7,"finish":"Normal","name":"Other","productID":9}],"version":1}
        """#.utf8)

    /// A library on a folder of its own whose `riftbound.json` holds `data` (no file when nil), read once.
    private func library(_ data: Data?, watcher: FakeWatcher? = nil, clock: UndoClock? = nil) async throws
        -> (lib: UserLibrary, dir: URL, file: URL) {
        let dir = tempDir(), file = dir.appending(path: "riftbound.json"), clock = clock ?? UndoClock()
        try data?.write(to: file)
        let lib = UserLibrary(folder: dir, watcher: watcher, now: { clock.now() }, newID: { "new" })
        await lib.load()
        return (lib, dir, file)
    }

    /// The bytes the app writes for a file it read and did not change.
    private func rewritten(_ data: Data) throws -> Data { try GameUserFile(data: data).data() }

    private func addAnger(_ lib: UserLibrary, to count: Int = 4, game: String = rift) {
        lib.setCount(count, game: game, key: Self.anger, name: "Anger")
    }

    private func count(_ lib: UserLibrary, game: String = rift) -> Int { lib.count(game: game, key: Self.anger) }

    // MARK: A step

    @Test func undoPutsTheFileBackByteForByte() async throws {
        let (lib, _, file) = try await library(Self.full)
        addAnger(lib); await lib.flush()
        #expect(try Data(contentsOf: file) != rewritten(Self.full))
        #expect(lib.undoName(game: Self.rift)?.menu == "Add Anger")
        #expect(lib.undo(game: Self.rift)); await lib.flush()
        #expect(try Data(contentsOf: file) == rewritten(Self.full))
        #expect(lib.undoName(game: Self.rift) == nil)
        #expect(lib.redoName(game: Self.rift)?.menu == "Add Anger")
        #expect(!lib.undo(game: Self.rift))
    }

    enum Kind: CaseIterable {
        case setCount, replace, setWanted, setPin, setForSale, sell, addDeck, changeDeck, setDeckPrinting, removeDeck
        case moveDeck, setShared

        @MainActor func make(in lib: UserLibrary) {
            let game = UserLibraryUndoTests.rift, anger = UserLibraryUndoTests.anger
            switch self {
            // Lowers the for-sale count with it (C8): one step takes both back.
            case .setCount: lib.setCount(1, game: game, key: anger, name: "Anger")
            case .replace: lib.replace(game: game, rows: [])
            case .setWanted: lib.setWanted(0, game: game, cardKey: "calm", name: "Calm")
            case .setPin: lib.setPin(anger, game: game, cardKey: "calm")
            case .setForSale: lib.setForSale(0, game: game, key: anger, name: "Anger")
            case .sell: lib.sell(2, game: game, key: anger, price: nil)
            case .addDeck: lib.addDeck(game: game, name: "New", format: "standard")
            case .changeDeck: lib.changeDeck(game: game, id: "d1") {
                DeckRules.setting($0, count: 0, cardKey: "anger", name: "", section: "main")
            }
            case .setDeckPrinting: lib.setDeckPrinting(7, game: game, deck: "d1", key: UserLibraryUndoTests.line)
            case .removeDeck: lib.removeDeck(game: game, id: "d1")
            case .moveDeck: lib.moveDeck(game: game, id: "d2", to: 0)
            case .setShared: lib.setShared(["anger": Bool?.none], game: game)
            }
        }
    }

    @Test(arguments: Kind.allCases) func everyKindOfChangeCanBeUndone(_ kind: Kind) async throws {
        let (lib, _, file) = try await library(Self.full)
        kind.make(in: lib); await lib.flush()
        let changed = try Data(contentsOf: file)
        #expect(try changed != rewritten(Self.full))
        #expect(lib.undo(game: Self.rift)); await lib.flush()
        #expect(try Data(contentsOf: file) == rewritten(Self.full))
        let original = try GameUserFile(data: Self.full)
        #expect(lib.rows(game: Self.rift) == original.collection)
        #expect(lib.wanted(game: Self.rift) == original.wanted)
        #expect(lib.forSale(game: Self.rift) == original.forSale)
        #expect(lib.sold(game: Self.rift).isEmpty)
        #expect(lib.decks(game: Self.rift) == original.decks)
        #expect(lib.sharing(game: Self.rift) == ["anger": true])
        #expect(lib.redo(game: Self.rift)); await lib.flush()
        #expect(try Data(contentsOf: file) == changed)
        #expect(lib.undoName(game: Self.rift) != nil && lib.redoName(game: Self.rift) == nil)
    }

    /// Review Focus 3: the unknown keys and the card this build cannot read come back with the deck, also when our own
    /// write was read back in between (memory then holds a file without them).
    @Test func aDeletedDeckComesBackWhole() async throws {
        let watcher = FakeWatcher()
        let (lib, _, file) = try await library(Self.full, watcher: watcher)
        lib.removeDeck(game: Self.rift, id: "d1"); await lib.flush()
        #expect(!String(decoding: try Data(contentsOf: file), as: UTF8.self).contains("colour"))
        await watcher.fire(file)
        #expect(lib.undo(game: Self.rift)); await lib.flush()
        #expect(try Data(contentsOf: file) == rewritten(Self.full))
        #expect(lib.unreadableCards(game: Self.rift, deck: "d1") == 1)
    }

    @Test func undoOfASaleGivesTheCopiesBackAndRemovesTheRecord() async throws {
        let (lib, _, file) = try await library(Self.full)
        #expect(lib.sell(2, game: Self.rift, key: Self.anger, price: nil)); await lib.flush()
        #expect(count(lib) == 1 && lib.sold(game: Self.rift).count == 1)
        #expect(lib.undo(game: Self.rift)); await lib.flush()
        #expect(count(lib) == 3)
        #expect(lib.forSaleCount(game: Self.rift, key: Self.anger) == 2)
        #expect(try GameUserFile(data: Data(contentsOf: file)).sold.isEmpty)
        #expect(lib.saleNotice == nil)
    }

    /// A sale put back by a redo is a sale again: a refused write of it says that it was not saved.
    @Test func aRedoneSaleThatIsNotSavedIsSaid() async throws {
        let (lib, _, file) = try await library(Self.full)
        lib.sell(1, game: Self.rift, key: Self.anger, price: nil); await lib.flush()
        lib.undo(game: Self.rift); await lib.flush()
        #expect(lib.redo(game: Self.rift))
        try Data(#"{"version":2}"#.utf8).write(to: file); await lib.flush()
        let refused = "riftbound.json was written by a newer version of the app."
        #expect(lib.unsavedSaleNotice == "The sale was not saved: \(refused)")
    }

    /// An undo of another change must not hide that an earlier sale was not saved.
    @Test func anUndoKeepsAnUnsavedSaleKnown() async throws {
        let (lib, _, file) = try await library(Self.full)
        lib.sell(1, game: Self.rift, key: Self.anger, price: nil)
        lib.setWanted(5, game: Self.rift, cardKey: "calm", name: "Calm")
        #expect(lib.undo(game: Self.rift))
        try Data(#"{"version":2}"#.utf8).write(to: file); await lib.flush()
        #expect(lib.unsavedSaleNotice != nil)
    }

    @Test func aProfileChangeIsNoStepAndSurvivesAnUndo() async throws {
        let (lib, _, file) = try await library(Self.full)
        let noDecks = GameProfile(player: false)
        lib.setProfile(noDecks, game: Self.rift)
        #expect(lib.undoName(game: Self.rift) == nil && lib.lastChange == nil)
        lib.setProfile(.all, game: Self.rift)
        addAnger(lib)
        lib.setProfile(noDecks, game: Self.rift); await lib.flush()
        #expect(lib.undoName(game: Self.rift)?.menu == "Add Anger")
        #expect(lib.undo(game: Self.rift)); await lib.flush()
        #expect(count(lib) == 3 && lib.profile(game: Self.rift) == noDecks)
        #expect(try GameUserFile(data: Data(contentsOf: file)).profile == noDecks)
        lib.setProfile(.all, game: Self.rift)
        #expect(lib.redo(game: Self.rift)); await lib.flush()
        #expect(count(lib) == 4 && lib.profile(game: Self.rift) == .all)
        #expect(try GameUserFile(data: Data(contentsOf: file)).profile == .all)
    }

    @Test func stepsBelongToOneGame() async throws {
        let (lib, _, _) = try await library(Self.full)
        addAnger(lib)
        #expect(lib.undoName(game: "yu-gi-oh") == nil)
        #expect(!lib.undo(game: "yu-gi-oh") && !lib.redo(game: "yu-gi-oh"))
        addAnger(lib, to: 1, game: "yu-gi-oh")
        #expect(lib.undo(game: Self.rift))
        #expect(count(lib) == 3 && count(lib, game: "yu-gi-oh") == 1)
        #expect(lib.undoName(game: "yu-gi-oh")?.menu == "Add Anger")
    }

    // MARK: The message

    @Test func theLastChangeIsSaid() async throws {
        let (lib, _, _) = try await library(Self.full)
        #expect(lib.lastChange == nil)
        addAnger(lib)
        let first = try #require(lib.lastChange)
        #expect(first == LibraryChange(id: first.id, game: Self.rift, text: "Added Anger", canUndo: true))
        lib.undo(game: Self.rift)
        let undone = try #require(lib.lastChange)
        #expect(undone == LibraryChange(id: undone.id, game: Self.rift, text: "Undid: Add Anger", canUndo: false))
        lib.redo(game: Self.rift)
        let redone = try #require(lib.lastChange)
        #expect(redone == LibraryChange(id: redone.id, game: Self.rift, text: "Added Anger", canUndo: true))
        #expect(first.id < undone.id && undone.id < redone.id)
    }

    /// Fast clicks are one step with one message; clicks that end where they began leave neither.
    @Test func fastClicksAreOneStep() async throws {
        let clock = UndoClock()
        let (lib, _, _) = try await library(Self.full, clock: clock)
        clock.step = 0.1
        addAnger(lib, to: 4); addAnger(lib, to: 5)
        #expect(lib.lastChange?.text == "Added 2 Anger")
        #expect(lib.undo(game: Self.rift) && count(lib) == 3 && lib.undoName(game: Self.rift) == nil)
        addAnger(lib, to: 4); addAnger(lib, to: 3)
        #expect(lib.undoName(game: Self.rift) == nil && lib.lastChange == nil)
    }

    /// Clicks that end where they began in one game leave another game's message.
    @Test func aDroppedStepLeavesAnotherGamesMessage() async throws {
        let clock = UndoClock()
        let (lib, _, _) = try await library(Self.full, clock: clock)
        clock.step = 0.1
        addAnger(lib, to: 4)
        addAnger(lib, to: 1, game: "yu-gi-oh")
        addAnger(lib, to: 3)
        #expect(lib.undoName(game: Self.rift) == nil)
        #expect(lib.lastChange?.game == "yu-gi-oh" && lib.lastChange?.canUndo == true)
    }

    /// C8's notice, not said yet, is about copies the undo puts back: it goes, and a later one does not count them.
    @Test func anUndoTakesTheSaleNoticeBack() async throws {
        let (lib, _, _) = try await library(Self.full)                          // Anger: 3 owned, 2 for sale
        addAnger(lib, to: 1)
        #expect(lib.saleNotice == "1 copy is no longer for sale.")
        lib.undo(game: Self.rift)
        #expect(lib.saleNotice == nil)
        addAnger(lib, to: 0)
        #expect(lib.saleNotice == "2 copies are no longer for sale.")
    }

    /// Only the undone change's copies: not another game's, not an earlier change's, and nothing for a change that took
    /// copies off sale by hand or sold them.
    @Test func anUndoLeavesTheOtherCopiesOfTheSaleNotice() async throws {
        let (lib, _, _) = try await library(Self.full)
        addAnger(lib, to: 1, game: "yu-gi-oh")
        lib.setForSale(1, game: "yu-gi-oh", key: Self.anger, name: "Anger")
        addAnger(lib, to: 1)
        lib.clearSaleNotice()                                                   // said
        addAnger(lib, to: 0, game: "yu-gi-oh")
        lib.undo(game: Self.rift)
        #expect(lib.saleNotice == "1 copy is no longer for sale.")
        addAnger(lib, to: 1)
        #expect(lib.saleNotice == "2 copies are no longer for sale.")
        lib.setForSale(0, game: Self.rift, key: Self.anger, name: "Anger")
        lib.undo(game: Self.rift)
        #expect(lib.sell(1, game: Self.rift, key: Self.anger, price: nil))
        lib.undo(game: Self.rift)
        #expect(lib.saleNotice == "2 copies are no longer for sale.")
        lib.undo(game: Self.rift)
        #expect(lib.saleNotice == "1 copy is no longer for sale.")
    }

    /// A redo takes the copies off sale again and says so, as the change did; so the undo after it takes back only its own.
    @Test func aRedoSaysTheSaleNoticeAgain() async throws {
        let (lib, _, _) = try await library(Self.full)
        lib.setForSale(3, game: Self.rift, key: Self.anger, name: "Anger")      // 3 owned, 3 for sale
        addAnger(lib, to: 2); addAnger(lib, to: 1)
        #expect(lib.saleNotice == "2 copies are no longer for sale.")
        lib.undo(game: Self.rift)
        #expect(lib.saleNotice == "1 copy is no longer for sale.")
        lib.redo(game: Self.rift)
        #expect(lib.saleNotice == "2 copies are no longer for sale.")
        lib.undo(game: Self.rift)
        #expect(lib.saleNotice == "1 copy is no longer for sale.")
        lib.undo(game: Self.rift)
        #expect(lib.saleNotice == nil)
    }

    /// A redone sale or a list change by hand took no copy off sale on its own account.
    @Test func aRedoneSaleSaysNoSaleNotice() async throws {
        let (lib, _, _) = try await library(Self.full)
        lib.sell(1, game: Self.rift, key: Self.anger, price: nil)
        lib.setForSale(0, game: Self.rift, key: Self.anger, name: "Anger")
        lib.undo(game: Self.rift); lib.undo(game: Self.rift)
        lib.redo(game: Self.rift); lib.redo(game: Self.rift)
        #expect(lib.saleNotice == nil)
    }

    // MARK: Another device

    /// Review Focus 1.
    @Test func anotherDevicesChangeEndsTheSteps() async throws {
        let watcher = FakeWatcher()
        let (lib, _, file) = try await library(Self.full, watcher: watcher)
        addAnger(lib); addAnger(lib, to: 5); lib.undo(game: Self.rift); await lib.flush()
        try Self.theirs.write(to: file); await watcher.fire(file)
        #expect(lib.undoName(game: Self.rift) == nil && lib.redoName(game: Self.rift) == nil && lib.lastChange == nil)
        #expect(!lib.undo(game: Self.rift) && !lib.redo(game: Self.rift)); await lib.flush()
        #expect(try Data(contentsOf: file) == Self.theirs)
    }

    /// Another game's steps and message stay.
    @Test func anotherDevicesChangeEndsOnlyItsGamesSteps() async throws {
        let watcher = FakeWatcher()
        let (lib, _, file) = try await library(Self.full, watcher: watcher)
        addAnger(lib); addAnger(lib, to: 1, game: "yu-gi-oh"); await lib.flush()
        try Self.theirs.write(to: file); await watcher.fire(file)
        #expect(lib.undoName(game: Self.rift) == nil)
        #expect(lib.lastChange?.game == "yu-gi-oh" && lib.undo(game: "yu-gi-oh"))
    }

    /// Review Focus 2.
    @Test func ourOwnWritesEchoKeepsTheSteps() async throws {
        let watcher = FakeWatcher()
        let (lib, _, file) = try await library(Self.full, watcher: watcher)
        addAnger(lib); await lib.flush()
        await watcher.fire(file); await watcher.fire(file)
        #expect(lib.lastChange != nil)
        #expect(lib.undo(game: Self.rift)); await lib.flush()
        await watcher.fire(file)                                                // the undo's own echo
        #expect(count(lib) == 3)
        #expect(lib.redo(game: Self.rift) && count(lib) == 4)
    }

    /// A report of a file nobody changed since the load is no change either.
    @Test func aReportOfTheFileAsLoadedEndsNothing() async throws {
        let watcher = FakeWatcher()
        let (lib, _, file) = try await library(Self.full, watcher: watcher)
        await watcher.fire(file)
        addAnger(lib)
        #expect(lib.undo(game: Self.rift)); await lib.flush()
        #expect(try Data(contentsOf: file) == rewritten(Self.full))
    }

    /// What the file keeps for the app: unknown keys, an unreadable pin, a second deck of one id, a second answer of one
    /// card. It has no `sold` key.
    private static let odd = Data(#"""
        {"version":1,"later":1,"profile":{"followed":true,"theme":"x"},
         "collection":[{"productID":7,"finish":"Normal","count":3,"condition":"","name":"Anger","grade":"PSA 9"}],
         "wanted":[{"cardKey":"calm","name":"Calm","count":2,"pinProductID":"x","note":"soon"}],
         "forSale":[{"productID":7,"finish":"Normal","count":1,"name":"Anger","where":"box"}],
         "decks":[{"id":"d1","name":"Wind","format":"standard","active":true,"colour":"red",
                   "cards":[{"cardKey":"anger","name":"Anger","section":"main","count":2,"productID":"y","foil":true}]},
                  {"id":"d1","name":"Second","cards":[]}],
         "sharing":[{"cardKey":"anger","shared":true,"by":"me"},{"cardKey":"anger","shared":false}]}
        """#.utf8)

    enum Edit: CaseIterable {
        case none, moreAnger, noAnger, clearPin, noCalm, wantCalm, noDeck, clearPrinting, moveCard, noCard, card
        case noSale, forSale, noAnswer, answer, sell, noPlayer, allRoles, newDeck, noNewDeck

        @MainActor func make(in lib: UserLibrary) {
            let game = UserLibraryUndoTests.rift, anger = UserLibraryUndoTests.anger, line = UserLibraryUndoTests.line
            switch self {
            case .none: break
            case .moreAnger: lib.setCount(5, game: game, key: anger, name: "Anger")
            case .noAnger: lib.setCount(0, game: game, key: anger, name: "Anger")
            case .clearPin: lib.setPin(nil, game: game, cardKey: "calm")
            case .noCalm: lib.setWanted(0, game: game, cardKey: "calm", name: "Calm")
            case .wantCalm: lib.setWanted(4, game: game, cardKey: "calm", name: "Calm")
            case .noDeck: lib.removeDeck(game: game, id: "d1")
            case .clearPrinting: lib.setDeckPrinting(nil, game: game, deck: "d1", key: line)
            case .moveCard:
                lib.changeDeck(game: game, id: "d1") {
                    DeckRules.moving($0, cardKey: line.cardKey, from: line.section, to: "side")
                }
            case .noCard, .card:
                lib.changeDeck(game: game, id: "d1") {
                    DeckRules.setting($0, count: self == .card ? 1 : 0, cardKey: "anger", name: "Anger", section: "main")
                }
            case .noSale: lib.setForSale(0, game: game, key: anger, name: "Anger")
            case .forSale: lib.setForSale(1, game: game, key: anger, name: "Anger")
            case .noAnswer: lib.setShared(["anger": Bool?.none], game: game)
            case .answer: lib.setShared(["anger": true], game: game)
            case .sell: lib.sell(1, game: game, key: anger, price: nil)
            case .noPlayer: lib.setProfile(GameProfile(player: false), game: game)
            case .allRoles: lib.setProfile(.all, game: game)
            case .newDeck: lib.addDeck(game: game, name: "New", format: "standard")
            case .noNewDeck: lib.removeDeck(game: game, id: "new")
            }
        }
    }

    /// The echo of our own write may leave the file in memory only where that changes nothing that is written later: the
    /// same later edits, made by a library that has read our file from disk, write the same bytes.
    @Test(arguments: Edit.allCases) func anEchoChangesNothingThatIsWrittenLater(_ first: Edit) async throws {
        let watcher = FakeWatcher()
        let (lib, _, file) = try await library(Self.odd, watcher: watcher)
        first.make(in: lib); await lib.flush()
        let (fresh, _, freshFile) = try await library(Data(contentsOf: file))
        await watcher.fire(file)
        // What brings an entry back that the first took away (`EchoRandomTests` goes further, without the library).
        for edit in [Edit.moreAnger, .forSale, .wantCalm, .card, .answer, .allRoles] {
            edit.make(in: lib); await lib.flush()
            edit.make(in: fresh); await fresh.flush()
            let written = try Data(contentsOf: file), expected = try Data(contentsOf: freshFile)
            #expect(written == expected, "\(first), \(edit)")
        }
    }

    /// The lines of one card in two sections of a deck, through the library: `edits` with an echo after `echoAfter` of
    /// them, beside a library that has read the file from disk at that moment.
    private func expectSameBytes(_ data: Data, _ edits: [(Deck) -> Deck], echoAfter: Int) async throws {
        let watcher = FakeWatcher()
        let (lib, _, file) = try await library(data, watcher: watcher)
        func make(_ edits: ArraySlice<(Deck) -> Deck>, in lib: UserLibrary) async {
            for edit in edits { lib.changeDeck(game: Self.rift, id: "d1", edit) }
            await lib.flush()
        }
        await make(edits[..<echoAfter], in: lib)
        let (fresh, _, freshFile) = try await library(Data(contentsOf: file))
        await watcher.fire(file)
        for lib in [lib, fresh] { await make(edits[echoAfter...], in: lib) }
        #expect(try String(decoding: Data(contentsOf: file), as: UTF8.self)
                == String(decoding: Data(contentsOf: freshFile), as: UTF8.self))
    }

    /// "Add one to" makes a second line of the card; the first line's object must not go to it later.
    @Test func aSecondLineOfACardNeverTakesTheFirstOnesKeys() async throws {
        let add = { (deck: Deck) in DeckRules.addingOne(deck, cardKey: "anger", name: "Anger", section: "side") }
        let move = { (deck: Deck) in DeckRules.moving(deck, cardKey: "anger", from: "main", to: "side") }
        let remove = { (deck: Deck) in DeckRules.setting(deck, count: 0, cardKey: "anger", name: "", section: "main") }
        // Also without the unreadable printing, whose rule alone would do.
        let readable = String(decoding: Self.odd, as: UTF8.self).replacing(#""productID":"y""#, with: #""productID":3"#)
        for data in [Self.odd, Data(readable.utf8)] {
            try await expectSameBytes(data, [add, move], echoAfter: 1)
            try await expectSameBytes(data, [add, remove], echoAfter: 1)
        }
    }

    /// An unreadable printing replaced by taking the line away and adding it with a printing does not come back.
    @Test func anUnreadablePrintingReplacedByANewLineStaysGone() async throws {
        let remove = { (deck: Deck) in DeckRules.setting(deck, count: 0, cardKey: "anger", name: "", section: "main") }
        func add(_ productID: Int?) -> (Deck) -> Deck {
            { DeckRules.addingOne($0, cardKey: "anger", name: "Anger", section: "main", productID: productID) }
        }
        try await expectSameBytes(Self.odd, [remove, add(5), remove, add(nil)], echoAfter: 2)
    }

    /// An unreadable pin cleared, a deck with a duplicate deleted and an answer removed, then the echo and one more change.
    @Test func anEchoAfterEveryNoteChangesNothingThatIsWrittenLater() async throws {
        let watcher = FakeWatcher()
        let (lib, _, file) = try await library(Self.odd, watcher: watcher)
        for edit in [Edit.clearPin, .noDeck, .noAnswer] { edit.make(in: lib) }
        await lib.flush()
        let (fresh, _, freshFile) = try await library(Data(contentsOf: file))
        await watcher.fire(file)
        for lib in [lib, fresh] { addAnger(lib); await lib.flush() }
        #expect(try Data(contentsOf: file) == Data(contentsOf: freshFile))
        let text = String(decoding: try Data(contentsOf: file), as: UTF8.self)
        #expect(text.contains("later") && text.contains("soon") && text.contains("PSA 9"))
        #expect(!text.contains("pinProductID") && !text.contains("Second") && !text.contains("shared"))
    }

    @Test func anotherDevicesUnknownKeyEndsTheStepsToo() async throws {
        let watcher = FakeWatcher()
        let (lib, _, file) = try await library(Self.full, watcher: watcher)
        addAnger(lib); await lib.flush()
        var object = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        object["fromAnotherDevice"] = "kept"
        try JSONSerialization.data(withJSONObject: object).write(to: file); await watcher.fire(file)
        #expect(!lib.undo(game: Self.rift))
        addAnger(lib, to: 5); await lib.flush()
        #expect(lib.undo(game: Self.rift)); await lib.flush()                    // of the change made after it
        let kept = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
        #expect(kept?["fromAnotherDevice"] as? String == "kept")
        #expect(count(lib) == 4)
    }

    /// Their file between two of our changes, read before the second: only the second can be undone, back to theirs.
    @Test func undoStopsAtAnotherDevicesFile() async throws {
        let watcher = FakeWatcher()
        let (lib, _, file) = try await library(Self.full, watcher: watcher)
        addAnger(lib); await lib.flush()
        try Self.theirs.write(to: file); await watcher.fire(file)
        addAnger(lib, to: 1); await lib.flush()
        await watcher.fire(file)
        #expect(lib.undo(game: Self.rift)); await lib.flush()
        #expect(try Data(contentsOf: file) == rewritten(Self.theirs))
        #expect(!lib.undo(game: Self.rift))
    }

    /// Their file between two of our changes, not read before the second: the second write replaces it, as every write
    /// does (the last writer wins). What is read then is our own write, so the steps stay, and none holds their file.
    @Test func aChangeOverAnotherDevicesFileKeepsOurSteps() async throws {
        let watcher = FakeWatcher()
        let (lib, _, file) = try await library(Self.full, watcher: watcher)
        addAnger(lib); await lib.flush()
        try Self.theirs.write(to: file)
        addAnger(lib, to: 5)                                                    // queued before their file is reported
        await watcher.fire(file); await lib.flush()
        #expect(count(lib) == 5)
        #expect(lib.undo(game: Self.rift) && lib.undo(game: Self.rift)); await lib.flush()
        #expect(try Data(contentsOf: file) == rewritten(Self.full))
    }

    /// An undo is a change like any other: made while a reload reads, it is newer than what was read, and wins.
    @Test(.timeLimit(.minutes(1))) func anUndoDuringAReloadReadIsKept() async throws {
        let (lib, _, file) = try await library(Self.full)
        addAnger(lib); await lib.flush()
        try Self.theirs.write(to: file)
        let gate = ReadGate()
        lib.beforeRead = { await gate.pass($0) }
        let reload = lib.fileChanged(file)
        try await gate.waitUntilHolding()
        #expect(lib.undo(game: Self.rift))
        gate.open(); await reload?.value; await lib.flush()
        #expect(count(lib) == 3)
        #expect(try Data(contentsOf: file) == rewritten(Self.full))
        #expect(lib.redoName(game: Self.rift)?.menu == "Add Anger")            // memory and disk agree
    }

    /// The same moment without an undo: their file is read, and an undo after it finds no step.
    @Test(.timeLimit(.minutes(1))) func anUndoAfterAReloadReadFindsNoStep() async throws {
        let (lib, _, file) = try await library(Self.full)
        addAnger(lib); await lib.flush()
        try Self.theirs.write(to: file)
        await lib.fileChanged(file)?.value
        #expect(!lib.undo(game: Self.rift)); await lib.flush()
        #expect(try Data(contentsOf: file) == Self.theirs)
    }

    @Test func aFileDeletedElsewhereEndsTheSteps() async throws {
        let watcher = FakeWatcher()
        let (lib, _, file) = try await library(Self.full, watcher: watcher)
        addAnger(lib); await lib.flush()
        try FileManager.default.removeItem(at: file); await watcher.fire(file)
        #expect(!lib.undo(game: Self.rift) && lib.lastChange == nil); await lib.flush()
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    // MARK: The write

    @Test func anUndoBeforeTheChangeIsWritten() async throws {
        let watcher = FakeWatcher()
        let (lib, _, file) = try await library(Self.full, watcher: watcher)
        addAnger(lib)
        #expect(lib.undo(game: Self.rift)); await lib.flush()
        #expect(try Data(contentsOf: file) == rewritten(Self.full))
        await watcher.fire(file)
        #expect(lib.redo(game: Self.rift)); await lib.flush()
        #expect(try GameUserFile(data: Data(contentsOf: file)).collection.first?.count == 4)
    }

    /// The first change of a game makes its file; its echo is our own write, and an undo leaves the file empty.
    @Test func theFirstChangeOfAGameWithoutAFileCanBeUndone() async throws {
        let watcher = FakeWatcher()
        let (lib, _, file) = try await library(nil, watcher: watcher)
        await watcher.fire(file)                                                // still no file: no change
        addAnger(lib, to: 1)
        let early = lib.fileChanged(file)                                       // a report before the write ran
        await early?.value; await lib.flush()
        await watcher.fire(file)
        #expect(lib.undo(game: Self.rift)); await lib.flush()
        #expect(count(lib) == 0)
        #expect(try Data(contentsOf: file) == GameUserFile().data())
        await watcher.fire(file)
        #expect(lib.redo(game: Self.rift) && count(lib) == 1)
    }

    /// The change is not on disk and not in memory any more: once the file can be read again, nothing is left to undo.
    @Test func aRefusedWriteLeavesNoStep() async throws {
        let watcher = FakeWatcher()
        let (lib, _, file) = try await library(Self.full, watcher: watcher)
        addAnger(lib); await lib.flush()
        addAnger(lib, to: 5)
        try Data(#"{"version":2}"#.utf8).write(to: file); await lib.flush()
        #expect(lib.lastChange == nil)
        #expect(try Data(contentsOf: file) == Data(#"{"version":2}"#.utf8))
        try Self.full.write(to: file); await watcher.fire(file)
        #expect(lib.canChange(game: Self.rift))
        #expect(lib.undoName(game: Self.rift) == nil && !lib.undo(game: Self.rift)); await lib.flush()
        #expect(try Data(contentsOf: file) == Self.full)
    }

    /// The first change of a game met a file that arrived after the read: the file stays and is read, the step goes.
    @Test func aFileThatAppearedLeavesNoStep() async throws {
        let (lib, _, file) = try await library(nil)
        addAnger(lib, to: 1)
        try Self.theirs.write(to: file); await lib.flush()
        #expect(lib.rows(game: Self.rift).map(\.productID) == [9])
        #expect(lib.lastChange == nil && !lib.undo(game: Self.rift)); await lib.flush()
        #expect(try Data(contentsOf: file) == Self.theirs)
    }

    /// The same with a file iCloud has not downloaded yet: the message goes at once, not only when the file comes.
    @Test func aPlaceholderThatAppearedLeavesNoStep() async throws {
        let (lib, dir, _) = try await library(nil)
        addAnger(lib, to: 1)
        try Data().write(to: dir.appending(path: ".riftbound.json.icloud")); await lib.flush()
        #expect(lib.lastChange == nil && !lib.undo(game: Self.rift))
    }

    @Test func aFailedWriteKeepsTheStep() async throws {
        let (lib, dir, file) = try await library(Self.full)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dir.path) }
        addAnger(lib); await lib.flush()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: dir.path)
        addAnger(lib, to: 5); await lib.flush()
        #expect(lib.problem(game: Self.rift) != nil && lib.lastChange?.canUndo == true)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dir.path)
        #expect(lib.undo(game: Self.rift)); await lib.flush()
        #expect(lib.problem(game: Self.rift) == nil)
        #expect(try GameUserFile(data: Data(contentsOf: file)).collection.first?.count == 4)
        #expect(lib.undo(game: Self.rift)); await lib.flush()
        #expect(try Data(contentsOf: file) == rewritten(Self.full))
    }

    /// `readAgain` drops a change whose file could not be made: its step goes with it. Other games keep theirs.
    @Test func aCreateThatReadAgainDropsLeavesNoStep() async throws {
        let (lib, dir, _) = try await library(Self.full)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dir.path) }
        addAnger(lib); await lib.flush()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: dir.path)
        addAnger(lib, to: 1, game: "yu-gi-oh"); await lib.flush()
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dir.path)
        await lib.readAgain()
        #expect(lib.undoName(game: "yu-gi-oh") == nil && lib.lastChange == nil)
        #expect(lib.undoName(game: Self.rift)?.menu == "Add Anger")
    }

    // MARK: The folder

    @Test func aFolderSwitchEndsEveryStep() async throws {
        let (lib, dir, file) = try await library(Self.full)
        let other = tempDir(), otherFile = other.appending(path: "riftbound.json")
        try Self.theirs.write(to: otherFile)
        addAnger(lib); addAnger(lib, to: 1, game: "yu-gi-oh")
        await lib.use(folder: other)
        #expect(lib.lastChange == nil)
        #expect(!lib.undo(game: Self.rift) && !lib.undo(game: "yu-gi-oh")); await lib.flush()
        #expect(try Data(contentsOf: otherFile) == Self.theirs)
        let left = try Data(contentsOf: file)
        await lib.use(folder: dir)
        #expect(!lib.undo(game: Self.rift)); await lib.flush()
        #expect(try Data(contentsOf: file) == left)
    }

    @Test func aLoadEndsEveryStep() async throws {
        let (lib, _, _) = try await library(Self.full)
        addAnger(lib)
        await lib.load()
        #expect(count(lib) == 4 && lib.lastChange == nil)
        #expect(lib.undoName(game: Self.rift) == nil && !lib.undo(game: Self.rift))
    }

    /// The folder went away while the app runs: nothing can change. When it is back with the same file, the steps hold.
    @Test func undoIsRefusedWhileTheGameCannotChange() async throws {
        let watcher = FakeWatcher()
        let (lib, dir, file) = try await library(Self.full, watcher: watcher)
        addAnger(lib); addAnger(lib, to: 5); lib.undo(game: Self.rift); await lib.flush()
        let away = dir.deletingLastPathComponent().appending(path: "tcg-tests-away-\(UUID().uuidString)")
        try FileManager.default.moveItem(at: dir, to: away)
        await watcher.fire(file)
        #expect(!lib.canChange(game: Self.rift))
        #expect(lib.undoName(game: Self.rift) == nil && lib.redoName(game: Self.rift) == nil)
        #expect(!lib.undo(game: Self.rift) && !lib.redo(game: Self.rift) && count(lib) == 4)
        try FileManager.default.moveItem(at: away, to: dir)
        await watcher.fire(file)
        #expect(lib.redoName(game: Self.rift) != nil)
        #expect(lib.undo(game: Self.rift) && count(lib) == 3); await lib.flush()
        #expect(try Data(contentsOf: file) == rewritten(Self.full))
    }
}

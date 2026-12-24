import Foundation
import Testing
@testable import TCGCollection2

/// Quick Add's session on a small catalog: Radiance (1) and Origins (2).
@MainActor @Suite struct QuickAddModelTests {
    private static let game = "riftbound"

    @MainActor private final class Fixture {
        let library: UserLibrary
        let prices = PriceTable()
        let store: CatalogStore
        let defaults: UserDefaults
        let folder: URL
        var settled = true
        var version = 0
        private(set) lazy var quickAdd = QuickAddModel(library: library, prices: prices, reader: store, defaults: defaults,
                                                       settled: { [unowned self] _ in settled }, version: { [unowned self] in version })

        init() async throws {
            folder = tempDir()
            library = UserLibrary(folder: folder, watcher: nil)
            await library.load()
            store = try CatalogStore.inMemory()
            defaults = UserDefaults(suiteName: tempDir().appending(path: "preferences").path)!
            try await store.upsertSets([SetRecord(groupID: 1, gameID: game, name: "Radiance", abbreviation: "RAD", publishedOn: .now),
                                        SetRecord(groupID: 2, gameID: game, name: "Origins", abbreviation: "", publishedOn: .distantPast)])
            try await store.replaceProducts(of: 1, with: [
                product(id: 11, groupID: 1, name: "Anger", number: "030/167", rarity: "Rare"),
                product(id: 12, groupID: 1, name: "Angel of Mercy", number: "058/167"),
                product(id: 13, groupID: 1, name: "Fallen Angel", number: "058a/167"),
                product(id: 14, groupID: 1, name: "Twin", number: "007", rarity: "Super Rare"),
                product(id: 15, groupID: 1, name: "Twin (Starlight)", number: "007", rarity: "Starlight Rare"),
                product(id: 16, groupID: 1, name: "Rune (R02a)", number: "R02a"),
                product(id: 17, groupID: 1, name: "Shiny", number: "009"),
            ], at: .now)
            try await store.replaceProducts(of: 2, with: [product(id: 21, groupID: 2, name: "Anger", number: "004"),
                                                          product(id: 22, groupID: 2, name: "Zealot", number: "030")], at: .now)
            let normal = Price(market: 1, low: nil, mid: nil, high: nil), foil = Price(market: 2, low: nil, mid: nil, high: nil)
            let paths = AppPaths(root: tempDir())
            try FileManager.default.createDirectory(at: paths.prices(game).deletingLastPathComponent(), withIntermediateDirectories: true)
            try prices.replace(game, with: GamePrices(day: "2026-12-01", finishes: ["Foil", "Normal"], rows: [
                11: [0: foil, 1: normal], 12: [1: normal], 13: [1: normal], 14: [1: normal], 15: [1: normal], 16: [1: normal],
                17: [0: foil], 21: [1: normal], 22: [1: normal]]), paths: paths)
        }

        func open(set: Int? = 1) async {
            await quickAdd.read(game: game)
            if let set { quickAdd.choose(set: set) }
            await quickAdd.waitForAnswer()
        }

        func add(_ text: String) {
            quickAdd.text = text
            quickAdd.enter()
        }

        func owned(_ id: Int, _ finish: String = "Normal") -> Int { library.count(game: game, key: PrintingKey(productID: id, finish: finish)) }
    }

    // MARK: Numbers

    /// Goal 1: a number and Enter per card.
    @Test func cardsInARow() async throws {
        let f = try await Fixture()
        await f.open()
        for text in ["30", "3x58", "30"] {
            f.add(text)
            #expect(f.quickAdd.text == "", "\(text) was not added")
        }
        #expect(f.owned(11) == 2)
        #expect(f.owned(12) == 3)
        #expect(f.quickAdd.added.map(\.product.productID) == [11, 12])
        #expect(f.quickAdd.added.map(\.copies) == [2, 3])
        // A step per add, also for one card twice at once.
        #expect(f.library.undo(game: Self.game))
        #expect(f.owned(11) == 1)
        #expect(f.library.undo(game: Self.game))
        #expect(f.owned(12) == 0)
        #expect(f.quickAdd.added.map(\.copies) == [1])
        #expect(f.library.rows(game: Self.game).map(\.name) == ["Anger"])
    }

    @Test func twoCardsOnOneNumberNeedASecondEnter() async throws {
        let f = try await Fixture()
        await f.open()
        f.add("7")
        #expect(f.library.rows(game: Self.game).isEmpty)
        #expect(f.quickAdd.marked == 14)
        #expect(f.quickAdd.move(by: 1))
        f.quickAdd.enter()
        #expect(f.owned(15) == 1)
        #expect(f.owned(14) == 0)
        // Another text leaves the list of matches again.
        f.add("7")
        f.quickAdd.text = "07"
        #expect(f.quickAdd.marked == nil)
        f.quickAdd.enter()
        #expect(f.owned(14) == 0)
    }

    @Test func anEqualNumberIsAddedAtOnceAndALetterOnlyAfterALook() async throws {
        let f = try await Fixture()
        await f.open()
        f.quickAdd.text = "58"
        #expect(f.quickAdd.answer?.matches.map(\.id) == [12, 13])
        #expect(f.quickAdd.marked == 12)
        f.add("2")
        #expect(f.quickAdd.marked == 16)
        #expect(f.library.rows(game: Self.game).isEmpty)
        f.quickAdd.enter()
        #expect(f.owned(16) == 1)
    }

    @Test func nothingFoundKeepsTheText() async throws {
        let f = try await Fixture()
        await f.open()
        f.add("2x999")
        #expect(f.quickAdd.text == "2x999")
        #expect(f.quickAdd.answer?.message == "No card 999 in this set.")
        f.add("100x30")
        #expect(f.quickAdd.answer?.message == "Type 1 to 99 copies.")
        #expect(f.library.rows(game: Self.game).isEmpty)
    }

    @Test func aNumberNeedsASet() async throws {
        let f = try await Fixture()
        await f.open(set: nil)
        f.add("30")
        #expect(f.quickAdd.answer?.message == "Choose a set first, or type a name.")
    }

    // MARK: Finishes

    @Test func theFinishStaysAndFallsBack() async throws {
        let f = try await Fixture()
        await f.open()
        #expect(f.quickAdd.finishes == ["Foil", "Normal"])
        #expect(f.quickAdd.finish == "Normal")
        f.quickAdd.chosenFinish = "Foil"
        f.add("30")
        f.add("58")
        #expect(f.owned(11, "Foil") == 1)
        #expect(f.owned(12) == 1)
        #expect(f.quickAdd.finish == "Foil")
        // Not one of the other set's: back to it, and Foil again with the first set.
        f.quickAdd.choose(set: 2)
        await f.quickAdd.waitForAnswer()
        #expect(f.quickAdd.finish == "Normal")
        f.quickAdd.choose(set: 1)
        await f.quickAdd.waitForAnswer()
        #expect(f.quickAdd.finish == "Foil")
    }

    @Test func fIsFoilForOneCard() async throws {
        let f = try await Fixture()
        await f.open()
        f.add("2x30f")
        #expect(f.owned(11, "Foil") == 2)
        #expect(f.quickAdd.finish == "Normal")
        f.add("7f")
        #expect(f.quickAdd.answer?.message == "Card 7 has no foil finish.")
        #expect(f.quickAdd.text == "7f")
    }

    // MARK: Names

    @Test func namesOfEverySetAreFound() async throws {
        let f = try await Fixture()
        await f.open()
        f.quickAdd.text = "ang"
        await f.quickAdd.waitForAnswer()
        #expect(f.quickAdd.answer?.matches.map(\.product.cardName) == ["Angel of Mercy", "Anger", "Fallen Angel"])
        #expect(f.quickAdd.answer?.matches[1].printings.map(\.productID) == [11, 21], "the chosen set's printing is not first")
        f.quickAdd.enter()
        #expect(f.library.rows(game: Self.game).isEmpty)
        let other = try #require(f.quickAdd.answer?.matches[1].printings.last)
        f.quickAdd.pick(other, for: 11)
        f.quickAdd.enter()
        #expect(f.owned(21) == 1)
    }

    /// One card: its printing in the chosen set for sure; without a set the person chooses.
    @Test func oneCardByName() async throws {
        let f = try await Fixture()
        await f.open(set: nil)
        f.quickAdd.text = "anger"
        await f.quickAdd.waitForAnswer()
        #expect(f.quickAdd.answer?.matches.map(\.id) == [11, 21])
        #expect(f.quickAdd.answer?.needsChoice == true)
        f.quickAdd.choose(set: 2)
        await f.quickAdd.waitForAnswer()
        await f.quickAdd.waitForAnswer()
        #expect(f.quickAdd.marked == 21)
        f.quickAdd.enter()
        #expect(f.owned(21) == 1)
    }

    /// Fast typing, then Enter: the late answer to "zealot" adds nothing once the text is another.
    @Test func aLateAnswerNeverAdds() async throws {
        let f = try await Fixture()
        await f.open()
        f.add("zealot")
        #expect(f.quickAdd.answer == nil)
        f.quickAdd.text = "shiny"
        await f.quickAdd.waitForAnswer()
        try await Task.sleep(for: .milliseconds(200))
        #expect(f.library.rows(game: Self.game).isEmpty)
        #expect(f.quickAdd.answer?.matches.map(\.id) == [17])
        // The Enter of the text on screen waits for its answer.
        f.add("zealot")
        #expect(f.library.rows(game: Self.game).isEmpty)
        await f.quickAdd.waitForAnswer()
        #expect(f.owned(22) == 1)
        #expect(f.quickAdd.text == "")
    }

    @Test func anEnterWaitsForTheSetsCards() async throws {
        let f = try await Fixture()
        await f.open()
        f.quickAdd.choose(set: 2)
        f.add("30")
        #expect(f.library.rows(game: Self.game).isEmpty, "a card of the old set")
        await f.quickAdd.waitForAnswer()
        #expect(f.library.rows(game: Self.game).map(\.productID) == [22])
    }

    // MARK: Off

    @Test func itIsOffWhileTheCatalogOrTheFileIsNotReady() async throws {
        let f = try await Fixture()
        f.settled = false
        await f.open()
        #expect(f.quickAdd.off == "The catalog is being updated. Cards can be added when the update is done.")
        f.add("30")
        f.settled = true
        await f.open()
        #expect(f.quickAdd.off == nil)
        #expect(f.library.rows(game: Self.game).isEmpty, "an Enter made while it was off")
        try Data(#"{"version":99,"collection":[]}"#.utf8).write(to: f.folder.appending(path: "riftbound.json"))
        await f.library.load()
        #expect(f.quickAdd.off?.hasPrefix("The counts cannot change:") == true)
        f.add("30")
        #expect(f.library.rows(game: Self.game).isEmpty)
    }

    @Test func anEmptyCatalogIsSaid() async throws {
        let f = try await Fixture()
        await f.quickAdd.read(game: "cyberpunk")
        #expect(f.quickAdd.off == "The catalog is empty. Cards can be added when it has some.")
    }

    // MARK: Added now

    @Test func theListCountsWhatWasAddedNow() async throws {
        let f = try await Fixture()
        let anger = PrintingKey(productID: 11, finish: "Normal")
        f.library.setCount(4, game: Self.game, key: anger, name: "Anger")
        await f.open()
        f.add("30")
        #expect(f.quickAdd.added.map(\.copies) == [1])
        #expect(f.quickAdd.canUndo)
        f.quickAdd.change(f.quickAdd.added[0], by: 2)
        #expect(f.owned(11) == 7)
        #expect(f.quickAdd.added.map(\.copies) == [3])
        f.library.setCount(4, game: Self.game, key: anger, name: "Anger")
        #expect(f.quickAdd.added.isEmpty)
        f.quickAdd.close()
        #expect(f.owned(11) == 4)
        #expect(!f.quickAdd.canUndo, "a step from before could be taken back unseen")
    }

    /// The iPhone's message after Quick Add: one Undo for all, one redo, and each step of before still there.
    @Test func undoTakesTheWholeSessionBack() async throws {
        let f = try await Fixture()
        f.library.setCount(1, game: Self.game, key: PrintingKey(productID: 12, finish: "Normal"), name: "Angel of Mercy")
        let before = f.library.rows(game: Self.game)
        await f.open()
        f.add("58")
        f.add("3x30")
        f.add("9")
        f.quickAdd.sayAdded()
        let change = try #require(f.library.lastChange)
        #expect(change.text == "5 cards added")
        #expect(change.steps == 3)
        #expect(change.undoTitle == "Undo")
        #expect(f.library.undo(game: Self.game, steps: change.steps, name: change.name))
        #expect(f.library.rows(game: Self.game) == before)
        #expect(f.library.lastChange?.text == "Undid: Add 5 Cards")
        #expect(f.library.undoName(game: Self.game)?.menu == "Add Angel of Mercy")
        #expect(f.library.redo(game: Self.game))
        #expect(CollectionRules.copies(f.library.rows(game: Self.game)) == 6)
        #expect(f.library.redoName(game: Self.game) == nil)
        await f.library.flush()
    }

    /// Another device's change ended the first add's step: Undo cannot take all back, and says so.
    @Test func aLostStepLeavesUndoLast() async throws {
        let f = try await Fixture()
        await f.open()
        f.add("30")
        await f.library.flush()
        let file = f.folder.appending(path: "riftbound.json")
        var text = try String(contentsOf: file, encoding: .utf8)
        text = text.replacingOccurrences(of: "\"version\"", with: "\"other\": 1, \"version\"")
        try Data(text.utf8).write(to: file)
        await f.library.fileChanged(file)?.value
        f.add("58")
        f.quickAdd.sayAdded()
        let change = try #require(f.library.lastChange)
        #expect(change.text == "2 cards added")
        #expect(change.undoTitle == "Undo last")
        #expect(change.steps == 1)
        #expect(change.canUndo)
    }

    // MARK: The sets used last

    @Test func theSetsUsedLastAreKept() async throws {
        let f = try await Fixture()
        await f.open(set: 2)
        #expect(f.quickAdd.sets(matching: "").map(\.groupID) == [2, 1])
        let next = QuickAddModel(library: f.library, prices: f.prices, reader: f.store, defaults: f.defaults,
                                 settled: { _ in true }, version: { 0 })
        await next.read(game: Self.game)
        #expect(next.set?.name == "Origins")
        #expect(f.defaults.array(forKey: "quickAddSets-riftbound") as? [Int] == [2])
        #expect(next.place(of: product(groupID: 2, number: "004")) == "Origins · 004")
        #expect(next.place(of: product(groupID: 1, number: "030/167")) == "RAD 030/167")
    }

    // MARK: The review's findings

    /// The catalog's version goes up for every game: the match the person is on stays marked, also a printing picked.
    @Test func aNewerCatalogKeepsTheMarkedMatch() async throws {
        let f = try await Fixture()
        await f.open()
        f.quickAdd.text = "58"
        #expect(f.quickAdd.move(by: 1))
        #expect(f.quickAdd.chosen == 13)
        f.version = 1
        await f.quickAdd.read(game: Self.game)
        #expect(f.quickAdd.answer?.matches.map(\.id) == [12, 13], "the cards went while the new ones were read")
        #expect(f.quickAdd.chosen == 13)
        await f.quickAdd.waitForAnswer()
        #expect(f.quickAdd.chosen == 13)
        f.quickAdd.enter()
        #expect(f.owned(13) == 1)
        #expect(f.owned(12) == 0)
        f.quickAdd.text = "ang"
        await f.quickAdd.waitForAnswer()
        f.quickAdd.pick(try #require(f.quickAdd.answer?.matches[1].printings.last), for: 11)
        f.version = 2
        await f.quickAdd.read(game: Self.game)
        await f.quickAdd.waitForAnswer()
        await f.quickAdd.waitForAnswer()
        #expect(f.quickAdd.chosen == 11)
        f.quickAdd.enter()
        #expect(f.owned(21) == 1)
    }

    /// The marked card left the catalog: Enter does not add its neighbour.
    @Test func aMarkedMatchThatIsGoneAddsNothing() async throws {
        let f = try await Fixture()
        await f.open()
        f.quickAdd.text = "58"
        _ = f.quickAdd.move(by: 1)
        try await f.store.replaceProducts(of: 1, with: [product(id: 12, groupID: 1, name: "Angel of Mercy", number: "058/167")], at: .now)
        f.version = 1
        await f.open()
        #expect(f.quickAdd.answer?.matches.map(\.id) == [12])
        #expect(f.quickAdd.marked == nil)
        f.quickAdd.enter()
        #expect(f.library.rows(game: Self.game).isEmpty)
    }

    @Test func aCardWithManyPrintingsHasOneRow() {
        let many = (1...11).map { product(id: $0, groupID: $0, name: "Island") }
        let one = QuickAddModel.answer("island", cards: [many], set: nil, none: "")
        #expect(one.matches.map(\.printings.count) == [11])
        #expect(one.needsChoice)
        let inSet = QuickAddModel.answer("island", cards: [many], set: 4, none: "")
        #expect(inSet.matches.map(\.product.productID) == [4])
        #expect(!inSet.needsChoice)
        #expect(QuickAddModel.answer("island", cards: [Array(many.prefix(10))], set: nil, none: "").matches.count == 10)
    }

    @Test func anotherSetForgetsTheEnter() async throws {
        let f = try await Fixture()
        await f.open()
        f.quickAdd.choose(set: 2)
        f.add("30")
        f.quickAdd.choose(set: 1)
        await f.quickAdd.waitForAnswer()
        #expect(f.library.rows(game: Self.game).isEmpty)
        #expect(f.quickAdd.marked == 11)
    }

    /// An Enter pressed before the answer was seen: a part of a name only marks the card.
    @Test func anEnterThatWaitedMarksAPartOfAName() async throws {
        let f = try await Fixture()
        await f.open()
        f.add("zeal")
        await f.quickAdd.waitForAnswer()
        #expect(f.library.rows(game: Self.game).isEmpty)
        #expect(f.quickAdd.chosen == 22)
        f.quickAdd.enter()
        #expect(f.owned(22) == 1)
    }

    @Test func aCardLoweredElsewhereAndAddedAgainShows() async throws {
        let f = try await Fixture()
        f.library.setCount(4, game: Self.game, key: PrintingKey(productID: 11, finish: "Normal"), name: "Anger")
        await f.open()
        f.add("30")
        f.library.setCount(1, game: Self.game, key: PrintingKey(productID: 11, finish: "Normal"), name: "Anger")
        f.add("2x30")
        #expect(f.quickAdd.added.map(\.copies) == [2])
    }

    @Test func aFailedReadCanBeTriedAgain() async throws {
        let f = try await Fixture()
        f.quickAdd.beforeCatalogRead = { throw CocoaError(.fileReadUnknown) }
        await f.quickAdd.read(game: Self.game)
        #expect(f.quickAdd.off == "The catalog could not be read.")
        #expect(f.quickAdd.canRetry)
        f.quickAdd.beforeCatalogRead = nil
        await f.quickAdd.retry()
        #expect(f.quickAdd.off == nil)
        #expect(!f.quickAdd.canRetry)
        // The set's cards: the same set chosen again reads again.
        f.quickAdd.beforeCatalogRead = { throw CocoaError(.fileReadUnknown) }
        await f.open()
        f.quickAdd.text = "30"
        #expect(f.quickAdd.answer?.message == "The catalog could not be read.")
        #expect(f.quickAdd.canRetry)
        f.quickAdd.beforeCatalogRead = nil
        f.quickAdd.choose(set: 1)
        await f.quickAdd.waitForAnswer()
        #expect(f.quickAdd.marked == 11)
    }

    /// Fast typing cancels searches, not the one read of the names.
    @Test func theNamesAreReadOnce() async throws {
        let f = try await Fixture()
        let search = QuickAddSearch(reader: f.store)
        search.warm(game: Self.game, version: 0)
        for text in ["a", "an", "ang"] {
            let task = Task { try await search.cards(text, game: Self.game, version: 0) }
            task.cancel()
            await #expect(throws: CancellationError.self) { try await task.value }
        }
        #expect(try await search.cards("ang", game: Self.game, version: 0).count == 3)
        #expect(await search.reads == 1)
    }

    /// The gesture's redo in Quick Add makes only this session's steps again.
    @Test func undoAndRedoStopAtTheSession() async throws {
        let f = try await Fixture()
        f.library.setCount(1, game: Self.game, key: PrintingKey(productID: 12, finish: "Normal"), name: "Angel of Mercy")
        await f.open()
        #expect(!f.quickAdd.canUndo)
        f.add("30")
        #expect(f.quickAdd.canUndo)
        #expect(!f.quickAdd.canRedo)
        f.library.undo(game: Self.game)
        #expect(!f.quickAdd.canUndo)
        #expect(f.quickAdd.canRedo)
        f.library.undo(game: Self.game)
        #expect(!f.quickAdd.canRedo, "a step from before")
    }

    /// A newer catalog's read does not end the older one that another search still waits for.
    @Test func twoCatalogVersionsAtOnce() async throws {
        let f = try await Fixture()
        let search = QuickAddSearch(reader: f.store)
        try await withThrowingTaskGroup(of: Int.self) { group in
            for version in 0..<6 { group.addTask { try await search.cards("ang", game: Self.game, version: version).count } }
            for try await count in group { #expect(count == 3) }
        }
        // Quick Add's own waiting Enter.
        await f.open()
        f.add("zealot")
        f.quickAdd.names.warm(game: Self.game, version: 9)
        _ = try await f.quickAdd.names.cards("ang", game: Self.game, version: 9)
        await f.quickAdd.waitForAnswer()
        #expect(f.owned(22) == 1)
    }

    /// The step of a deck between two adds is named beside "cards added".
    @Test func anUndoOfSomethingElseIsNamed() async throws {
        let f = try await Fixture()
        await f.open()
        #expect(f.quickAdd.undoTitle == "Undo")
        f.add("30")
        #expect(f.quickAdd.undoTitle == "Undo")
        f.library.setWanted(1, game: Self.game, cardKey: "calm", name: "Calm")
        #expect(f.quickAdd.undoTitle == "Undo Add Calm to Wanted")
        f.library.undo(game: Self.game)
        #expect(f.quickAdd.undoTitle == "Undo")
    }

    // MARK: Large catalogs

    /// As many cards and names as Magic has. The bounds are wide: the times are printed.
    @Test func aLargeSetAndManyNames() async throws {
        let store = try CatalogStore.inMemory(), clock = ContinuousClock()
        let cards = (1...6_000).map { product(id: $0, groupID: 1, name: "Card of the number \($0)", number: String(format: "%04d/6000", $0)) }
        try await store.replaceProducts(of: 1, with: cards, at: .now)
        var start = clock.now
        let set = try await QuickAddCards.read(set: 1, game: Self.game, reader: store)
        let read = clock.now - start
        start = clock.now
        #expect(set.matches("4711").map(\.product.productID) == [4711])
        let found = clock.now - start
        let words = ["angel", "wall", "of", "mercy", "fallen", "dragon", "the", "archangel"]
        let keys = (0..<45_000).map { "\(words[$0 % 8]) \(words[$0 / 8 % 8]) \(words[$0 / 64 % 8]) \($0)" }.sorted()
        start = clock.now
        #expect(try QuickAddNames.best("ang mer", in: keys, limit: 25).count == 25)
        let ranked = clock.now - start
        print("quick add: set of 6,000 read \(read), a number \(found), 45,000 names \(ranked)")
        #expect(read < .seconds(10))
        #expect(found < .milliseconds(100))
        #expect(ranked < .seconds(3))
    }
}

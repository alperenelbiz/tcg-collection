import Testing
import Foundation
@testable import TCGCollection2

struct UndoHistoryTests {
    private let anger = PrintingKey(productID: 7, finish: "Normal")
    private let fog = PrintingKey(productID: 8, finish: "Normal")

    private func date(_ seconds: TimeInterval) -> Date { Date(timeIntervalSinceReferenceDate: seconds) }

    /// The file with the owned count of one printing set, by the app's own rule.
    private func setting(_ file: GameUserFile, _ count: Int, of key: PrintingKey? = nil) -> GameUserFile {
        var file = file
        file.collection = CollectionRules.setting(file.collection, count: count, for: key ?? anger, name: "Anger")
        return file
    }

    private func count(_ file: GameUserFile, of key: PrintingKey? = nil) -> Int {
        CollectionRules.count(file.collection, for: key ?? anger)
    }

    /// Records one owned count of Anger per time and returns the last file.
    @discardableResult
    private func record(_ counts: [Int], at times: [TimeInterval], from file: GameUserFile,
                        in history: inout UndoHistory) -> GameUserFile {
        var current = file
        for (value, time) in zip(counts, times) {
            let next = setting(current, value)
            _ = history.record(before: current, after: next, at: date(time))
            current = next
        }
        return current
    }

    private func undoCount(_ history: UndoHistory, from file: GameUserFile) -> Int {
        var history = history
        var current = file, steps = 0
        while let step = history.undo(from: current) {
            current = step.file
            steps += 1
        }
        return steps
    }

    @Test func threeFastClicksAreOneStep() throws {
        var history = UndoHistory()
        let last = record([1, 2, 3], at: [0, 0.4, 0.9], from: GameUserFile(), in: &history)
        #expect(history.undoName?.menu == "Add 3 Anger")
        #expect(undoCount(history, from: last) == 1)
        let popped = history.undo(from: last)
        let step = try #require(popped)
        #expect(count(step.file) == 0)
        #expect(step.name.menu == "Add 3 Anger")
        #expect(history.undoName == nil)
    }

    /// The interval runs from the last change of the step, not from its first one.
    @Test func theIntervalRunsFromTheLastClick() {
        var history = UndoHistory()
        let last = record([1, 2, 3], at: [0, 0.9, 1.8], from: GameUserFile(), in: &history)
        #expect(history.undoName?.menu == "Add 3 Anger")
        #expect(undoCount(history, from: last) == 1)
    }

    @Test func aSlowClickIsItsOwnStep() {
        var history = UndoHistory()
        let last = record([1, 2], at: [0, 1.0], from: GameUserFile(), in: &history)
        #expect(history.undoName?.menu == "Add Anger")
        #expect(undoCount(history, from: last) == 2)
    }

    /// A clock set back does not join everything.
    @Test func aChangeDatedBeforeTheLastOneNeverJoins() {
        var history = UndoHistory()
        let last = record([1, 2], at: [10, 0], from: GameUserFile(), in: &history)
        #expect(undoCount(history, from: last) == 2)
    }

    @Test func anotherCardNeverJoins() {
        var history = UndoHistory()
        let start = GameUserFile()
        let one = setting(start, 1)
        let two = setting(one, 1, of: fog)
        _ = history.record(before: start, after: one, at: date(0))
        _ = history.record(before: one, after: two, at: date(0.1))
        #expect(undoCount(history, from: two) == 2)
    }

    /// A change without a subject (here a given name) joins nothing.
    @Test func aChangeWithoutASubjectNeverJoins() {
        var history = UndoHistory()
        let start = GameUserFile()
        let one = setting(start, 1)
        let two = setting(one, 2)
        #expect(history.record(before: start, after: one, name: .imported(cards: 1), at: date(0))
                == .imported(cards: 1))
        _ = history.record(before: one, after: two, name: .imported(cards: 1), at: date(0.1))
        #expect(history.undoName == .imported(cards: 1))
        #expect(undoCount(history, from: two) == 2)
    }

    @Test func plusThenMinusLeavesNoStep() {
        var history = UndoHistory()
        let start = GameUserFile()
        let one = setting(start, 1)
        _ = history.record(before: start, after: one, at: date(0))
        #expect(history.record(before: one, after: setting(one, 0), at: date(0.5)) == nil)
        #expect(history.undoName == nil)
        #expect(history.undo(from: start) == nil)
    }

    /// The click after a dropped step does not join the older step of the same card underneath. The condition keeps the
    /// first two changes apart although they are fast; the last count differs from the start's, so it would join the
    /// first step if nothing forbade it.
    @Test func theClickAfterADroppedStepIsItsOwnStep() throws {
        var history = UndoHistory()
        var start = setting(GameUserFile(), 1)
        start.collection[0].condition = "Near Mint"
        let back = record([0, 1], at: [0, 0.5], from: start, in: &history)
        #expect(undoCount(history, from: back) == 2)
        let last = record([0, 2], at: [0.6, 0.7], from: back, in: &history)
        #expect(undoCount(history, from: last) == 2)
        let popped = history.undo(from: last)
        let step = try #require(popped)
        #expect(count(step.file) == 0)
    }

    /// Takes a card off and puts it back within a second, the new entry having lost something the old one had: two
    /// steps with their own names, and two undos give the original file back.
    private func expectTwoSteps(_ start: GameUserFile, _ without: GameUserFile, _ back: GameUserFile,
                                _ names: [String], sourceLocation: SourceLocation = #_sourceLocation) {
        var history = UndoHistory()
        _ = history.record(before: start, after: without, at: date(0))
        #expect(history.record(before: without, after: back, at: date(0.5))?.menu == names[1],
                sourceLocation: sourceLocation)
        let second = history.undo(from: back)
        #expect(second?.name.menu == names[1], sourceLocation: sourceLocation)
        let first = history.undo(from: second?.file ?? back)
        #expect(first?.name.menu == names[0], sourceLocation: sourceLocation)
        #expect(first?.file == start, sourceLocation: sourceLocation)
        #expect(history.undoName == nil, sourceLocation: sourceLocation)
    }

    @Test func aRowBackWithoutItsConditionOrPlaceIsTwoSteps() {
        var start = setting(setting(GameUserFile(), 1), 1, of: fog)
        start.collection[0].condition = "Near Mint"
        let without = setting(start, 0)
        expectTwoSteps(start, without, setting(without, 1), ["Remove Anger", "Add Anger"])
    }

    @Test func aWantedCardBackWithoutItsPinIsTwoSteps() {
        var start = GameUserFile()
        start.wanted = [WantedEntry(cardKey: "anger", name: "Anger", count: 1, pinProductID: 7, pinFinish: "Normal")]
        var without = start
        without.wanted = ListRules.settingWanted(start.wanted, count: 0, cardKey: "anger", name: "Anger")
        var back = without
        back.wanted = ListRules.settingWanted(without.wanted, count: 1, cardKey: "anger", name: "Anger")
        expectTwoSteps(start, without, back, ["Remove Anger from Wanted", "Add Anger to Wanted"])
    }

    @Test func aDeckCardBackWithoutItsPrintingIsTwoSteps() {
        var start = GameUserFile()
        let card = DeckCard(cardKey: "anger", name: "Anger", section: "deck", count: 1, productID: 7)
        start.decks = [Deck(id: "d", name: "Wind", format: "constructed", active: false, cards: [card])]
        var without = start
        without.decks[0] = DeckRules.setting(start.decks[0], count: 0, cardKey: "anger", name: "Anger", section: "deck")
        var back = without
        back.decks[0] = DeckRules.setting(without.decks[0], count: 1, cardKey: "anger", name: "Anger", section: "deck")
        expectTwoSteps(start, without, back, ["Remove Anger from Wind", "Add Anger to Wind"])
    }

    @Test func undoThenRedoGivesTheFileBack() throws {
        var history = UndoHistory()
        let start = GameUserFile()
        let one = record([1], at: [0], from: start, in: &history)
        let poppedUndo = history.undo(from: one)
        let undone = try #require(poppedUndo)
        #expect(undone.file == start)
        #expect(history.undoName == nil)
        #expect(history.redoName == undone.name)
        let poppedRedo = history.redo(from: undone.file)
        let redone = try #require(poppedRedo)
        #expect(redone.file == one)
        #expect(redone.name == undone.name)
        #expect(history.redoName == nil)
        #expect(history.undoName == undone.name)
        #expect(history.redo(from: redone.file) == nil)
    }

    @Test func aChangeAfterAnUndoEndsRedo() throws {
        var history = UndoHistory()
        let one = record([1], at: [0], from: GameUserFile(), in: &history)
        let poppedUndo = history.undo(from: one)
        let undone = try #require(poppedUndo)
        #expect(history.redoName != nil)
        record([2], at: [5], from: undone.file, in: &history)
        #expect(history.redoName == nil)
    }

    @Test func aChangeAfterAnUndoOrRedoNeverJoins() throws {
        var history = UndoHistory()
        // Two steps of one card; after the undo the older one is on top and less than a second old.
        let two = record([1, 2], at: [0, 1.0], from: GameUserFile(), in: &history)
        let poppedUndo = history.undo(from: two)
        let undone = try #require(poppedUndo)
        let again = record([2], at: [0.5], from: undone.file, in: &history)
        #expect(undoCount(history, from: again) == 2)

        let poppedBack = history.undo(from: again)
        let back = try #require(poppedBack)
        let poppedRedo = history.redo(from: back.file)
        let redone = try #require(poppedRedo)
        let more = record([3], at: [0.6], from: redone.file, in: &history)
        #expect(undoCount(history, from: more) == 3)
    }

    @Test func theHundredAndFirstStepDropsTheOldest() throws {
        var history = UndoHistory()
        var current = record(Array(1...101), at: (0..<101).map { TimeInterval($0 * 2) }, from: GameUserFile(),
                             in: &history)
        var undos = 0
        while let step = history.undo(from: current) {
            current = step.file
            undos += 1
        }
        #expect(undos == 100)
        #expect(count(current) == 1)
    }

    /// Steps since a mark, and whether one of them fell off at the limit.
    @Test func stepsSinceAMark() {
        var history = UndoHistory()
        var file = GameUserFile()
        for serial in 1...3 {
            let next = setting(file, serial)
            _ = history.record(before: file, after: next, at: date(Double(serial) * 10), serial: serial)
            file = next
        }
        #expect(history.steps(since: 1) == (2, true))
        #expect(history.steps(since: 3) == (0, true))
        #expect(UndoHistory(lostThrough: 2).steps(since: 1) == (0, false))
        for serial in 4...(UndoHistory.limit + 2) {
            let next = setting(file, serial)
            _ = history.record(before: file, after: next, at: date(Double(serial) * 10), serial: serial)
            file = next
        }
        #expect(history.steps(since: 2) == (UndoHistory.limit, true))
        #expect(history.steps(since: 1) == (UndoHistory.limit, false))
    }
}

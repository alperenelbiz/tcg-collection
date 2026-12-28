import Foundation

/// The undo and redo steps of one game: whole game files, so a step puts back exactly what a change took.
/// Memory only. It never reads a clock: the caller says when a change was made.
nonisolated struct UndoHistory: Sendable {
    static let limit = 100
    /// Two changes of one count closer than this are one step: a few fast clicks are one thing to take back.
    static let joinInterval: TimeInterval = 1

    private struct Step: Sendable {
        var before: GameUserFile
        var name: ChangeName
        /// When the last change of the step was made.
        var changed: Date
        /// Goes up from step to step (`UserLibrary`): tells the steps made after a mark.
        var serial = 0
    }

    private var undoSteps: [Step] = []
    private var redoSteps: [(file: GameUserFile, name: ChangeName, serial: Int)] = []
    /// Only the step the last change made may take the next one: not one an undo, a redo or a dropped step uncovered.
    private var canJoin = false
    /// Every step up to this serial may be gone: dropped at the limit, or with a history another device's change ended.
    private var lostThrough = 0

    init(lostThrough: Int = 0) { self.lostThrough = lostThrough }

    /// How many of the steps made after `mark` can be taken back, and whether they are all of them.
    func steps(since mark: Int) -> (count: Int, isComplete: Bool) {
        (undoSteps.count { $0.serial > mark }, lostThrough <= mark)
    }

    /// The step a redo makes again was made after `mark`.
    func redoIsNewer(than mark: Int) -> Bool { redoSteps.last.map { $0.serial > mark } ?? false }

    /// The next change is a step of its own.
    mutating func endJoin() { canJoin = false }

    /// Nil: nothing to undo.
    var undoName: ChangeName? { undoSteps.last?.name }
    var redoName: ChangeName? { redoSteps.last?.name }

    /// `name` nil: made from the two files. Returns the step's name after joining; nil when a joined step ended where
    /// it began and was dropped.
    mutating func record(before: GameUserFile, after: GameUserFile, name: ChangeName? = nil, at date: Date,
                         serial: Int = 0)
        -> ChangeName? {
        redoSteps = []
        let change = name ?? ChangeName.of(before: before, after: after)
        if canJoin, let step = undoSteps.last, let subject = step.name.subject, subject == change.subject,
           (0..<Self.joinInterval).contains(date.timeIntervalSince(step.changed)) {
            // Looked for before naming: two equal files have no name of their own.
            if step.before == after {
                undoSteps.removeLast()
                canJoin = false
                return nil
            }
            // Together the two must still be a change of that one count. A card taken off and put back without its
            // condition, pin, printing or place is not: it stays two steps, so both can be taken back by name.
            let joined = ChangeName.of(before: step.before, after: after)
            if joined.subject == subject {
                undoSteps[undoSteps.count - 1].name = joined
                undoSteps[undoSteps.count - 1].changed = date
                return joined
            }
        }
        undoSteps.append(Step(before: before, name: change, changed: date, serial: serial))
        if undoSteps.count > Self.limit { lostThrough = undoSteps.removeFirst().serial }
        canJoin = true
        return change
    }

    /// The file to put back, and what is undone; nil with nothing to undo. `current` becomes the redo state.
    /// `steps`: that many at once, called `name`; one redo makes them again.
    mutating func undo(from current: GameUserFile, steps: Int = 1, name: ChangeName? = nil)
        -> (file: GameUserFile, name: ChangeName)? {
        guard steps > 0, undoSteps.count >= steps else { return nil }
        let first = undoSteps[undoSteps.count - steps], last = undoSteps[undoSteps.count - 1]
        undoSteps.removeLast(steps)
        let undone = name ?? last.name
        redoSteps.append((current, undone, last.serial))
        canJoin = false
        return (first.before, undone)
    }

    /// The file to put back, and what is redone; nil with nothing to redo. `current` becomes the undo state.
    mutating func redo(from current: GameUserFile) -> (file: GameUserFile, name: ChangeName)? {
        guard let step = redoSteps.popLast() else { return nil }
        // The date is never compared: `canJoin` is false until the next recorded step.
        undoSteps.append(Step(before: current, name: step.name, changed: .distantPast, serial: step.serial))
        canJoin = false
        return (step.file, step.name)
    }

    /// An event's deck copy that was not put back, and the one the event kept instead.
    struct KeptDeck: Sendable {
        let event: String
        let refused: EventDeck?
        let kept: EventDeck?
    }

    /// The steps next to the one just taken hold the refused copy too, though they are about something else: they get the
    /// kept one, up to the first step with another copy ("Change deck…" can still be taken back).
    mutating func keep(_ decks: [KeptDeck]) {
        func keep(_ deck: KeptDeck, in file: inout GameUserFile) -> Bool {
            guard let i = file.events.firstIndex(where: { $0.id == deck.event }),
                  file.events[i].deck == deck.refused else { return false }
            file.events[i].deck = deck.kept
            return true
        }
        for deck in decks {
            for i in undoSteps.indices.reversed() { guard keep(deck, in: &undoSteps[i].before) else { break } }
            for i in redoSteps.indices.reversed() { guard keep(deck, in: &redoSteps[i].file) else { break } }
        }
    }
}

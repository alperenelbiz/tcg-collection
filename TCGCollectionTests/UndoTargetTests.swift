import Testing
@testable import TCGCollection2

/// What Cmd-Z takes back: the text being typed or the last change of the game (efficiency step 1).
struct UndoTargetTests {
    @Test func aCardChangedAfterTypingIsUndoneFirst() {
        #expect(UndoTarget.choose(textCanUndo: true, textIsNewer: false, hasStep: true) == .library)
    }

    @Test func textTypedLastIsUndoneFirst() {
        #expect(UndoTarget.choose(textCanUndo: true, textIsNewer: true, hasStep: true) == .text)
    }

    @Test func textIsUndoneWithoutAStep() {
        #expect(UndoTarget.choose(textCanUndo: true, textIsNewer: false, hasStep: false) == .text)
    }

    @Test func nothingToUndo() {
        #expect(UndoTarget.choose(textCanUndo: false, textIsNewer: true, hasStep: false) == .none)
    }

    /// The typed text is gone already (its field has nothing left to undo): the card is next.
    @Test func aStepIsUndoneOnceTheTextHasNothingLeft() {
        #expect(UndoTarget.choose(textCanUndo: false, textIsNewer: true, hasStep: true) == .library)
    }
}

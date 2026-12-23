import Testing
import Foundation
@testable import TCGCollection2

@MainActor struct UndoGestureTests {
    private let gesture = UndoGesture()
    private let manager = UndoManager()

    init() {
        // No run loop closes a test's groups.
        manager.groupsByEvent = false
    }

    private func sync(_ name: String?, _ calls: Calls) {
        gesture.sync(manager, undoName: name.map { ChangeName(menu: $0, done: $0) },
                     undo: { calls.made.append("undo") }, redo: { calls.made.append("redo") })
    }

    @MainActor private final class Calls { var made: [String] = [] }

    @Test func theManagerHoldsTheNewestStepOnly() {
        let calls = Calls()
        sync("Add Anger", calls)
        sync("Add Fog", calls)
        #expect(manager.undoActionName == "Add Fog")
        manager.undo()
        #expect(!manager.canUndo)
        #expect(calls.made == ["undo"])
    }

    @Test func undoThenRedoThroughTheManager() {
        let calls = Calls()
        sync("Add Anger", calls)
        manager.undo()
        #expect(manager.redoActionName == "Add Anger")
        manager.redo()
        #expect(calls.made == ["undo", "redo"])
        #expect(manager.undoActionName == "Add Anger")
    }

    /// The library changes its names inside the manager's own undo: a sync then must leave the redo alone.
    @Test func aSyncDuringTheUndoKeepsTheRedo() {
        let calls = Calls()
        gesture.sync(manager, undoName: ChangeName(menu: "Add Anger", done: ""),
                     undo: { sync("Add Fog", calls) }, redo: {})
        manager.undo()
        #expect(manager.redoActionName == "Add Anger")
        #expect(!manager.canUndo)
    }

    @Test func noStepClearsTheManager() {
        let calls = Calls()
        sync("Add Anger", calls)
        sync(nil, calls)
        #expect(!manager.canUndo)
    }

    /// The scene's manager groups by event, unlike the one above.
    @Test func oneUndoTakesTheStepWithAManagerThatGroupsByEvent() {
        let calls = Calls()
        manager.groupsByEvent = true
        sync("Add Anger", calls)
        #expect(manager.undoActionName == "Add Anger")
        manager.undo()
        #expect(calls.made == ["undo"])
        #expect(manager.redoActionName == "Add Anger")
    }
}

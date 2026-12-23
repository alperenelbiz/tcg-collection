import Foundation

/// Mirrors the library's newest undo step into the scene's `UndoManager`, so that shake and the three-finger swipe
/// work. The library keeps the steps: the manager never holds more than the newest one. The redo of a step the gesture
/// has just undone stays only while no earlier step is left: more steps back win over a redo.
@MainActor final class UndoGesture {
    private weak var manager: UndoManager?
    private var undo: () -> Void = {}
    private var redo: () -> Void = {}
    /// The name of the action on the manager's redo stack, after an undo through the manager.
    private var redoable: String?

    /// The manager does not retain its targets.
    isolated deinit {
        manager?.removeAllActions(withTarget: self)
    }

    /// `undoName` nil: the manager is left without an action of this object, but for the redo of its own undo while
    /// the library's `redoName` is still that step. Does nothing while the manager undoes or
    /// redoes, where removing and registering would break its stacks.
    func sync(_ manager: UndoManager?, undoName: ChangeName?, redoName: ChangeName?, undo: @escaping () -> Void,
              redo: @escaping () -> Void) {
        if let manager, manager.isUndoing || manager.isRedoing { return }
        let keepsRedo = undoName == nil && manager === self.manager && redoable != nil && redoable == redoName?.menu
        self.undo = undo
        self.redo = redo
        if keepsRedo { return }
        self.manager?.removeAllActions(withTarget: self)
        manager?.removeAllActions(withTarget: self)
        self.manager = manager
        redoable = nil
        guard let manager, let undoName else { return }
        register(on: manager, name: undoName.menu, redoes: false)
    }

    /// One action that runs `undo` or `redo` and registers the other one, which the manager puts on its other stack.
    private func register(on manager: UndoManager, name: String, redoes: Bool) {
        // Without a group of its own a manager that does not group by event raises.
        manager.beginUndoGrouping()
        manager.registerUndo(withTarget: self) { gesture in
            MainActor.assumeIsolated {
                guard let manager = gesture.manager else { return }
                gesture.redoable = redoes ? nil : name
                gesture.register(on: manager, name: name, redoes: !redoes)
                if redoes { gesture.redo() } else { gesture.undo() }
            }
        }
        manager.setActionName(name)
        manager.endUndoGrouping()
    }
}

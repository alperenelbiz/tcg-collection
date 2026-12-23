/// What Cmd-Z (and Shift-Cmd-Z) acts on. The app's Undo and Redo replace the system's in the Edit menu, which also
/// served the text fields, so the command chooses between the two.
nonisolated enum UndoTarget: Equatable {
    /// The text with the keyboard focus.
    case text
    /// The last change of the game on screen.
    case library
    case none

    /// The thing done last is taken back first. `textIsNewer`: the text was typed after the last change of a game;
    /// `hasStep`: the game on screen has a step to undo (or to redo).
    static func choose(textCanUndo: Bool, textIsNewer: Bool, hasStep: Bool) -> UndoTarget {
        if textCanUndo, textIsNewer || !hasStep { return .text }
        return hasStep ? .library : .none
    }
}

/// What the window says of undoing, read by the Mac's `TextUndoWatcher` just before a command needs it.
nonisolated struct TextUndo: Equatable {
    /// The text with the keyboard focus has something to undo, or to redo.
    var canUndo = false
    var canRedo = false
    /// A sheet or a system dialog is on a window, also one the model has no flag for ("Delete Wind?", a save panel).
    var dialogOpen = false
    /// The window with the keyboard focus shows the game: not Settings, and not no window (all closed or minimised). Only
    /// there may a command change a card, where the change is seen. True until the watcher has read it.
    var mainWindowIsKey = true
    /// An input method is composing in the focused text (marked text): the key is for what is being typed, not for a card.
    var isComposing = false
}

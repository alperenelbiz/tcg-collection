import SwiftUI

/// Undo and redo of the game on screen, and the message after a change (efficiency step 1). The steps are the library's
/// (`UserLibrary.undo`); the stored properties are in `AppModel.swift` (an extension cannot hold them).
extension AppModel {
    // MARK: The message

    /// The last change, while its message shows: of the game on screen, for `messageTime`, not under a sheet. After an
    /// import of two games it may be the other game's: then there is no message.
    var changeMessage: LibraryChange? {
        guard let change = library.lastChange, change.game == gameID, change.id != dismissedChange, !showsSheet else {
            return nil
        }
        return change
    }

    func dismissChangeMessage() { dismissedChange = library.lastChange?.id }

    /// A VoiceOver user first hears the message, then has to find its button.
    nonisolated static func messageDuration(voiceOver: Bool) -> Duration { .seconds(voiceOver ? 20 : 6) }

    static var voiceOverIsOn: Bool {
        #if os(macOS)
        NSWorkspace.shared.isVoiceOverEnabled
        #else
        UIAccessibility.isVoiceOverRunning
        #endif
    }

    /// For as long as the model lives: gives each new change its time, and says its message to VoiceOver once. Here and
    /// not in the message's view: every window shows that view, and a sheet may cover it when the change is made.
    func watchChangeMessage() {
        let library = library
        let changes = Observations { [weak self] in (library.lastChange?.id, self?.changeMessage) }
        Task { [weak self] in
            var timed: Int?, announced: Int?
            for await (id, message) in changes {
                guard let self else { return }
                if let id, id != timed {
                    timed = id
                    self.messageLeavesLater(id)
                }
                if let message, message.id != announced {
                    announced = message.id
                    var text = AttributedString(message.text)
                    // The press of the control that made the change is read at the same moment: this is not cut off by it.
                    text.accessibilitySpeechAnnouncementPriority = .high
                    AccessibilityNotification.Announcement(text).post()
                }
            }
        }
    }

    /// Only this change's message leaves: a newer one has its own time.
    private func messageLeavesLater(_ id: Int) {
        let time = messageTime()
        Task { [weak self] in
            try? await Task.sleep(for: time)
            guard let self, self.library.lastChange?.id == id else { return }
            self.dismissChangeMessage()
        }
    }

    // MARK: The commands

    /// Takes back the last change of the game on screen. Nothing while a sheet is open: its content was made from what
    /// the game holds now.
    func undo() {
        guard !showsSheet else { return }
        library.undo(game: gameID)
    }

    /// Makes the change taken back last again, as `undo`.
    func redo() {
        guard !showsSheet else { return }
        library.redo(game: gameID)
    }

    /// A person typed (or undid typing) in any text field.
    func textWasTyped() { typedAfterChange = library.changesSaid }

    /// Nothing was changed since the last typing.
    private var textIsNewer: Bool { typedAfterChange == library.changesSaid }

    private func step(_ name: ChangeName?) -> ChangeName? { showsSheet || textUndo.dialogOpen ? nil : name }

    var undoTarget: UndoTarget {
        .choose(textCanUndo: textUndo.canUndo, textIsNewer: textIsNewer, hasStep: step(library.undoName(game: gameID)) != nil)
    }

    var redoTarget: UndoTarget {
        .choose(textCanUndo: textUndo.canRedo, textIsNewer: textIsNewer, hasStep: step(library.redoName(game: gameID)) != nil)
    }

    /// "Undo Add Anger"; plain "Undo" for text, and with nothing to undo.
    var undoTitle: String { Self.title("Undo", undoTarget, library.undoName(game: gameID)) }
    var redoTitle: String { Self.title("Redo", redoTarget, library.redoName(game: gameID)) }

    private static func title(_ verb: String, _ target: UndoTarget, _ name: ChangeName?) -> String {
        guard target == .library, let name else { return verb }
        return "\(verb) \(name.menu)"
    }
}

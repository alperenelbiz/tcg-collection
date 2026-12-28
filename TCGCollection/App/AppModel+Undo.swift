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

    /// False for `messageClickDelay` after every change: the message lets clicks through to what lies under it.
    var messageTakesClicks: Bool { library.lastChange.map { $0.id == clickableChange } ?? false }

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
                    self.messageTakesClicksLater(id)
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

    /// Only this change's message: a newer one starts the time again.
    private func messageTakesClicksLater(_ id: Int) {
        let delay = messageClickDelay
        Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard let self, self.library.lastChange?.id == id else { return }
            self.clickableChange = id
        }
    }

    /// Only this change's message leaves: a newer one has its own time.
    private func messageLeavesLater(_ id: Int) {
        let time = messageTime()
        Task { [weak self] in
            try? await Task.sleep(for: time)
            while self?.menuIsOpen == true { try? await Task.sleep(for: .milliseconds(200)) }
            guard let self, self.library.lastChange?.id == id else { return }
            self.dismissChangeMessage()
        }
    }

    // MARK: The commands

    /// The iPhone has one window, and its dialogs cover the message.
    static var aWindowHasADialog: Bool {
        #if os(macOS)
        NSApp.windows.contains { $0.attachedSheet != nil }
        #else
        false
        #endif
    }

    /// Takes back the last change of the game on screen. Nothing while a sheet or a dialog is open, on any window: it was
    /// made from what the game holds now. The dialog is looked for here: the message's button calls this too.
    func undo() {
        guard !showsSheet, !dialogIsOpen() else { return }
        withNotesSaved { library.undo(game: gameID) }
    }

    /// The message's button: `undo`, or every step the message stands for at once (`LibraryChange.steps`).
    /// With notes being typed it only saves them: the message names another change, and the notes' own comes with "Undo".
    func undoChangeMessage() {
        if hasUnsavedNotes, !showsSheet, !dialogIsOpen() {
            for id in notesInWork { saveNotes(of: id, game: gameID) }
            return
        }
        guard let change = changeMessage, change.canUndo, change.steps > 1 else { return undo() }
        guard !showsSheet, !dialogIsOpen() else { return }
        library.undo(game: change.game, steps: change.steps, name: change.name)
    }

    /// Makes the change taken back last again, as `undo`.
    func redo() {
        guard !showsSheet, !dialogIsOpen() else { return }
        withNotesSaved { library.redo(game: gameID) }
    }

    /// What the iPhone's undo gesture would take back, and make again. Nothing under a sheet or a dialog: it must not change
    /// what lies under it. In Quick Add only what was added there, on a deck's screens only what was changed since they were
    /// opened: the rest is out of sight.
    var gestureUndoName: ChangeName? {
        coversUndo || showsQuickAdd && !quickAdd.canUndo ? nil : deckScreenUndoName
    }

    var gestureRedoName: ChangeName? {
        if coversUndo || showsQuickAdd && !quickAdd.canRedo { return nil }
        if let deckUndoMark, !library.redoIsNewer(game: gameID, than: deckUndoMark) { return nil }
        return library.redoName(game: gameID)
    }

    // MARK: A deck's screens on the iPhone

    /// The screen shown has changed: a deck's screens begin their own steps. The deck's creation came before.
    func markDeckScreen() {
        if case .deck = screen { deckUndoMark = library.markSteps(game: gameID) } else { deckUndoMark = nil }
    }

    /// What Undo in the bar of a deck's screens takes back. With no deck on screen, the game's last change.
    var deckScreenUndoName: ChangeName? {
        if let deckUndoMark, library.steps(game: gameID, since: deckUndoMark).count == 0 { return nil }
        return library.undoName(game: gameID)
    }

    /// The open deck panel shows the change itself: a new count in this deck. Its message would only cover cards.
    var panelShowsChange: Bool {
        guard deckPanelOpen, changeMessage?.canUndo == true, case .deck(let shown) = screen,
              case .deckCard(let deck, _)? = library.undoName(game: gameID)?.subject else { return false }
        return deck == shown
    }

    /// A person typed (or undid typing) in any text field.
    func textWasTyped() { typedAfterChange = library.changesSaid }

    /// Nothing was changed since the last typing.
    private var textIsNewer: Bool { typedAfterChange == library.changesSaid }

    private func step(_ name: ChangeName?) -> ChangeName? {
        showsSheet || textUndo.dialogOpen || !textUndo.mainWindowIsKey || textUndo.isComposing ? nil : name
    }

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

#if os(macOS)
import AppKit
import SwiftUI

/// Undo or Redo, as the Edit menu and the keyboard give them.
enum UndoCommand {
    case undo, redo

    /// Cmd-Z and Shift-Cmd-Z; nil for any other key.
    init?(_ event: NSEvent) {
        // The character Cmd gives: a "z" also on a Russian or an Arabic keyboard. The one without modifiers is not, and on
        // "Dvorak – QWERTY ⌘" it is the "z" of another key.
        guard event.characters?.lowercased() == "z" else { return nil }
        switch event.modifierFlags.intersection([.command, .shift, .option, .control]) {
        case .command: self = .undo
        case [.command, .shift]: self = .redo
        default: return nil
        }
    }

    /// False when there is nothing to take back.
    @discardableResult func run(_ model: AppModel, keyWindow: NSWindow?) -> Bool {
        switch self == .undo ? model.undoTarget : model.redoTarget {
        case .text:
            // From the focused text up to its window, which answers with that text's undo manager.
            keyWindow?.firstResponder?.tryToPerform(Selector((self == .undo ? "undo:" : "redo:")), with: nil)
            // The text was changed last now. A search field does not always post that change.
            model.textWasTyped()
        case .library:
            if self == .undo { model.undo() } else { model.redo() }
        case .none:
            return false
        }
        return true
    }
}

/// Edit › Undo and Redo, in place of the system's. A view of its own, so a change redraws only these two items. They serve
/// the click; the keys shown beside them are handled by `TextUndoWatcher`.
struct UndoCommands: View {
    let model: AppModel?

    var body: some View {
        // `UndoTarget.none` in full: a bare `.none` here would be the Optional's.
        let undo = model?.undoTarget ?? UndoTarget.none, redo = model?.redoTarget ?? UndoTarget.none
        Button(model?.undoTitle ?? "Undo") { run(.undo) }
            .keyboardShortcut("z", modifiers: .command)
            .disabled(undo == .none)
        Button(model?.redoTitle ?? "Redo") { run(.redo) }
            .keyboardShortcut("z", modifiers: [.command, .shift])
            .disabled(redo == .none)
    }

    private func run(_ command: UndoCommand) {
        if let model { command.run(model, keyWindow: NSApp.keyWindow) }
    }
}

/// Marks the window it is in as a main window of the app, one that shows a game (`RootView` holds it). A window's title
/// and class do not tell it from Settings.
struct MainWindowMark: NSViewRepresentable {
    private static let windows = NSHashTable<NSWindow>.weakObjects()

    static func isMain(_ window: NSWindow) -> Bool { windows.contains(window) }

    func makeNSView(context: Context) -> NSView { MarkView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class MarkView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { MainWindowMark.windows.add(window) }
        }
    }
}

/// Keeps the Undo and Redo commands true at the two moments they are used: when their key is pressed and when the menu bar
/// opens. AppKit posts nothing when a text's undo manager or the keyboard focus changes, so both are read then.
///
/// It carries out the keys itself, before the menu sees them: on macOS 27 SwiftUI writes a command's `disabled` into its menu
/// item only when the menu opens, and later than the key that changed it, so an item left off swallowed Cmd-Z (probed
/// 2026-12-23; `menuNeedsUpdate` of the menu's delegate brought it up to date only sometimes).
final class TextUndoWatcher {
    private let model: AppModel

    /// Watches for as long as the app runs: made once, by the app's delegate.
    init(model: AppModel) {
        self.model = model
        NotificationCenter.default.addObserver(self, selector: #selector(textDidChange), name: NSText.didChangeNotification,
                                               object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(menuWillShow),
                                               name: NSMenu.didBeginTrackingNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(menuDidClose),
                                               name: NSMenu.didEndTrackingNotification, object: nil)
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return Self.handle(event, model: self.model, keyWindow: NSApp.keyWindow) ? nil : event
        }
    }

    /// True when the event was Undo or Redo and there was something to take back.
    static func handle(_ event: NSEvent, model: AppModel, keyWindow: NSWindow?) -> Bool {
        guard let command = UndoCommand(event) else { return false }
        read(model, keyWindow: keyWindow)
        return command.run(model, keyWindow: keyWindow)
    }

    private static func read(_ model: AppModel, keyWindow: NSWindow?) {
        let now = state(keyWindow: keyWindow, dialogOpen: model.dialogIsOpen())
        if model.textUndo != now { model.textUndo = now }
    }

    @objc private func textDidChange(_ note: Notification) {
        if Self.isTyped(isEmpty: (note.object as? NSText)?.string.isEmpty ?? false, event: NSApp.currentEvent) { model.textWasTyped() }
    }

    /// False when the app itself emptied a field after Enter (Quick Add, a deck's card search): AppKit posts the same
    /// notification, and Cmd-Z would bring the text back instead of taking back the card just added. A person empties a text
    /// with a key that is not Return.
    static func isTyped(isEmpty: Bool, event: NSEvent?) -> Bool {
        guard isEmpty else { return true }
        guard let event, event.type == .keyDown else { return false }
        return event.keyCode != 36 && event.keyCode != 76
    }
    @objc private func menuWillShow() {
        model.menuIsOpen = true
        Self.read(model, keyWindow: NSApp.keyWindow)
    }
    @objc private func menuDidClose() { model.menuIsOpen = false }

    static func state(keyWindow: NSWindow?, dialogOpen: Bool) -> TextUndo {
        // Only a text that can be typed in: a selectable text may share the window's undo manager.
        let focused = keyWindow?.firstResponder as? NSTextView
        let text = focused.flatMap { $0.isEditable ? $0.undoManager : nil }
        return TextUndo(canUndo: text?.canUndo ?? false, canRedo: text?.canRedo ?? false, dialogOpen: dialogOpen,
                        mainWindowIsKey: keyWindow.map(MainWindowMark.isMain) ?? false,
                        isComposing: focused?.hasMarkedText() ?? false)
    }
}
#endif

#if os(macOS)
import AppKit
import SwiftUI

/// Edit › Undo and Redo, in place of the system's. A view of its own, so a change redraws only these two items.
struct UndoCommands: View {
    let model: AppModel?

    var body: some View {
        // `UndoTarget.none` in full: a bare `.none` here would be the Optional's.
        let undo = model?.undoTarget ?? UndoTarget.none, redo = model?.redoTarget ?? UndoTarget.none
        Button(model?.undoTitle ?? "Undo") { run(model?.undoTarget, text: "undo:") { model?.undo() } }
            .keyboardShortcut("z", modifiers: .command)
            .disabled(undo == .none)
        Button(model?.redoTitle ?? "Redo") { run(model?.redoTarget, text: "redo:") { model?.redo() } }
            .keyboardShortcut("z", modifiers: [.command, .shift])
            .disabled(redo == .none)
    }

    private func run(_ target: UndoTarget?, text action: String, library: () -> Void) {
        switch target {
        case .text:
            // The window answers it with the undo manager of its focused text, as for the system's own command.
            NSApp.sendAction(Selector((action)), to: nil, from: nil)
            // The text was changed last now. A search field does not always post that change.
            model?.textWasTyped()
        case .library: library()
        case .some(.none), nil: break
        }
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

/// Keeps the Undo and Redo commands true at the two moments they are used: before a Cmd key is handled, and when the
/// menu bar opens. AppKit posts nothing when a text's undo manager or the keyboard focus changes, so both are read then.
///
/// A key also needs the Edit menu itself brought up to date: on macOS 27 SwiftUI writes a command's title and its
/// `disabled` into the menu item only when the menu is about to open (probed 2026-12-23: 5 s after the change the item
/// was still off, and Cmd-Z did nothing).
final class TextUndoWatcher {
    private let model: AppModel

    /// Watches for as long as the app runs: made once, by the app's delegate.
    init(model: AppModel) {
        self.model = model
        NotificationCenter.default.addObserver(self, selector: #selector(textDidChange), name: NSText.didChangeNotification,
                                               object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(menuWillShow),
                                               name: NSMenu.didBeginTrackingNotification, object: nil)
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.modifierFlags.contains(.command) {
                self?.read()
                self?.updateEditMenu()
            }
            return event
        }
    }

    @objc private func textDidChange() { model.textWasTyped() }
    @objc private func menuWillShow() { read() }

    private func read() {
        let now = Self.state(keyWindow: NSApp.keyWindow, dialogOpen: model.dialogIsOpen())
        if model.textUndo != now { model.textUndo = now }
    }

    static func state(keyWindow: NSWindow?, dialogOpen: Bool) -> TextUndo {
        // Only a text that can be typed in: a selectable text may share the window's undo manager.
        let text = (keyWindow?.firstResponder as? NSTextView).flatMap { $0.isEditable ? $0.undoManager : nil }
        return TextUndo(canUndo: text?.canUndo ?? false, canRedo: text?.canRedo ?? false, dialogOpen: dialogOpen,
                        mainWindowIsKey: keyWindow.map(MainWindowMark.isMain) ?? false)
    }

    private func updateEditMenu() {
        let menus = NSApp.mainMenu?.items.compactMap(\.submenu) ?? []
        guard let edit = menus.first(where: { $0.items.contains { $0.keyEquivalent.lowercased() == "z" } }) else { return }
        edit.delegate?.menuNeedsUpdate?(edit)
    }
}
#endif

#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TCGCollection2

/// What the Undo command reads of the window with the keyboard focus. The windows are never shown.
@MainActor struct TextUndoWatcherTests {
    private func window(_ content: some View) -> NSWindow {
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled],
                              backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: content)
        window.layoutIfNeeded()
        return window
    }

    @Test func onlyAWindowWithTheMarkIsAMainWindow() {
        let main = window(Color.clear.background { MainWindowMark() }), settings = window(Text("Settings"))
        #expect(TextUndoWatcher.state(keyWindow: main, dialogOpen: false).mainWindowIsKey)
        #expect(!TextUndoWatcher.state(keyWindow: settings, dialogOpen: false).mainWindowIsKey)
        #expect(!TextUndoWatcher.state(keyWindow: nil, dialogOpen: false).mainWindowIsKey)
        // Back from Settings.
        #expect(TextUndoWatcher.state(keyWindow: main, dialogOpen: false).mainWindowIsKey)
    }

    @Test func aDialogIsPassedOn() {
        #expect(TextUndoWatcher.state(keyWindow: nil, dialogOpen: true).dialogOpen)
    }

    /// The undo state of the focused text, in any window; not of a text that cannot be typed in.
    @Test func theFocusedTextSaysWhatItCanUndo() throws {
        let settings = window(Text("Settings"))
        let text = NSTextView(frame: CGRect(x: 0, y: 0, width: 100, height: 40))
        text.allowsUndo = true
        settings.contentView = text
        settings.makeFirstResponder(text)
        #expect(!TextUndoWatcher.state(keyWindow: settings, dialogOpen: false).canUndo)
        let undo = try #require(text.undoManager)
        undo.registerUndo(withTarget: text) { _ in }
        #expect(TextUndoWatcher.state(keyWindow: settings, dialogOpen: false).canUndo)
        text.isEditable = false
        #expect(!TextUndoWatcher.state(keyWindow: settings, dialogOpen: false).canUndo)
    }
}
#endif

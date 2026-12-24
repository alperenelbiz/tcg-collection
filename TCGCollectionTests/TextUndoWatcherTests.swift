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

    // MARK: The keys

    private func model() async -> AppModel {
        let root = FileManager.default.temporaryDirectory.appending(path: "tcg-keys-\(UUID().uuidString)")
        let model = AppModel(options: .init(arguments: ["app", "-store", root.path, "-offline", "YES", "-game", "riftbound"]),
                             catalogClient: NoNetwork(), archiveClient: NoNetwork(), fetcher: NoNetwork())
        await model.start()
        return model
    }

    /// Z as the window server sends it.
    private func z(_ flags: CGEventFlags) throws -> NSEvent {
        let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 6, keyDown: true))
        event.flags = flags
        return try #require(NSEvent(cgEvent: event))
    }

    @Test func onlyCmdZAndShiftCmdZAreTheCommands() throws {
        #expect(try UndoCommand(z(.maskCommand)) == .undo)
        #expect(try UndoCommand(z([.maskCommand, .maskAlphaShift])) == .undo)              // Caps Lock
        #expect(try UndoCommand(z([.maskCommand, .maskShift])) == .redo)
        #expect(try UndoCommand(z([])) == nil)
        #expect(try UndoCommand(z([.maskCommand, .maskAlternate])) == nil)
    }

    /// "Dvorak – QWERTY ⌘": Cmd changes the letters, so the key that types "z" is Cmd-/ and Cmd-Z is the key that types ";".
    @Test func theCharacterCmdGivesDecides() throws {
        func key(_ characters: String, plain: String) throws -> NSEvent {
            try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
                                          windowNumber: 0, context: nil, characters: characters,
                                          charactersIgnoringModifiers: plain, isARepeat: false, keyCode: 0))
        }
        #expect(try UndoCommand(key("/", plain: "z")) == nil)
        #expect(try UndoCommand(key("z", plain: ";")) == .undo)
        #expect(try UndoCommand(key("z", plain: "я")) == .undo)                            // Russian
    }

    /// An input method is composing in the focused text: Cmd-Z is not for the card added before.
    @Test func noCardIsUndoneWhileTextIsComposed() async throws {
        let model = await model()
        model.library.setCount(1, game: "riftbound", key: PrintingKey(productID: 7, finish: "Normal"), name: "Anger")
        let main = window(Color.clear.background { MainWindowMark() })
        let text = NSTextView(frame: CGRect(x: 0, y: 0, width: 100, height: 40))
        try #require(main.contentView).addSubview(text)
        #expect(main.makeFirstResponder(text))
        text.setMarkedText("か", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: 0, length: 0))
        #expect(text.hasMarkedText())
        #expect(try !TextUndoWatcher.handle(z(.maskCommand), model: model, keyWindow: main))
        #expect(model.library.rows(game: "riftbound").count == 1)
        text.unmarkText()
        #expect(try TextUndoWatcher.handle(z(.maskCommand), model: model, keyWindow: main))
        #expect(model.library.rows(game: "riftbound").isEmpty)
    }

    /// Typing in a sheet of the app (New Deck, Rename, the paste editor): each key acts at once, whatever the menu shows,
    /// and the card added before stays.
    @Test(arguments: [true, false]) func theKeysUndoTypingInASheetAndNoCard(field: Bool) async throws {
        let model = await model()
        let anger = PrintingKey(productID: 7, finish: "Normal")
        model.library.setCount(1, game: "riftbound", key: anger, name: "Anger")
        model.showsNewDeck = true

        let sheet = window(Text(""))
        let editor: NSTextView
        if field {
            let name = NSTextField(string: "Wind")                             // edited in the window's field editor
            sheet.contentView = name
            sheet.makeFirstResponder(name)
            editor = try #require(sheet.firstResponder as? NSTextView)
        } else {
            editor = NSTextView(frame: CGRect(x: 0, y: 0, width: 100, height: 40))
            editor.allowsUndo = true
            editor.string = "Wind"
            sheet.contentView = editor
            sheet.makeFirstResponder(editor)
        }
        editor.insertText("y", replacementRange: NSRange(location: 4, length: 0))
        #expect(editor.string == "Windy")
        for _ in 0..<2 {
            #expect(try TextUndoWatcher.handle(z(.maskCommand), model: model, keyWindow: sheet))
            #expect(editor.string == "Wind")
            #expect(try TextUndoWatcher.handle(z([.maskCommand, .maskShift]), model: model, keyWindow: sheet))
            #expect(editor.string == "Windy")
        }
        #expect(try TextUndoWatcher.handle(z(.maskCommand), model: model, keyWindow: sheet))
        #expect(try !TextUndoWatcher.handle(z(.maskCommand), model: model, keyWindow: sheet))   // nothing typed is left
        #expect(editor.string == "Wind")
        #expect(model.library.rows(game: "riftbound").first?.count == 1)
    }

    @Test func theKeyUndoesACardInAMainWindow() async throws {
        let model = await model()
        model.library.setCount(1, game: "riftbound", key: PrintingKey(productID: 7, finish: "Normal"), name: "Anger")
        let main = window(Color.clear.background { MainWindowMark() })
        #expect(try !TextUndoWatcher.handle(z(.maskCommand), model: model, keyWindow: window(Text("Settings"))))
        #expect(model.library.rows(game: "riftbound").count == 1)
        #expect(try TextUndoWatcher.handle(z(.maskCommand), model: model, keyWindow: main))
        #expect(model.library.rows(game: "riftbound").isEmpty)
        #expect(try TextUndoWatcher.handle(z([.maskCommand, .maskShift]), model: model, keyWindow: main))
        #expect(model.library.rows(game: "riftbound").count == 1)
    }

    /// Enter in Quick Add adds a card and empties the field: Cmd-Z then takes back the card, not the text.
    @Test func aFieldEmptiedByTheAppIsNotTyping() throws {
        func key(_ code: UInt16) throws -> NSEvent {
            try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                                          characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code))
        }
        #expect(TextUndoWatcher.isTyped(isEmpty: false, event: nil))
        #expect(try TextUndoWatcher.isTyped(isEmpty: false, event: key(36)))
        #expect(try TextUndoWatcher.isTyped(isEmpty: true, event: key(51)))
        #expect(try !TextUndoWatcher.isTyped(isEmpty: true, event: key(36)) && !TextUndoWatcher.isTyped(isEmpty: true, event: key(76)))
        #expect(!TextUndoWatcher.isTyped(isEmpty: true, event: nil))
    }
}
#endif

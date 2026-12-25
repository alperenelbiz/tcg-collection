#if os(macOS)
import SwiftUI

/// The text field of a list's tools, in the look of the deck's (`DeckSearchField`). AppKit's own field behind it, because a
/// window gives the keys to the first field that takes them: at launch, after a switch of screen, and again when a view that
/// had them goes; `+`, the arrows and Command-Z would then do nothing to the cards. This one takes them only when a person or
/// an assistive app asks: a press, Tab, Command-F, VoiceOver.
struct ListTextField: View {
    let field: ListField
    let handle: Handle
    /// The field has the keys.
    @Binding var typing: Bool
    /// No page lies over the list.
    let isOnShow: Bool
    /// No room for the whole prompt.
    let isNarrow: Bool
    /// Escape in the empty field.
    let leave: () -> Void

    private static let shape = RoundedRectangle(cornerRadius: Theme.pictureRadius)

    /// What the list's tools ask of the field.
    @MainActor final class Handle {
        fileprivate weak var field: AskedField?

        func takeKeys() { field?.takeKeys() }

        /// The keys are in another text of the window: Quick Add's, in the panel.
        var isTypingElsewhere: Bool {
            guard let field, let editor = field.window?.firstResponder as? NSTextView, editor.isEditable else { return false }
            return editor !== field.currentEditor()
        }
    }

    var body: some View {
        AppKitField(field: field, handle: handle, typing: $typing, isOnShow: isOnShow, isNarrow: isNarrow, leave: leave)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.field, in: Self.shape)
            .overlay {
                Self.shape.strokeBorder(typing ? Theme.accent : Theme.ruleStrong, lineWidth: typing ? 2 : 1).allowsHitTesting(false)
            }
    }
}

private struct AppKitField: NSViewRepresentable {
    let field: ListField
    let handle: ListTextField.Handle
    @Binding var typing: Bool
    let isOnShow: Bool
    let isNarrow: Bool
    let leave: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> Box {
        let box = Box()
        box.field.delegate = context.coordinator
        box.field.focusChanged = { [weak coordinator = context.coordinator] typing in
            // It can come in the middle of an update of the views.
            Task { if coordinator?.parent.typing != typing { coordinator?.parent.typing = typing } }
        }
        handle.field = box.field
        return box
    }

    static func dismantleNSView(_ box: Box, coordinator: Coordinator) { box.stop() }

    func updateNSView(_ box: Box, context: Context) {
        context.coordinator.parent = self
        handle.field = box.field
        let view = box.field
        box.takesTab = isOnShow
        // An assistive app finds the cell, not the view.
        view.cell?.setAccessibilityIdentifier(field.identifier)
        view.cell?.setAccessibilityLabel(field.prompt)
        view.placeholderAttributedString = NSAttributedString(string: isNarrow ? "Find" : field.prompt, attributes: [
            .font: Theme.listFieldFont, .foregroundColor: NSColor(Theme.faint)])
        guard view.stringValue != field.text, (view.currentEditor() as? NSTextView)?.hasMarkedText() != true else { return }
        view.stringValue = field.text
        // Its steps are of the text that was there.
        view.currentEditor()?.undoManager?.removeAllActions()
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: AppKitField

        init(_ parent: AppKitField) {
            self.parent = parent
            super.init()
            // AppKit tells the field nothing of an undo: the list would still be filtered by the old text.
            for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
                NotificationCenter.default.addObserver(self, selector: #selector(undone), name: name, object: nil)
            }
        }

        @objc private func undone(_ note: Notification) {
            guard let editor = parent.handle.field?.currentEditor(), editor.undoManager === note.object as? UndoManager,
                  editor.string != parent.field.text else { return }
            parent.field.text = editor.string
        }

        func controlTextDidChange(_ note: Notification) {
            guard let view = note.object as? NSTextField else { return }
            parent.field.text = view.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
            switch command {
            case #selector(NSResponder.insertNewline):
                // The list is filtered already; the keys stay.
                return true
            case #selector(NSResponder.cancelOperation):
                if textView.string.isEmpty {
                    control.window?.makeFirstResponder(nil)
                    parent.leave()
                } else {
                    textView.insertText("", replacementRange: NSRange(location: 0, length: (textView.string as NSString).length))
                }
                return true
            default:
                return false
            }
        }
    }

    /// The field's frame: a press beside the text is one on the field.
    final class Box: NSView {
        let field = AskedField()
        var takesTab = false
        private var monitor: Any?

        init() {
            super.init(frame: .zero)
            field.isBordered = false
            field.drawsBackground = false
            field.focusRingType = .none
            field.font = Theme.listFieldFont
            field.textColor = NSColor(Theme.text)
            field.lineBreakMode = .byTruncatingTail
            field.cell?.isScrollable = true
            field.isAutomaticTextCompletionEnabled = false
            addSubview(field)
        }

        required init?(coder: NSCoder) { fatalError("not from a nib") }

        override func layout() {
            super.layout()
            let height = field.intrinsicContentSize.height
            // The cell keeps 2 pt of its own at both sides of the text.
            field.frame = CGRect(x: 10, y: ((bounds.height - height) / 2).rounded(), width: max(bounds.width - 20, 0), height: height)
        }

        /// SwiftUI's Tab goes from the cards to no field (macOS 27). With the system's keyboard navigation on, or from another
        /// text, it goes its ordinary way.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                self?.takes(event) == true ? nil : event
            }
        }

        private func takes(_ event: NSEvent) -> Bool {
            guard event.keyCode == 48, takesTab, let window, event.window === window, window.attachedSheet == nil,
                  event.modifierFlags.isDisjoint(with: [.command, .control, .option]), !NSApp.isFullKeyboardAccessEnabled,
                  (window.firstResponder as? NSTextView)?.isEditable != true else { return false }
            field.takeKeys()
            return true
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        override func mouseDown(with event: NSEvent) { field.takeKeys() }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .iBeam) }
    }
}

final class AskedField: NSTextField {
    var focusChanged: ((Bool) -> Void)?
    private var isAsked = false

    override static var cellClass: AnyClass? {
        get { AskedCell.self }
        set {}
    }

    /// Tab goes from view to view within its own event.
    private var isTabbed: Bool {
        guard let event = NSApp.currentEvent, event.type == .keyDown, event.window === window else { return false }
        return event.keyCode == 48
    }

    override var acceptsFirstResponder: Bool {
        (isAsked || isTabbed || currentEditor() != nil || NSWorkspace.shared.isVoiceOverEnabled) && super.acceptsFirstResponder
    }

    func takeKeys() {
        guard currentEditor() == nil else { return }
        isAsked = true
        window?.makeFirstResponder(self)
        isAsked = false
    }

    override func mouseDown(with event: NSEvent) {
        takeKeys()
        super.mouseDown(with: event)
    }

    override func becomeFirstResponder() -> Bool {
        guard super.becomeFirstResponder() else { return false }
        focusChanged?(true)
        return true
    }

    override func textDidEndEditing(_ notification: Notification) {
        super.textDidEndEditing(notification)
        focusChanged?(false)
    }
}

/// What an assistive app finds of the field.
private final class AskedCell: NSTextFieldCell {
    override func setAccessibilityFocused(_ focused: Bool) {
        if focused { (controlView as? AskedField)?.takeKeys() } else { super.setAccessibilityFocused(focused) }
    }

    override func isAccessibilitySelectorAllowed(_ selector: Selector) -> Bool {
        selector == #selector(setAccessibilityFocused) || selector == #selector(accessibilityPerformPress) || super.isAccessibilitySelectorAllowed(selector)
    }

    override func accessibilityPerformPress() -> Bool {
        (controlView as? AskedField)?.takeKeys()
        return true
    }
}
#endif

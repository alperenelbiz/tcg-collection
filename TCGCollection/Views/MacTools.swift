#if os(macOS)
import Combine
import SwiftUI

struct ToolSymbol: View {
    let name: String
    @State private var hovering = false

    var body: some View {
        Image(systemName: name)
            .font(Theme.bodyFont)
            .foregroundStyle(hovering ? Theme.text : Theme.muted)
            .frame(width: 26, height: 26)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
    }
}

/// "View **List**": the choice made, its name in grey while there is room for it.
struct ToolMenu<Items: View>: View {
    let name: String
    let value: String
    let showsName: Bool
    let id: String
    @ViewBuilder let items: Items

    var body: some View {
        Menu {
            items
        } label: {
            Text("\(Text(showsName ? "\(name) " : "").foregroundStyle(Theme.muted))\(Text(value).fontWeight(.semibold).foregroundStyle(Theme.text))")
                .font(Theme.bodyFont)
                .lineLimit(1)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .toolMenu()
        .help(name)
        .accessibilityLabel(name)
        .accessibilityValue(value)
        .accessibilityIdentifier(id)
    }
}

/// A word that does something, beside the menus: "Clear".
struct ToolButton: View {
    let title: String
    let help: String
    let id: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Theme.bodyFont)
                .foregroundStyle(hovering ? Theme.text : Theme.muted)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityIdentifier(id)
    }
}

/// How much of a list's line of tools has room. In a narrow page the menus' grey names go first, then what a list can spare
/// moves into "…".
enum ListToolsRoom {
    case words, values, least
}

/// The text field of a list's tools: it filters the list as one types.
struct ListField {
    @Binding var text: String
    let prompt: String
    let identifier: String
}

extension View {
    /// The list under its line of tools: the field, the list's `menus`, "…" with `more`, and the card panel's button while the
    /// panel is closed. `isOnShow`: no page lies over the list. Command-F gives the field the keys; Escape clears its text,
    /// also with the keys on a card, before it closes the panel. `hasMore` false: nothing stands in "…" but what a narrow line
    /// moves there. `hasPanel` false: a list without a card panel.
    func listTools(_ field: ListField, isOnShow: Bool, moreID: String, hasMore: Bool = true, hasPanel: Bool = true, @ViewBuilder menus: @escaping (ListToolsRoom) -> some View,
                   @ViewBuilder more: @escaping (ListToolsRoom) -> some View) -> some View {
        modifier(ListTools(field: field, isOnShow: isOnShow, moreID: moreID, hasMore: hasMore, hasPanel: hasPanel, menus: menus, more: more))
    }

    /// A menu drawn as its label alone.
    func toolMenu() -> some View {
        menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
    }
}

private struct ListTools<Menus: View, More: View>: ViewModifier {
    let field: ListField
    let isOnShow: Bool
    let moreID: String
    let hasMore: Bool
    let hasPanel: Bool
    @ViewBuilder let menus: (ListToolsRoom) -> Menus
    @ViewBuilder let more: (ListToolsRoom) -> More

    @Environment(AppModel.self) private var model
    @FocusState private var typing: Bool
    @State private var gate = FieldGate()

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            // Without it the page asks for the first line's width, and beside the sidebar and the panel the window grew.
            GeometryReader { _ in
                ViewThatFits(in: .horizontal) {
                    line(.words)
                    line(.values)
                    line(.least)
                }
            }
            .frame(height: Theme.deckSearchFieldHeight)
            .padding(.horizontal, Theme.deckMargin)
            .padding(.top, Theme.columnGap - 6)
            // One field for the three lines: it keeps the keys and the caret when another one takes over.
            .overlayPreferenceValue(FieldPlace.self) { anchor in
                GeometryReader { geometry in
                    let place = anchor.map { geometry[$0] } ?? .zero
                    ListTextField(field: field, typing: $typing, gate: gate, isOnShow: isOnShow)
                        .frame(width: place.width, height: place.height)
                        .offset(x: place.minX, y: place.minY)
                }
            }
            content
        }
        .environment(\.typesBesideGallery, typing)
        .closesOnEscape {
            guard isOnShow, !field.text.isEmpty else { return .passes }
            field.text = ""
            return .closed
        }
        .background {
            Button("Find") {
                gate.open()
                typing = true
            }
                .keyboardShortcut("f")
                .disabled(!isOnShow)
                .opacity(0)
                .accessibilityHidden(true)
        }
    }

    private func line(_ room: ListToolsRoom) -> some View {
        HStack(spacing: room == .words ? 22 : 14) {
            Color.clear
                .frame(minWidth: 110, idealWidth: 110, maxWidth: Theme.deckFieldMaxWidth)
                .anchorPreference(key: FieldPlace.self, value: .bounds) { $0 }
                // Before the spacer beside it.
                .layoutPriority(1)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            menus(room)
            // Without a button the last menu stands at the page's margin.
            if hasMore || room == .least || (hasPanel && !model.inspectorOpen) {
                HStack(spacing: 6) {
                    if hasMore || room == .least {
                        Menu { more(room) } label: { ToolSymbol(name: "ellipsis") }
                            .toolMenu()
                            .help("More")
                            .accessibilityLabel("More")
                            .accessibilityIdentifier(moreID)
                    }
                    // The open panel has its own X.
                    if hasPanel, !model.inspectorOpen {
                        Button { model.inspectorOpen = true } label: { ToolSymbol(name: "sidebar.trailing") }
                            .buttonStyle(.plain)
                            .help("Show the Card Panel")
                            .accessibilityLabel("Card Panel")
                            .accessibilityIdentifier("inspector-toggle")
                    }
                }
            }
        }
        .frame(height: Theme.deckSearchFieldHeight)
    }
}

private struct FieldPlace: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

/// Whether a list's field takes the keys. A window gives them to the first field that does, at launch, after a switch of
/// screen, and again when a view that had them goes: so it takes them only when a person asks, with a press, Tab or Command-F.
@MainActor private final class FieldGate {
    fileprivate weak var field: NSTextField? {
        didSet { if field !== oldValue { close() } }
    }

    private var closing: Task<Void, Never>?

    func open() {
        field?.refusesFirstResponder = false
        // Tab went by. Only the last opening's end counts: an earlier one would shut the gate before a press gets there.
        closing?.cancel()
        closing = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            if !Task.isCancelled { self?.close() }
        }
    }

    func close() {
        if let field, field.currentEditor() == nil { field.refusesFirstResponder = true }
    }
}

/// Finds AppKit's field behind a `TextField`, and opens its gate before a press on it or a Tab gets there.
private struct FieldFinder: NSViewRepresentable {
    let gate: FieldGate
    let isOnShow: Bool

    func makeNSView(context: Context) -> Finder { Finder(gate: gate) }
    func updateNSView(_ view: Finder, context: Context) {
        view.isOnShow = isOnShow
        view.find()
    }
    static func dismantleNSView(_ view: Finder, coordinator: ()) { view.stop() }

    final class Finder: NSView {
        private let gate: FieldGate
        /// No page lies over the list.
        var isOnShow = true
        private var monitor: Any?

        init(gate: FieldGate) {
            self.gate = gate
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { fatalError("not from a nib") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            find()
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .keyDown]) { [weak self] event in
                self?.look(at: event) == true ? nil : event
            }
        }

        override func layout() {
            super.layout()
            find()
        }

        /// The one text field that lies on this view, which has its size.
        func find() {
            guard gate.field?.window == nil, let window, let content = window.contentView, !bounds.isEmpty else { return }
            let place = convert(bounds, to: nil)
            func field(in view: NSView) -> NSTextField? {
                if let field = view as? NSTextField, field.isEditable, place.insetBy(dx: -2, dy: -2).contains(field.convert(field.bounds, to: nil)) {
                    return field
                }
                return view.subviews.lazy.compactMap(field).first
            }
            gate.field = field(in: content)
        }

        /// True for a press on the frame around AppKit's field, which gives the field the keys too (SwiftUI's tap gesture
        /// gets none there).
        private func look(at event: NSEvent) -> Bool {
            guard isOnShow, let window, event.window === window, window.attachedSheet == nil else { return false }
            find()
            if event.type == .keyDown {
                if event.keyCode == 48 { gate.open() }
                return false
            }
            guard bounds.contains(convert(event.locationInWindow, from: nil)), !isHiddenOrHasHiddenAncestor else { return false }
            gate.open()
            guard let field = gate.field, !field.bounds.contains(field.convert(event.locationInWindow, from: nil)) else { return false }
            return window.makeFirstResponder(field)
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }
}

/// Looks and types as the deck's (`DeckSearchField`).
private struct ListTextField: View {
    let field: ListField
    var typing: FocusState<Bool>.Binding
    let gate: FieldGate
    let isOnShow: Bool

    private static let shape = RoundedRectangle(cornerRadius: Theme.pictureRadius)

    var body: some View {
        let focused = typing.wrappedValue
        TextField(field.prompt, text: field.$text, prompt: Text(field.prompt).foregroundStyle(Theme.faint))
            .textFieldStyle(.plain)
            .font(Theme.bodyFont)
            .foregroundStyle(Theme.text)
            .autocorrectionDisabled()
            .focused(typing)
            .onChange(of: focused) { _, focused in if !focused { gate.close() } }
            // Return ends a field's editing.
            .onSubmit { typing.wrappedValue = true }
            .onExitCommand { if field.text.isEmpty { typing.wrappedValue = false } else { field.text = "" } }
            .accessibilityIdentifier(field.identifier)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { FieldFinder(gate: gate, isOnShow: isOnShow).accessibilityHidden(true) }
            .background(Theme.field, in: Self.shape)
            .overlay {
                Self.shape.strokeBorder(focused ? Theme.accent : Theme.ruleStrong, lineWidth: focused ? 2 : 1).allowsHitTesting(false)
            }
            // AppKit takes the typing back in its editor only: the list would still be filtered by the old text.
            .onReceive(Publishers.Merge(NotificationCenter.default.publisher(for: .NSUndoManagerDidUndoChange),
                                        NotificationCenter.default.publisher(for: .NSUndoManagerDidRedoChange))) { note in
                guard focused, let editor = NSApp.windows.lazy.compactMap({ $0.firstResponder as? NSTextView })
                    .first(where: { $0.isEditable && $0.undoManager === note.object as? UndoManager }),
                      editor.string != field.text else { return }
                field.text = editor.string
            }
    }
}
#endif

import SwiftUI

/// The number of a `CountControl`, in a dark box as a text field has: a press types a new one. The Mac types in its place
/// (Return or a press elsewhere takes it, Escape leaves it as it was); the iPhone asks for it, since its number pad has no
/// return key and would cover the control. It stays a static text for VoiceOver, with an action for the typing.
struct CountNumber: View {
    /// Nil while it is not known: then nothing can be typed.
    let count: Int?
    let label: String
    let maximum: Int?
    let identifier: String
    let width: CGFloat
    let set: (Int) -> Void

    /// What is being typed; nil: nothing is.
    @State private var typed: String?
    @Environment(\.isEnabled) private var isEnabled
    #if os(macOS)
    @FocusState private var focused: Bool
    @Environment(\.galleryKeys) private var keys
    #endif

    /// Where no owned count or deck sets the limit.
    nonisolated static let most = 9999

    /// The count a text stands for, no more than `maximum`; nil when it is no number.
    nonisolated static func number(_ text: String, maximum: Int?) -> Int? {
        let digits = text.trimmingCharacters(in: .whitespaces)
        guard !digits.isEmpty, digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        // Too large for `Int` is more than any maximum.
        return min(Int(digits) ?? .max, maximum ?? most)
    }

    var body: some View {
        field
            .frame(minWidth: width)
            .background {
                RoundedRectangle(cornerRadius: Theme.pictureRadius - 1)
                    .fill(Theme.field)
                    .padding(.vertical, Self.boxInset)
            }
    }

    #if os(macOS)
    /// Above and under the box, in the control's field.
    private static let boxInset: CGFloat = 2

    @ViewBuilder private var field: some View {
        if typed != nil {
            TextField(label, text: Binding(get: { typed ?? "" }, set: { typed = $0 }), prompt: Text(verbatim: ""))
                .textFieldStyle(.plain)
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.text)
                // Room for the four digits of `most`.
                .frame(width: width + 8, height: CountControl.height)
                .focused($focused)
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.pictureRadius - 1)
                        .strokeBorder(Theme.accent, lineWidth: 1)
                        .padding(.vertical, Self.boxInset)
                        .allowsHitTesting(false)
                }
                .onSubmit {
                    take()
                    // Back to the cards, for the arrows.
                    keys?.takeFocus()
                }
                .submitScope()
                .onKeyPress(.escape) {
                    typed = nil
                    return .handled
                }
                // An empty field passes Escape on: without this the card panel would close.
                .closesOnEscape {
                    typed = nil
                    return .closed
                }
                .onChange(of: focused) { _, focused in if !focused { take() } }
                // The whole number is marked, so the first digit replaces it.
                .task { focused = true }
                .accessibilityIdentifier(identifier + "-field")
        } else {
            text.pointerStyle(isOn ? .horizontalText : nil).help(isOn ? "Type a number" : "")
        }
    }
    #else
    private static let boxInset: CGFloat = 6

    private var field: some View {
        text.alert("How many copies?", isPresented: Binding(get: { typed != nil }, set: { if !$0 { typed = nil } })) {
            TextField(count.map(String.init) ?? "", text: Binding(get: { typed ?? "" }, set: { typed = $0 }))
                .keyboardType(.numberPad)
                .accessibilityIdentifier("count-field")
            Button("Cancel", role: .cancel) { typed = nil }
            Button("Set") { take() }
                .keyboardShortcut(.defaultAction)
        } message: {
            Text(maximum.map { $0 < DeckRules.maxCount ? "\(spokenLabel). At most \($0)." : spokenLabel } ?? spokenLabel)
        }
        .coversUndo(typed != nil)
    }

    private var spokenLabel: String { label.prefix(1).uppercased() + label.dropFirst() }
    #endif

    private var isOn: Bool { isEnabled && count != nil }

    private var text: some View {
        #if os(macOS)
        // A button, not a gesture: that lost the press in a window that was not in front.
        Button(action: begin) { digits }
            .buttonStyle(.plain)
            .accessibilityRepresentation { spoken }
        #else
        spoken.onTapGesture(perform: begin)
        #endif
    }

    private var digits: some View {
        Text(count.map(String.init) ?? "—")
            .foregroundStyle(Theme.text)
            .frame(minWidth: width, minHeight: CountControl.height)
            .contentShape(Rectangle())
    }

    private var spoken: some View {
        digits
            .accessibilityAction(named: "Type a number", begin)
            .accessibilityIdentifier(identifier)
    }

    private func begin() {
        guard isOn, let count else { return }
        #if os(macOS)
        typed = String(count)
        #else
        typed = ""
        #endif
    }

    private func take() {
        // Once: Return is followed by the loss of the focus.
        guard let text = typed else { return }
        typed = nil
        guard isOn, let count, let new = Self.number(text, maximum: maximum), new != count else { return }
        set(new)
    }
}

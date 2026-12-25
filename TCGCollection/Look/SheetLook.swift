import SwiftUI

// One look for every sheet: `surface`, fields in `field`, table rows on hairlines, one height for all buttons.

extension Theme {
    /// A sheet's button and text field: their height, corners and sides.
    #if os(iOS)
    static let controlHeight: CGFloat = 44
    #else
    static let controlHeight: CGFloat = 28
    #endif
    static let controlRadius: CGFloat = 8
    static let controlPadding: CGFloat = 12
    /// Between two parts of a small sheet, between two buttons, and above and below a table row's text.
    static let sheetSpacing: CGFloat = 14
    static let controlGap: CGFloat = 8
    static let sheetRowPadding: CGFloat = 7
    /// Around the text of a sheet's text box.
    static let textBoxPadding: CGFloat = 10
}

extension ButtonStyle where Self == FieldButtonStyle {
    /// A sheet's button beside its default one.
    static var sheet: FieldButtonStyle {
        FieldButtonStyle(font: Theme.sectionFont, radius: Theme.controlRadius, padding: Theme.controlPadding, height: Theme.controlHeight)
    }
}

/// `field` with an edge: `ruleStrong`, the accent while the keys go there. A press beside the text calls `focus`; it lies
/// behind the text, which keeps its own presses and drags.
private struct FieldBox: ViewModifier {
    var focused = false
    var focus: (() -> Void)?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.controlRadius)
        content
            .background(shape.fill(Theme.field).onTapGesture { focus?() })
            .overlay(shape.strokeBorder(focused ? Theme.accent : Theme.ruleStrong, lineWidth: focused ? 2 : 1).allowsHitTesting(false))
    }
}

private struct PlainField: ViewModifier {
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(Theme.bodyFont)
            .foregroundStyle(Theme.text)
            .focused($focused)
            .padding(.horizontal, Theme.controlPadding)
            .frame(height: Theme.controlHeight)
            .modifier(FieldBox(focused: focused) { focused = true })
    }
}

private struct EditorBox: ViewModifier {
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .focused($focused)
            .focusEffectDisabled()
            .modifier(FieldBox(focused: focused) { focused = true })
    }
}

extension View {
    /// A one-line text field of a sheet.
    func plainField() -> some View { modifier(PlainField()) }

    /// A sheet's text editor.
    func editorBox() -> some View { modifier(EditorBox()) }

    /// A sheet's text that is only read, or a field whose focus is kept elsewhere.
    func textBox(focused: Bool = false, focus: (() -> Void)? = nil) -> some View {
        modifier(FieldBox(focused: focused, focus: focus))
    }

    /// A row of a sheet's table, on a hairline.
    func sheetRow() -> some View {
        padding(.vertical, Theme.sheetRowPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .bottom) { Theme.rule.frame(height: 1).accessibilityHidden(true) }
    }

    /// The heading over a table's rows, on a stronger line. `isHeader` false: only a part of it is the heading's text.
    /// `isButton`: a press on it does something, so on the iPhone it is a touch target.
    func sheetHeading(isHeader: Bool = true, isButton: Bool = false) -> some View {
        accessibilityAddTraits(isHeader ? .isHeader : [])
            .font(Theme.sectionFont)
            .foregroundStyle(Theme.text)
            .padding(.vertical, Theme.sheetRowPadding)
            .frame(maxWidth: .infinity, minHeight: isButton ? Theme.controlHeight : nil, alignment: .leading)
            .overlay(alignment: .bottom) { Theme.ruleStrong.frame(height: 1).accessibilityHidden(true) }
    }

    /// Escape for a sheet whose one button is the default one, which has Return. After the button's identifier, which it would share.
    func onEscape(_ action: @escaping () -> Void) -> some View {
        background {
            Button("", action: action)
                .keyboardShortcut(.cancelAction)
                .opacity(0)
                .accessibilityHidden(true)
        }
    }

    /// The buttons under a sheet that scrolls, on a line over its whole width.
    func sheetFooter() -> some View {
        buttonStyle(.sheet)
            .padding(.horizontal, Theme.sheetPadding)
            .padding(.vertical, Theme.sheetSpacing)
            .background(alignment: .top) { Theme.ruleStrong.frame(height: 1).accessibilityHidden(true) }
    }
}

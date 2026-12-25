#if os(macOS)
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
    /// What VoiceOver reads after the name, where the text shown is not it.
    var spoken: String?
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
        .accessibilityValue(spoken ?? value)
        .accessibilityIdentifier(id)
    }
}

enum ToolText {
    /// A set's name can be longer than the page has room for; the menu and VoiceOver have all of it.
    static func short(_ text: String) -> String { text.count > 20 ? text.prefix(19).trimmingCharacters(in: .whitespaces) + "…" : text }
}

/// A word that does something, beside the menus: "Clear".
struct ToolButton: View {
    let title: String
    let help: String
    /// What VoiceOver reads, where the title is shorter than it.
    var spoken: String?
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
        .accessibilityLabel(spoken ?? title)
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
    /// `isMoreOff`: nothing in "…" can be done now.
    func listTools(_ field: ListField, isOnShow: Bool, moreID: String, hasMore: Bool = true, hasPanel: Bool = true, isMoreOff: Bool = false,
                   @ViewBuilder menus: @escaping (ListToolsRoom) -> some View,
                   @ViewBuilder more: @escaping (ListToolsRoom) -> some View) -> some View {
        modifier(ListTools(field: field, isOnShow: isOnShow, moreID: moreID, hasMore: hasMore, hasPanel: hasPanel, isMoreOff: isMoreOff, menus: menus, more: more))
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
    let isMoreOff: Bool
    @ViewBuilder let menus: (ListToolsRoom) -> Menus
    @ViewBuilder let more: (ListToolsRoom) -> More

    @Environment(AppModel.self) private var model
    @State private var typing = false
    @State private var handle = ListTextField.Handle()
    /// Escape left the empty field, so many times.
    @State private var left = 0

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
                    ListTextField(field: field, handle: handle, typing: $typing, isOnShow: isOnShow,
                                  isNarrow: place.width < Theme.listPromptMinWidth) { left += 1 }
                        .frame(width: place.width, height: place.height)
                        .offset(x: place.minX, y: place.minY)
                }
            }
            content
        }
        .environment(\.typesBesideGallery, typing)
        .environment(\.fieldLeft, left)
        .closesOnEscape {
            guard isOnShow, !field.text.isEmpty, !handle.isTypingElsewhere else { return .passes }
            field.text = ""
            return .closed
        }
        .background {
            Button("Find") { handle.takeKeys() }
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
                            .disabled(isMoreOff)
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
#endif

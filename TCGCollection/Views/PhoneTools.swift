#if os(iOS)
import SwiftUI

/// "View **List**": a choice of a list and what is chosen. The Mac's is `ToolMenu`.
struct PhoneToolMenu<Items: View>: View {
    let name: String
    let value: String
    let id: String
    @ViewBuilder let items: Items

    var body: some View {
        Menu {
            items
        } label: {
            Text("\(Text(name).foregroundStyle(Theme.muted)) \(Text(value).fontWeight(.semibold).foregroundStyle(Theme.text))\(ToolText.chevron)")
                .font(Theme.panelFont)
                .frame(minHeight: Theme.toolHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityValue(value)
        .accessibilityIdentifier(id)
    }
}

/// The tools of a list side by side, on more lines where they do not fit.
struct PhoneToolLine<Tools: View>: View {
    @ViewBuilder let tools: Tools

    var body: some View {
        FlowLayout(spacing: Theme.toolGap, lineSpacing: 0) { tools }
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The deck page's tools: the way to "Add cards", drawn as the field that waits there, then how the cards are shown.
struct PhoneDeckTools: View {
    let gameID: String
    let warnings: [String]
    let addCards: () -> Void
    @Environment(AppModel.self) private var model

    private static let shape = RoundedRectangle(cornerRadius: Theme.toolFieldRadius)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: addCards) {
                Text("Add a card")
                    .font(Theme.panelFont)
                    .foregroundStyle(Theme.faint)
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, minHeight: Theme.toolHeight, alignment: .leading)
                    .background(Theme.field, in: Self.shape)
                    .overlay { Self.shape.strokeBorder(Theme.ruleStrong) }
                    .contentShape(Self.shape)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("deck-add-cards")
            PhoneToolLine {
                PhoneToolMenu(name: "View", value: model.deckViewMode.title, id: "deck-tools-view") { DeckViewItems(model: model) }
                PhoneToolMenu(name: "Group", value: model.deckGrouping.title, id: "deck-tools-group") { DeckGroupItems(model: model) }
                PhoneToolMenu(name: "Sort", value: model.deckSort.shown(game: gameID).title, id: "deck-tools-sort") {
                    DeckSortItems(model: model, gameID: gameID)
                }
            }
            .padding(.top, 4)
            if !warnings.isEmpty {
                Text(warnings.joined(separator: " · "))
                    .font(Theme.panelLineFont)
                    .foregroundStyle(Theme.muted)
                    .padding(.bottom, 8)
                    .accessibilityIdentifier("deck-summary-warning")
            }
        }
        // Larger, the tools take a second line, and the cards need the room.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, Theme.margin)
    }
}
#endif

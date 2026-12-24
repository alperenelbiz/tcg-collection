#if os(macOS)
import SwiftUI

/// The inspector while several cards are selected: a few of their pictures, how many they are, and the bulk actions.
struct SeveralCardsPanel: View {
    let cards: SelectedCards
    @Environment(AppModel.self) private var model

    /// The pictures shown, and how much of one the next leaves free.
    private static let pictures = 4
    private static let pictureWidth: CGFloat = 80
    private static let pictureStep: CGFloat = 50

    var body: some View {
        let game = cards.gameID, entries = cards.entries
        let locked = model.library.countsLocked(game: game)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(spacing: Theme.ruleSpacing) {
                    fan(entries)
                    Text("\(entries.count) cards")
                        .font(Theme.panelTitleFont)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("several-count")
                }
                .frame(maxWidth: .infinity)
                RuleLine()
                Group {
                    HStack(spacing: Theme.lineGap * 2) {
                        Text("Owned, each card")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        step("−", name: "Remove one of each", identifier: "several-minus") { model.change(.removeOne, entries, game: game) }
                        step("+", name: "Add one of each", identifier: "several-plus") { model.change(.addOne, entries, game: game) }
                    }
                    .padding(.bottom, Theme.tableRowSpacing)
                    VStack(spacing: Theme.tableRowSpacing) {
                        Button { model.change(.markForSale, entries, game: game) } label: { label("Mark one of each for sale") }
                            .disabled(!BulkMenu.canMark(entries, model: model, game: game))
                            .accessibilityIdentifier("several-sale")
                        if GameSections.showsDecks(model.profile(of: game)) {
                            Menu {
                                BulkDeckItems(model: model, entries: entries, gameID: game)
                            } label: { label("Add one of each to deck") }
                                .menuStyle(.button)
                                .menuIndicator(.hidden)
                                .disabled(entries.allSatisfy { $0.product == nil } || model.decksInPlay(game: game).isEmpty)
                                .accessibilityIdentifier("several-deck")
                        }
                        Button { model.change(.remove, entries, game: game) } label: {
                            label("Remove from collection").foregroundStyle(locked == nil ? Theme.riskText : Theme.faint)
                        }
                        .padding(.top, Theme.tableRowSpacing)
                        .accessibilityIdentifier("several-remove")
                    }
                    .buttonStyle(Self.button(fills: true))
                }
                .disabled(locked != nil)
                if let locked {
                    CountsLockedLine(text: locked)
                        .padding(.top, Theme.tableRowSpacing)
                }
            }
            .font(Theme.panelFont)
            .foregroundStyle(Theme.text)
            .padding([.horizontal, .bottom], Theme.panelMargin)
            .padding(.top, Theme.lineGap)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("several-panel")
    }

    private static func button(fills: Bool) -> FieldButtonStyle {
        var style = FieldButtonStyle.sheet
        style.fills = fills
        return style
    }

    private func label(_ text: String) -> some View {
        Text(text).lineLimit(1)
    }

    private func step(_ symbol: String, name: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(symbol) }
            .buttonStyle(Self.button(fills: false))
            .accessibilityLabel(name)
            .help(name)
            .accessibilityIdentifier(identifier)
    }

    private func fan(_ entries: [CollectionEntry]) -> some View {
        let shown = Array(entries.filter { $0.product != nil }.prefix(Self.pictures))
        return HStack(spacing: Self.pictureStep - Self.pictureWidth) {
            ForEach(shown) { entry in
                CardImage(product: entry.product, size: .cell)
                    .frame(width: Self.pictureWidth)
                    .overlay { RoundedRectangle(cornerRadius: Theme.pictureRadius).strokeBorder(Theme.surface, lineWidth: 1) }
            }
        }
        .accessibilityHidden(true)
    }
}
#endif

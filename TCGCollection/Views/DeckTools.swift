#if os(macOS)
import SwiftUI

/// The line of tools above the deck's cards: the place of "Add a card" while the card search is hidden, how the cards are
/// shown, and "…" with what a deck's toolbar had. In a narrow page the grey words go first, then Group and Sort move into
/// "…".
struct DeckTools: View {
    let state: DeckScreenState
    /// Else the field stands in the open card search.
    let showsField: Bool
    @Environment(AppModel.self) private var model

    private enum Room { case words, values, viewOnly }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            line(.words)
            line(.values)
            line(.viewOnly)
        }
        .padding(.horizontal, Theme.deckMargin)
        .padding(.top, Theme.deckToolsTop)
    }

    private func line(_ room: Room) -> some View {
        HStack(spacing: room == .words ? Theme.deckToolSpacing : Theme.deckToolNarrowSpacing) {
            if showsField {
                field
                Spacer(minLength: 0)
            }
            DeckChoiceMenu(name: "View", value: model.deckViewMode.title, showsName: room == .words, id: "deck-tools-view") {
                DeckViewItems(model: model)
            }
            if room != .viewOnly {
                DeckChoiceMenu(name: "Group", value: model.deckGrouping.title, showsName: room == .words, id: "deck-tools-group") {
                    DeckGroupItems(model: model)
                }
                DeckChoiceMenu(name: "Sort", value: model.deckSort.shown(game: state.gameID).title, showsName: room == .words,
                               id: "deck-tools-sort") {
                    DeckSortItems(model: model, gameID: state.gameID)
                }
            }
            if !showsField { Spacer(minLength: 0) }
            HStack(spacing: Theme.deckSymbolSpacing) {
                more(room)
                // The open panel has its own X.
                if !model.inspectorOpen { panel }
            }
        }
        .frame(height: Theme.deckSearchFieldHeight)
    }

    private var field: some View {
        DeckFieldPlace()
            .frame(minWidth: Theme.deckFieldMinWidth, idealWidth: Theme.deckFieldMinWidth, maxWidth: Theme.deckFieldMaxWidth)
            // Before the spacer beside it.
            .layoutPriority(1)
    }

    private func more(_ room: Room) -> some View {
        let library = model.library
        let canChange = library.canChange(game: state.gameID) && library.deck(game: state.gameID, id: state.deckID) != nil
        return Menu {
            if room == .viewOnly {
                DeckArrangeMenus(model: model, gameID: state.gameID)
                Divider()
            }
            Group {
                Button("Paste…") { model.pasteDeck(into: state.deckID) }
                    .accessibilityIdentifier("deck-paste")
                Divider()
                DeckMenuItems(model: model, state: state)
                Divider()
                SelectedRowItems(model: model, state: state)
            }
            .disabled(!canChange)
        } label: {
            ToolSymbol(name: "ellipsis")
        }
        .toolMenu()
        .help("More for This Deck")
        .accessibilityLabel("More")
        .accessibilityIdentifier("deck-more")
    }

    private var panel: some View {
        Button { model.inspectorOpen = true } label: { ToolSymbol(name: "sidebar.trailing") }
            .buttonStyle(.plain)
            .help("Show the Card Panel")
            .accessibilityLabel("Card Panel")
            .accessibilityIdentifier("inspector-toggle")
    }
}

/// "Main Deck: needs 40–60 cards", under the tools: two lines at most, the whole text as its tooltip.
struct DeckWarnings: View {
    let warnings: [String]
    var margin = Theme.deckMargin

    var body: some View {
        if !warnings.isEmpty {
            let text = warnings.joined(separator: " · ")
            Text(text)
                .font(Theme.lineFont)
                .foregroundStyle(Theme.muted)
                .lineLimit(2)
                .help(text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, margin)
                .padding(.top, Theme.deckWarningsTop)
                .accessibilityIdentifier("deck-summary-warning")
        }
    }
}

private struct ToolSymbol: View {
    let name: String
    @State private var hovering = false

    var body: some View {
        Image(systemName: name)
            .font(Theme.bodyFont)
            .foregroundStyle(hovering ? Theme.text : Theme.muted)
            .frame(width: Theme.deckSymbolSize, height: Theme.deckSymbolSize)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
    }
}

/// "View **List**": the choice made, its name in grey while there is room for it.
private struct DeckChoiceMenu<Items: View>: View {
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

private extension View {
    /// A menu drawn as its label alone.
    func toolMenu() -> some View {
        menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
    }
}

/// Group and Sort as submenus: in "…" of a narrow page, and in the menu bar's Deck menu.
struct DeckArrangeMenus: View {
    let model: AppModel
    let gameID: String
    var inMenuBar = false

    var body: some View {
        Menu(inMenuBar ? "Group Deck by" : "Group") { DeckGroupItems(model: model, inMenuBar: inMenuBar) }
            .accessibilityIdentifier(inMenuBar ? "menu-bar-deck-group" : "deck-tools-group")
        Menu(inMenuBar ? "Sort Deck by" : "Sort") { DeckSortItems(model: model, gameID: gameID, inMenuBar: inMenuBar) }
            .accessibilityIdentifier(inMenuBar ? "menu-bar-deck-sort" : "deck-tools-sort")
    }
}

private struct DeckViewItems: View {
    let model: AppModel

    var body: some View {
        ForEach([DeckViewMode.list, .gallery], id: \.self) { mode in
            Toggle(mode.title, isOn: Binding(get: { model.deckViewMode == mode }, set: { if $0 { model.deckViewMode = mode } }))
                .accessibilityIdentifier("deck-view-\(mode.rawValue)")
        }
    }
}

private struct DeckGroupItems: View {
    let model: AppModel
    var inMenuBar = false

    var body: some View {
        ForEach(DeckGrouping.allCases, id: \.self) { grouping in
            Toggle(grouping.title, isOn: Binding(get: { model.deckGrouping == grouping }, set: { if $0 { model.deckGrouping = grouping } }))
                .accessibilityIdentifier("\(inMenuBar ? "menu-bar-" : "")deck-group-\(grouping.rawValue)")
        }
    }
}

private struct DeckSortItems: View {
    let model: AppModel
    let gameID: String
    var inMenuBar = false

    var body: some View {
        ForEach(DeckSort.offered(game: gameID), id: \.self) { sort in
            Toggle(sort.title, isOn: Binding(get: { model.deckSort.shown(game: gameID) == sort }, set: { if $0 { model.deckSort = sort } }))
                .accessibilityIdentifier("\(inMenuBar ? "menu-bar-" : "")deck-sort-\(sort.rawValue)")
        }
    }
}
#endif

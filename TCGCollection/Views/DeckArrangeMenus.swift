import SwiftUI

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

struct DeckViewItems: View {
    let model: AppModel

    var body: some View {
        ForEach([DeckViewMode.list, .gallery], id: \.self) { mode in
            Toggle(mode.title, isOn: Binding(get: { model.deckViewMode == mode }, set: { if $0 { model.deckViewMode = mode } }))
                .accessibilityIdentifier("deck-view-\(mode.rawValue)")
        }
    }
}

struct DeckGroupItems: View {
    let model: AppModel
    var inMenuBar = false

    var body: some View {
        ForEach(DeckGrouping.allCases, id: \.self) { grouping in
            Toggle(grouping.title, isOn: Binding(get: { model.deckGrouping == grouping }, set: { if $0 { model.deckGrouping = grouping } }))
                .accessibilityIdentifier("\(inMenuBar ? "menu-bar-" : "")deck-group-\(grouping.rawValue)")
        }
    }
}

struct DeckSortItems: View {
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

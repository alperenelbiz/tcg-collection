#if os(macOS)
import SwiftUI

/// The Mac's deck page: the card search on the left, the deck on the right, a divider between them that can be dragged. The
/// widths and what yields in a narrow page are `DeckLayout`'s; the search's state is `AppModel.deckSearch`.
struct DeckWorkspace<DeckPane: View>: View {
    @Bindable var state: DeckScreenState
    /// `DeckSummary.warnings`.
    let warnings: [String]
    /// The deck, for the rows' layout in the width it has.
    @ViewBuilder let deck: (DeckLayout.Deck) -> DeckPane

    @Environment(AppModel.self) private var model
    @FocusState private var typing: Bool
    /// The search's width while the divider is dragged.
    @State private var dragged: CGFloat?

    var body: some View {
        let setting = model.deckSearch
        GeometryReader { geometry in
            let width = geometry.size.width
            let panes = DeckLayout.panes(width: width, open: setting.isOpen, over: setting.isOver, searchWidth: dragged ?? setting.width)
            let search = searchWidth(panes, width: width), isOver = panes == .search
            let deckWidth = isOver ? width : panes == .deck ? width : width - search - DeckLayout.dividerWidth
            HStack(spacing: 0) {
                if panes != .deck {
                    DeckSearchPane(deckID: state.deckID, state: state.search, entry: state.entry, warnings: isOver ? warnings : [],
                                   selected: $state.selected)
                        .frame(width: search)
                }
                if !isOver, panes != .deck {
                    divider(at: search, in: width)
                }
                // Under the search it keeps its place, out of sight and reach.
                VStack(spacing: 0) {
                    DeckTools(state: state, showsField: panes == .deck)
                    // Over a covered deck they stand in the search.
                    if !isOver { DeckWarnings(warnings: warnings) }
                    deck(DeckLayout.deck(width: deckWidth - 2 * Theme.deckMargin))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                    .frame(width: deckWidth)
                    .opacity(isOver ? 0 : 1)
                    .disabled(isOver)
                    .accessibilityHidden(isOver)
            }
            .frame(width: width, alignment: .leading)
            .clipped()
            // One field for both places: when the first letter opens the search it only moves, with the keys and the caret.
            .overlayPreferenceValue(DeckFieldPlace.Key.self) { anchor in
                GeometryReader { geometry in
                    let place = anchor.map { geometry[$0] } ?? .zero
                    DeckSearchField(deckID: state.deckID, state: state.search, entry: state.entry, selected: $state.selected,
                                    typing: $typing)
                        .frame(width: place.width, height: place.height)
                        .offset(x: place.minX, y: place.minY)
                }
                // It stands first in both places; drawn over the page, VoiceOver would read it last.
                .accessibilitySortPriority(1)
            }
            .accessibilityElement(children: .contain)
            .coordinateSpace(.named(Self.space))
            .environment(\.typesBesideGallery, typing)
            // Under a card's page there is no card panel, and more room than there will be.
            .onChange(of: Measured(hasRoom: DeckLayout.hasRoomForBoth(width), isOnShow: isOnShow), initial: true) { _, now in
                guard now.isOnShow else { return }
                // A press on a result opened the card panel: the results stay in sight, over the deck.
                let keeps = model.panelOpener.map { $0.id == $0.cardKey && $0.id == state.selected?.id } == true
                setting.measured(hasRoom: now.hasRoom, keepsSearch: keeps)
            }
        }
        .onKeyPress(phases: [.down, .repeat], action: countKey)
        .closesOnEscape {
            guard isOnShow, setting.isShown else { return .passes }
            // The keys may be in the results.
            if state.search.text.isEmpty { setting.hide() } else { state.search.text = "" }
            return .closed
        }
        .background {
            // Command-F: the search, with the keys in its field.
            Button("Find a Card to Add") { setting.show() }
                .keyboardShortcut("f")
                .opacity(0)
                .accessibilityHidden(true)
        }
        // Closed by whatever way: the field is empty and has not the keys. (Left with its text, the deck opens again here.)
        .onChange(of: setting.isWanted, initial: true) { _, wanted in
            guard !wanted else { return }
            if !state.search.text.isEmpty { state.search.text = "" }
            typing = false
        }
        // The first name typed does not wait for all of the game's names.
        .task(id: model.catalogVersion) {
            if model.catalogSettled(game: state.gameID) { model.quickAdd.names.warm(game: state.gameID, version: model.catalogVersion) }
        }
        .onChange(of: isOnShow, initial: true) { _, onShow in setting.isOnShow = onShow }
        .onDisappear {
            guard model.screen != .deck(state.deckID) else { return }
            if case .deck = model.screen { return }          // the next deck's page has said that it is on show
            setting.isOnShow = false
        }
    }

    private var isOnShow: Bool { model.showsRoot(.deck(state.deckID)) || state.path.isEmpty }

    private struct Measured: Equatable {
        let hasRoom: Bool
        let isOnShow: Bool
    }

    private static var space: String { "deck-workspace" }

    private func searchWidth(_ panes: DeckLayout.Panes, width: CGFloat) -> CGFloat {
        switch panes {
        case .both(let search): search
        case .search: width
        case .deck: 0
        }
    }

    private func divider(at search: CGFloat, in width: CGFloat) -> some View {
        Theme.rule
            .frame(width: DeckLayout.dividerWidth)
            .overlay {
                Color.clear
                    .frame(width: 9)
                    .contentShape(Rectangle())
                    .pointerStyle(.columnResize)
                    .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .named(Self.space))
                        .onChanged { dragged = DeckLayout.clamped($0.location.x, in: width) }
                        .onEnded {
                            model.deckSearch.setWidth(DeckLayout.clamped($0.location.x, in: width))
                            dragged = nil
                        })
                    .accessibilityElement()
                    .accessibilityLabel("Divider between the search and the deck")
                    .accessibilityValue("\(Int(search)) points")
                    .accessibilityAdjustableAction { direction in
                        let step: CGFloat = direction == .increment ? 40 : -40
                        model.deckSearch.setWidth(DeckLayout.clamped(search + step, in: width))
                    }
                    .accessibilityIdentifier("deck-divider")
            }
            .zIndex(1)
    }

    /// `+` and `-` on the selected card change its copies in this deck: a row's in its section, a result's as its `+` does.
    /// The owned copies are the card panel's.
    private func countKey(_ press: KeyPress) -> KeyPress.Result {
        guard !typing, press.modifiers.isDisjoint(with: [.command, .control, .option]), state.selected != nil else { return .ignored }
        switch press.typed {
        case "+": state.changeSelected(by: 1, model: model)
        case "-": state.changeSelected(by: -1, model: model)
        default: return .ignored
        }
        return .handled
    }
}

extension DeckScreenState {
    /// The selected card's copies in this deck: a row's in its section, a result's over all sections.
    func copies(_ library: UserLibrary) -> Int? {
        guard let selected, let deck = library.deck(game: gameID, id: deckID) else { return nil }
        return selected.id == selected.cardKey ? DeckRules.copies(deck, cardKey: selected.cardKey) : selectedCard(library)?.count ?? 0
    }

    /// One copy more or less of the selected card in this deck: a row's in its section, a result's as its `+` does. A row
    /// that is gone (taken off, moved elsewhere) comes back in its section with `+`.
    func changeSelected(by delta: Int, model: AppModel) {
        let library = model.library
        guard let selected, library.canChange(game: gameID), let game = Games.game(gameID) else { return }
        if let line = selectedCard(library) { return model.stepDeckCard(line, by: delta, game: gameID, deck: deckID) }
        if selected.id != selected.cardKey, selected.id.hasPrefix(selected.cardKey + "|") {
            guard delta > 0 else { return }
            let section = String(selected.id.dropFirst(selected.cardKey.count + 1))
            return library.changeDeck(game: gameID, id: deckID) {
                DeckRules.addingOne($0, cardKey: selected.cardKey, name: selected.name, section: section)
            }
        }
        func change(_ printings: [ProductRecord]) {
            let card = DeckCardToAdd(cardKey: selected.cardKey, name: selected.name, kind: model.deckKind(game: game, printings: printings))
            library.changeDeck(game: gameID, id: deckID) {
                delta > 0 ? DeckPage.addingOne($0, card, game: game) : DeckPage.takingOne($0, card, game: game)
            }
        }
        if let printings = search.deckPrintings[selected.cardKey] { return change(printings) }
        // The list has moved on to another text.
        Task {
            guard let printings = try? await model.reader.printings(game: gameID, cardKey: selected.cardKey), !printings.isEmpty,
                  library.canChange(game: gameID) else { return }
            change(printings)
        }
    }
}
#endif

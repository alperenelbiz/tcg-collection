#if os(macOS)
import SwiftUI

/// The Mac's deck page: the card search on the left, the deck on the right, a divider between them that can be dragged. The
/// widths and what yields in a narrow page are `DeckLayout`'s; the search's state is `AppModel.deckSearch`.
struct DeckWorkspace<DeckPane: View>: View {
    @Bindable var state: DeckScreenState
    /// Always in sight: above the deck, and its header above a search that lies over the deck. Nil until the deck is read.
    let summary: DeckSummary?
    /// The deck's own filter in the toolbar has the keys.
    let filters: Bool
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
                    VStack(spacing: 0) {
                        if isOver, let summary {
                            CoveredDeckSummary(summary: summary)
                                .padding([.horizontal, .top], Theme.margin)
                        }
                        DeckSearchPane(deckID: state.deckID, state: state.search, entry: state.entry, selected: $state.selected,
                                       typing: $typing)
                    }
                    .frame(width: search)
                }
                if !isOver, panes != .deck {
                    divider(at: search, in: width)
                }
                // Under the search it keeps its place, out of sight and reach.
                VStack(spacing: 0) {
                    if let summary {
                        DeckSummaryView(summary: summary, focus: $state.focus)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding([.horizontal, .top], Theme.margin)
                    }
                    deck(DeckLayout.deck(width: deckWidth - 2 * Theme.margin, searchHidden: panes == .deck))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                    .frame(width: deckWidth)
                    .opacity(isOver ? 0 : 1)
                    .disabled(isOver)
                    .accessibilityHidden(isOver)
            }
            .frame(width: width, alignment: .leading)
            .clipped()
            .coordinateSpace(.named(Self.space))
            .environment(\.typesBesideGallery, typing || filters)
            // Under a card's page there is no card panel, and more room than there will be.
            .onChange(of: Measured(hasRoom: DeckLayout.hasRoomForBoth(width), isOnShow: isOnShow), initial: true) { _, now in
                if now.isOnShow { setting.measured(hasRoom: now.hasRoom) }
            }
        }
        .onKeyPress(phases: [.down, .repeat], action: countKey)
        .background {
            // Command-F: the search's field, also while it is hidden behind the deck's own.
            if setting.isShown {
                Button("Find a Card to Add") { setting.show() }
                    .keyboardShortcut("f")
                    .opacity(0)
                    .accessibilityHidden(true)
            }
        }
        // Another deck does not open behind the search of this one. (A card's page keeps it.)
        .onAppear { setting.shows(deck: "\(state.gameID)|\(state.deckID)") }
        .onChange(of: isOnShow, initial: true) { _, onShow in setting.isOnShow = onShow }
        .onDisappear {
            guard model.screen != .deck(state.deckID) else { return }
            setting.closeOver()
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
        guard !typing, !filters, press.modifiers.isDisjoint(with: [.command, .control, .option]), state.selected != nil else { return .ignored }
        switch press.typed {
        case "+": state.changeSelected(by: 1, model: model)
        case "-": state.changeSelected(by: -1, model: model)
        default: return .ignored
        }
        return .handled
    }
}

/// The summary where the search hides the deck and its warnings. Without the buttons, which look at the hidden cards, and
/// without the warnings that only say a count again.
private struct CoveredDeckSummary: View {
    let summary: DeckSummary

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.lineGap) {
            DeckSummaryHeader(summary: summary)
            Group {
                if let missing = summary.missingText {
                    Text(missing)
                        .foregroundStyle(Theme.riskText)
                        .monospacedDigit()
                        .accessibilityIdentifier("deck-summary-missing")
                }
                if !summary.copyWarnings.isEmpty {
                    let warnings = summary.copyWarnings.joined(separator: " · ")
                    Text(warnings)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(2)
                        .help(warnings)
                        .accessibilityIdentifier("deck-summary-warning")
                }
            }
            .font(Theme.panelLineFont)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension DeckScreenState {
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

/// "Card search" in a deck's toolbar.
struct DeckSearchToggle: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let setting = model.deckSearch
        // Not the plain glass: without the card search the deck's own filter stands beside it with that one.
        let toggle = Toggle("Card Search", systemImage: "plus.magnifyingglass",
                            isOn: Binding(get: { setting.isShown }, set: { _ in setting.toggle() }))
        // Its name too, where the page is wide enough for both panes.
        Group {
            if setting.hasRoom { toggle.labelStyle(.titleAndIcon) } else { toggle.labelStyle(.iconOnly) }
        }
            .tint(Theme.faint)
            .help(setting.isShown ? "Hide the Card Search" : "Show the Card Search")
            .accessibilityIdentifier("deck-search-toggle")
    }
}
#endif

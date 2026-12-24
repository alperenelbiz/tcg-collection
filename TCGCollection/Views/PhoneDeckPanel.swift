#if os(iOS)
import SwiftUI

/// Undo in a deck screen's bar: the last change made since the deck was opened (`AppModel.deckScreenUndoName`).
struct DeckUndoButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let step = model.deckScreenUndoName
        Button(step.map { "Undo \($0.menu)" } ?? "Undo", systemImage: "arrow.uturn.backward") { model.undo() }
            .labelStyle(.iconOnly)
            .disabled(step == nil)
            .accessibilityIdentifier("deck-undo")
    }
}

extension View {
    /// The deck page's summary, in the place of the totals line. At the accessibility text sizes it would fill the screen:
    /// there it is the first thing of the scrolling page instead (`DeckView`).
    func pinnedDeckSummary(_ summary: DeckSummary?, state: DeckScreenState, addCards: (() -> Void)?) -> some View {
        modifier(PinnedDeckSummary(summary: summary, state: state, addCards: addCards))
    }

    /// Whether the keyboard is up.
    fileprivate func followsKeyboard(_ change: @escaping (Bool) -> Void) -> some View {
        onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in change(true) }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in change(false) }
    }

    /// "Add cards": the deck in a panel at the bottom of its search.
    func deckPanel(_ state: DeckScreenState) -> some View {
        modifier(DeckPanel(state: state))
    }
}

/// The summary of a deck page, with "Add cards" beside its type buttons: under them at the accessibility text sizes.
struct DeckPageSummary: View {
    let summary: DeckSummary
    @Binding var focus: DeckFocus?
    /// Nil: no button (an empty deck has one under its sentence; a deck that cannot change).
    let addCards: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: DeckSummaryHeader.gap) {
            DeckSummaryHeader(summary: summary)
            if typeSize.isAccessibilitySize {
                DeckFocusButtons(summary: summary, focus: $focus)
                button
            } else {
                HStack(spacing: Theme.lineGap * 2) {
                    DeckFocusButtons(summary: summary, focus: $focus)
                        // The row reaches the screen's edge at its left only.
                        .padding(.trailing, addCards == nil ? 0 : Theme.margin)
                    button
                }
            }
        }
    }

    @ViewBuilder private var button: some View {
        if let addCards {
            Button("Add cards", action: addCards)
                .buttonStyle(AddCardsButtonStyle())
                .accessibilityIdentifier("deck-add-cards")
        }
    }
}

/// The page's main button: the accent, in the shape of the buttons beside it.
private struct AddCardsButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.panelLineFont.weight(.semibold))
            .foregroundStyle(Theme.ground)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Theme.accent, in: Capsule())
            .opacity(configuration.isPressed ? 0.6 : 1)
            .frame(minHeight: CountControl.height)
            .contentShape(Rectangle())
            .fixedSize()
    }
}

private struct PinnedDeckSummary: ViewModifier {
    let summary: DeckSummary?
    @Bindable var state: DeckScreenState
    let addCards: (() -> Void)?
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .top, spacing: 0) {
            if let summary, !typeSize.isAccessibilitySize {
                Group {
                    // The card sheet and the keyboard take half the screen: the room left is the cards'.
                    if model.cardSheet == nil, !state.pageHasKeyboard {
                        DeckPageSummary(summary: summary, focus: $state.focus, addCards: addCards)
                    } else {
                        DeckSummaryHeader(summary: summary, showsParts: false)
                    }
                }
                    .padding(.horizontal, Theme.margin)
                    .padding(.vertical, Theme.lineGap)
                    .background(Theme.ground)
            }
        }
        .followsKeyboard { state.pageHasKeyboard = $0 }
    }
}

/// The deck under its own search. Closed it says how full the deck is; a press or a drag on its top opens the whole deck,
/// each card with its count, and closes it again.
///
/// The bottom of the screen: the card sheet lies over the panel. The keyboard leaves room for one line of it, and at the
/// accessibility text sizes for nothing; an open panel closes when the keyboard comes. The message after a change stands above
/// the closed panel (`AppModel.deckPanelHeight`), and over the open one only when that does not show the change itself.
private struct DeckPanel: ViewModifier {
    let state: DeckScreenState
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The height of the panel's top, which is all of it while closed.
    @State private var closedHeight: CGFloat = 0
    /// How far a finger has pulled it up; nil without one, also after a drag the system cancelled.
    @GestureState(reset: { _, transaction in transaction.animation = Self.motion }) private var pull: CGFloat? = nil
    @State private var typing = false
    /// The search is on show: a page pushed over it keeps its views alive.
    @State private var isShown = false

    private static let motion = Animation.snappy(duration: 0.3)

    private static let radius: CGFloat = 16
    /// What the open panel leaves free under the search field.
    private static let gapAbove: CGFloat = 8

    func body(content: Content) -> some View {
        let game = Games.game(state.gameID) ?? Games.all[0]
        let deck = model.library.canChange(game: state.gameID) ? model.library.deck(game: state.gameID, id: state.deckID) : nil
        let listed = deck.flatMap { listed($0, game: game) }
        let shows = listed != nil && !(typing && typeSize.isAccessibilitySize)
        let open = shows && state.panelOpen
        let cover = Cover(height: shows ? closedHeight : 0, open: open)
        // The deck page's join does not run while its page is covered.
        let key = DeckJoin.deckKey(game: state.gameID, model: model)
        content
            .accessibilityHidden(open)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Color.clear.frame(height: shows ? closedHeight : 0)
            }
            .overlay {
                if shows, let deck, let listed {
                    GeometryReader { area in
                        panel(deck, listed: listed, game: game, open: open, room: max(closedHeight, area.size.height - Self.gapAbove))
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                }
            }
            .task(id: key) {
                if let deck { await state.join.run(key, cardKeys: Set(deck.cards.map(\.cardKey)), model: model) }
            }
            .followsKeyboard { up in
                typing = up
                // The results are what a person types for.
                if up, state.panelOpen { move(open: false) }
            }
            // A keyboard of its own shows none on the screen.
            .onChange(of: state.search.text) { if state.panelOpen { move(open: false) } }
            .onChange(of: cover) { _, now in if isShown { tell(now) } }
            // Also after Back from a card's page, which `onDisappear` had cleared for.
            .onAppear {
                isShown = true
                tell(cover)
            }
            .onDisappear {
                isShown = false
                tell(Cover(height: 0, open: false))
            }
    }

    private struct Cover: Equatable {
        let height: CGFloat
        let open: Bool
    }

    private func tell(_ cover: Cover) {
        model.deckPanelHeight = cover.height
        model.deckPanelOpen = cover.open
    }

    private func listed(_ deck: Deck, game: GameDefinition) -> DeckContent? {
        let prices = model.prices, gameID = state.gameID
        return state.join.content(deck, game: game, decks: model.decksInPlay(game: gameID), sharing: model.library.sharing(game: gameID)) {
            prices.cheapest(game: gameID, productIDs: $0.map(\.productID))
        }
    }

    private func panel(_ deck: Deck, listed: DeckContent, game: GameDefinition, open: Bool, room: CGFloat) -> some View {
        let summary = DeckPage.summary(listed, deck: deck, game: game)
        let height = min(room, max(closedHeight, (open ? room : closedHeight) + (pull ?? 0)))
        return VStack(alignment: .leading, spacing: 0) {
            top(summary, open: open, room: room)
                .fixedSize(horizontal: false, vertical: true)
            if open || pull != nil {
                DeckPanelCards(state: state, deck: deck, sections: listed.sections, summary: summary, format: game.format(deck.format))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: closedHeight == 0 ? nil : height, alignment: .top)
        .clipped()
        .background {
            UnevenRoundedRectangle(topLeadingRadius: Self.radius, topTrailingRadius: Self.radius)
                .fill(Theme.surface)
                // Behind the tab bar too.
                .ignoresSafeArea(edges: .bottom)
        }
        // No `contentShape` here: the top's accessibility frame became the whole panel's with one. The fill takes the presses.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("deck-panel")
    }

    /// The part that opens and closes the panel. One element for VoiceOver, with the summary's sentence.
    private func top(_ summary: DeckSummary, open: Bool, room: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: DeckSummaryHeader.gap) {
            Capsule()
                .fill(Theme.faint)
                .frame(width: 36, height: 5)
                .frame(maxWidth: .infinity)
            // Not where they would take the cards' room: under the card sheet, at the accessibility sizes. The section
            // titles say them too.
            DeckSummaryHeader(summary: summary, showsParts: open && model.cardSheet == nil && !typeSize.isAccessibilitySize)
            if !open, !typing, let missing = summary.missingText {
                Text(missing)
                    .font(Theme.panelLineFont)
                    .monospacedDigit()
                    .foregroundStyle(Theme.riskText)
            }
        }
        .padding(.horizontal, Theme.margin)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .frame(minHeight: CountControl.height)
        // Its closed height at the open text would push the list: only the closed panel is measured.
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
            if !open, pull == nil { closedHeight = height }
        }
        .contentShape(Rectangle())
        .onTapGesture { move(open: !open) }
        .gesture(DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .updating($pull) { drag, pull, _ in pull = -drag.translation.height }
            .onEnded { drag in
                let end = (open ? room : closedHeight) - drag.predictedEndTranslation.height
                move(open: end > (room + closedHeight) / 2)
            })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary.sentence)
        .accessibilityHint(open ? "Closes the deck" : "Opens the deck")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { move(open: !open) }
        .accessibilityIdentifier("deck-panel-top")
    }

    private func move(open: Bool) {
        if open { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
        withAnimation(reduceMotion ? nil : Self.motion) { state.panelOpen = open }
    }
}

/// The open panel's deck: the type buttons, then every section in the deck page's list rows. A press on a card selects it
/// in the search's own selection, so the card sheet comes as from the search.
private struct DeckPanelCards: View {
    @Bindable var state: DeckScreenState
    let deck: Deck
    let sections: [DeckSectionView]
    let summary: DeckSummary
    let format: DeckFormat
    @Environment(AppModel.self) private var model

    var body: some View {
        if deck.cards.isEmpty {
            EmptyMessage(sentence: "This deck has no cards yet.")
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // They scroll away: above the card sheet there is room for little more than the selected row.
                    DeckFocusButtons(summary: summary, focus: $state.focus)
                        .padding(.bottom, Theme.lineGap * 2)
                    ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                        if index > 0 { RuleLine() }
                        DeckSectionBlock(section: section, warning: section.warning, mode: .list) { _ in EmptyView() } row: { line in
                            DeckListRow(line: line, format: format, canChange: true,
                                        // Under the card sheet the buttons are scrolled away.
                                        isFaded: summary.fades(line, focus: model.cardSheet == nil ? state.focus : nil), selected: Bindable(state.search).selected) {
                                model.stepDeckCard(line.card, by: $0, game: state.gameID, deck: state.deckID)
                            }
                        }
                    }
                }
                .padding([.horizontal, .bottom], Theme.margin)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityIdentifier("deck-panel-cards")
            .followsSelection(sections.flatMap { $0.groups.flatMap(\.lines) }, columns: 1, selected: Bindable(state.search).selected,
                              changesOwned: false) { $0.selection }
        }
    }
}
#endif

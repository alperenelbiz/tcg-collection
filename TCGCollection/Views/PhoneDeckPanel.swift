#if os(iOS)
import SwiftUI

/// Undo in a page's bar, for as long as there is something to take back; the message after a change goes after 6 s. On a deck's
/// screens the last change made since the deck was opened, on the lists the game's last one (`AppModel.deckScreenUndoName`).
struct UndoButton: View {
    var identifier = "list-undo"
    @Environment(AppModel.self) private var model

    var body: some View {
        let step = model.deckScreenUndoName
        Button(step.map { "Undo \($0.menu)" } ?? "Undo", systemImage: "arrow.uturn.backward") { model.undo() }
            .labelStyle(.iconOnly)
            .disabled(step == nil)
            .accessibilityIdentifier(identifier)
    }
}

extension View {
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

/// The deck under its own search. Closed it is one line of facts; a press or a drag on its top opens the whole deck, each card
/// with a stepper, and closes it again.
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
    @State private var typing = false
    /// The search is on show: a page pushed over it keeps its views alive.
    @State private var isShown = false

    func body(content: Content) -> some View {
        let game = Games.game(state.gameID) ?? Games.all[0]
        let deck = model.library.canChange(game: state.gameID) ? model.library.deck(game: state.gameID, id: state.deckID) : nil
        let listed = deck.flatMap { listed($0, game: game) }
        let shows = listed != nil && !(typing && typeSize.isAccessibilitySize)
        let open = shows && state.panelOpen
        let headings = deck.flatMap { deck in
            listed.map { DeckArrange.headings($0.sections, game: game, format: game.format(deck.format), grouping: model.deckGrouping,
                                              sort: model.deckSort) }
        } ?? []
        let summary = deck.flatMap { deck in listed.map { DeckPage.summary($0, deck: deck, game: game) } }
        let cover = Cover(height: shows ? closedHeight : 0, open: open)
        // The deck page's join does not run while its page is covered.
        let key = DeckJoin.deckKey(game: state.gameID, model: model)
        content
            .accessibilityHidden(open)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Color.clear.frame(height: shows ? closedHeight : 0)
            }
            .overlay {
                if shows, let listed, let summary {
                    GeometryReader { area in
                        DeckPanelFrame(summary: summary,
                                       cards: DeckPanelCards(state: state, headings: headings,
                                                             showsWorth: listed.note != CollectionList.catalogDownloading, game: game,
                                                             summary: summary),
                                       open: open, room: max(closedHeight, area.size.height), closedHeight: $closedHeight,
                                       move: { move(open: $0) })
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                }
            }
            // The page under this one does not look while it is covered.
            .onChange(of: DeckArrange.places(headings)) { _, places in if listed != nil { state.moved(to: places) } }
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

    private func listed(_ deck: Deck, game: GameDefinition) -> DeckContent? { state.content(deck, game: game, model: model) }

    private func move(open: Bool) {
        if open { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
        withAnimation(reduceMotion ? nil : DeckPanelFrame.motion) { state.panelOpen = open }
    }
}

/// The panel at its height, under the finger while it is pulled. It takes the finished deck: a drag draws this view and not the
/// deck again.
private struct DeckPanelFrame: View {
    let summary: DeckSummary
    let cards: DeckPanelCards
    let open: Bool
    let room: CGFloat
    /// The height of the panel's top, which is all of it while closed.
    @Binding var closedHeight: CGFloat
    let move: (_ open: Bool) -> Void
    /// How far a finger has pulled it up; nil without one, also after a drag the system cancelled.
    @GestureState(reset: { _, transaction in transaction.animation = Self.motion }) private var pull: CGFloat? = nil

    static let motion = Animation.snappy(duration: 0.3)

    private static let radius: CGFloat = 16

    var body: some View {
        let height = min(room, max(closedHeight, (open ? room : closedHeight) + (pull ?? 0)))
        VStack(alignment: .leading, spacing: 0) {
            top
                .fixedSize(horizontal: false, vertical: true)
            if open || pull != nil {
                cards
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
    private var top: some View {
        VStack(alignment: .leading, spacing: 8) {
            Capsule()
                .fill(Theme.faint)
                .frame(width: 36, height: 5)
                .frame(maxWidth: .infinity)
            DeckPanelFacts(summary: summary)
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
        .onTapGesture { move(!open) }
        .gesture(DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .updating($pull) { drag, pull, _ in pull = -drag.translation.height }
            .onEnded { drag in
                let end = (open ? room : closedHeight) - drag.predictedEndTranslation.height
                move(end > (room + closedHeight) / 2)
            })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary.sentence)
        .accessibilityHint(open ? "Closes the deck" : "Opens the deck")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { move(!open) }
        .accessibilityIdentifier("deck-panel-top")
    }
}

/// "**49** cards  **$120.40**  **5 missing**". The panel's top says it to VoiceOver.
private struct DeckPanelFacts: View {
    let summary: DeckSummary

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 18) { facts }
            HStack(spacing: 11) { facts }
            FlowLayout(spacing: 18, lineSpacing: 2) { facts }
        }
        .font(Theme.panelFont)
        .monospacedDigit()
        // As the deck page's header: the cards need the room.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    @ViewBuilder private var facts: some View {
        Text("\(Text("\(summary.cards)").fontWeight(.semibold).foregroundStyle(Theme.text)) \(Text(summary.cards == 1 ? "card" : "cards").foregroundStyle(Theme.muted))")
        if let price = summary.price { Text(price).fontWeight(.semibold).foregroundStyle(Theme.text) }
        if summary.missing > 0 { Text("\(summary.missing) missing").fontWeight(.semibold).foregroundStyle(Theme.riskText) }
    }
}

/// The open panel's deck: what the rules still want, then the deck page's headings with a stepper in each row. A press on a card
/// selects it in the search's own selection, so the card sheet comes as from the search.
private struct DeckPanelCards: View {
    @Bindable var state: DeckScreenState
    let headings: [DeckHeading]
    let showsWorth: Bool
    let game: GameDefinition
    let summary: DeckSummary

    var body: some View {
        if headings.isEmpty {
            EmptyMessage(sentence: "This deck has no cards yet.")
        } else {
            let selected = Bindable(state.search).selected
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    // It scrolls away: above the card sheet there is room for little more than the selected row.
                    if !summary.warnings.isEmpty {
                        Text(summary.warnings.joined(separator: " · "))
                            .font(Theme.panelLineFont)
                            .foregroundStyle(Theme.muted)
                            .padding(.horizontal, Theme.margin)
                            .accessibilityIdentifier("deck-panel-rules")
                    }
                    PhoneDeckList(state: state, headings: headings, showsWorth: showsWorth, game: game, summary: summary, selected: selected,
                                  showsStepper: true)
                }
                .padding(.bottom, Theme.margin)
                // As on the deck's page.
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            }
            .accessibilityIdentifier("deck-panel-cards")
            .followsSelection(DeckArrange.shown(headings, folded: state.folded, selected: selected.wrappedValue?.id), columns: 1,
                              selected: selected, changesOwned: false) { $0.selection }
        }
    }
}
#endif

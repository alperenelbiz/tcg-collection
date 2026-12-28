#if os(iOS)
import SwiftUI

/// One event: its header over its deck's art, the deck, the rounds, the notes and the details.
struct EventPageView: View {
    let gameID: String
    let eventID: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    /// The catalog's read of the deck's cards, as a deck's page makes it.
    @State private var join = DeckJoin()
    @State private var confirmsDelete = false
    /// The event just deleted here, while its page goes away.
    @State private var leaving: GameEvent?

    var body: some View {
        let library = model.library, stored = library.event(game: gameID, id: eventID)
        let game = Games.game(gameID) ?? Games.all[0]
        let deck = EventDeckShown(stored ?? leaving, model: model, gameID: gameID)
        let content = deck?.content(join, game: game, model: model)
        let key = DeckJoin.deckKey(game: gameID, model: model)
        page(stored ?? leaving, deck: deck, content: content, game: game)
            .listScreen("event", note: nil)
            .accessibilityIdentifier("event-page")
            .navigationTitle(stored?.name ?? "Event")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { UndoButton(identifier: "event-undo") }
                ToolbarItem(placement: .topBarTrailing) {
                    MoreMenu(identifier: "event-more") { if let stored { items(stored) } }
                        .disabled(stored == nil)
                }
            }
            .task(id: key) {
                if let deck { await join.run(key, cardKeys: Set(deck.deck.cards.map(\.cardKey)), model: model) }
            }
            .task(id: model.catalogVersion) { await model.readLegends() }
            .coversUndo(confirmsDelete)
            .confirmationDialog("Delete \(stored?.name ?? "this event")?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    leaving = stored
                    model.deleteEvent(eventID, game: gameID)
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Its rounds and notes go with it. You can undo this.")
            }
    }

    @ViewBuilder private func items(_ event: GameEvent) -> some View {
        Group {
            Button("Edit…", systemImage: "pencil") {
                model.openEventSheet(.form(EventDraft(event), event: event.id, game: gameID))
            }
            .accessibilityIdentifier("event-edit")
            Button("Change deck…", systemImage: "rectangle.stack") { model.openEventSheet(.deck(event: event.id, game: gameID)) }
                .accessibilityIdentifier("event-change-deck")
        }
        .disabled(!model.library.canChange(game: gameID))
        if let link = event.linkID, let url = URL(string: "https://playriftbound.com/en-US/events/\(link)") {
            Button("Open web page", systemImage: "safari") { openURL(url) }
                .accessibilityIdentifier("event-web")
        }
        Divider()
        Button("Delete Event…", systemImage: "trash", role: .destructive) { confirmsDelete = true }
            .disabled(!model.library.canChange(game: gameID))
            .accessibilityIdentifier("event-delete")
    }

    @ViewBuilder private func page(_ event: GameEvent?, deck: EventDeckShown?, content: DeckContent?, game: GameDefinition) -> some View {
        if let event {
            // None under the library's lines, as on a deck's page.
            let hasLines = model.library.problem(game: gameID) != nil || model.library.notice != nil
            let cover = content.flatMap { DeckCover.product($0.sections) }
            PhoneArtPage(name: event.name, cover: hasLines ? nil : cover, identifier: "event") {
                EventFacts(event: event, gameID: gameID)
            } content: {
                VStack(alignment: .leading, spacing: 0) {
                    EventDeckCard(event: event, shown: deck, cover: cover, gameID: gameID,
                                  missing: content.map { DeckPage.summary($0, deck: deck?.deck, game: game) } ?? 0)
                        .padding(.top, Theme.controlGap)
                    EventRounds(event: event, gameID: gameID)
                    EventNotes(eventID: event.id, stored: event.notes ?? "", gameID: gameID)
                        // Another event's page starts afresh.
                        .id(event.id)
                    EventDetails(event: event)
                }
                .padding(.horizontal, Theme.margin)
            }
            .scrollDismissesKeyboard(.interactively)
        } else if model.library.canChange(game: gameID) {
            EmptyMessage(sentence: "This event was removed.", identifier: "event-gone") {
                Button("Events") { dismiss() }
                    .accessibilityIdentifier("event-gone-back")
            }
        } else {
            Color.clear
        }
    }
}

private extension DeckPage {
    static func summary(_ content: DeckContent, deck: Deck?, game: GameDefinition) -> Int {
        deck.map { summary(content, deck: $0, game: game).missing } ?? 0
    }
}

/// The deck an event's page shows: the live one while the event follows it, else the event's copy.
struct EventDeckShown {
    let deck: Deck
    let isLive: Bool

    init?(_ event: GameEvent?, model: AppModel, gameID: String) {
        guard let event, let copy = event.deck else { return nil }
        let library = model.library
        let follows = EventRules.followsDeck(event, today: library.today, in: library.timeZone)
        if follows, let live = library.deck(game: gameID, id: copy.id) {
            (deck, isLive) = (live, true)
        } else {
            // Not active, under an id of its own: it takes no copies from the decks in play.
            (deck, isLive) = (Deck(id: "event|\(event.id)", name: copy.name, format: copy.format, active: false, cards: copy.cards), false)
        }
    }

    func content(_ join: DeckJoin, game: GameDefinition, model: AppModel) -> DeckContent? {
        join.content(deck, game: game, decks: model.decksInPlay(game: game.id), sharing: model.library.sharing(game: game.id)) {
            model.prices.cheapest(game: game.id, productIDs: $0.map(\.productID))
        }
    }
}

/// "**2–1–0**  **4th** of 16  Dec 28, Demo Cards"; before it is played "**Jan 9**, 15:00  Sample Game Shop".
private struct EventFacts: View {
    let event: GameEvent
    let gameID: String
    @Environment(AppModel.self) private var model

    var body: some View {
        FlowLayout(spacing: Theme.listTitleGap, lineSpacing: 2) { facts }
            .font(Theme.panelFont)
            .monospacedDigit()
            .foregroundStyle(Theme.muted)
    }

    @ViewBuilder private var facts: some View {
        let library = model.library, zone = library.timeZone
        let day = EventTexts.day(event.date, today: library.today, in: zone)
        // A place can be entered before the first round.
        if event.place != nil || EventRules.isPlayed(event, today: library.today, in: zone) {
            strong(EventRecord(event.rounds).text).accessibilityIdentifier("event-record")
            place
            Text([day, event.store].compactMap { $0 }.joined(separator: ", "))
        } else {
            Text("\(strong(day)), \(EventTexts.time(event.date, in: zone))")
            if let store = event.store { Text(store) }
        }
    }

    private func strong(_ text: String) -> Text { Text(text).fontWeight(.semibold).foregroundStyle(Theme.text) }

    /// The text alone has a place in the line; the touch target reaches past it.
    private var place: some View {
        let text = placeText
        return text.hidden()
            .fixedSize()
            .accessibilityHidden(true)
            .overlay {
                Button { model.openEventSheet(.place(event: event.id, game: gameID)) } label: {
                    text.frame(minWidth: Theme.toolHeight, minHeight: Theme.toolHeight).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .fixedSize()
                .disabled(!model.library.canChange(game: gameID))
                .accessibilityIdentifier("event-place")
            }
    }

    private var placeText: Text {
        guard let place = event.place else { return Text("Add place").foregroundStyle(Theme.text).underline() }
        let number = strong(EventStats.placeText(place: place, players: nil))
        return event.players.map { Text("\(number) of \($0)") } ?? number
    }
}

/// The event's deck. While the event follows it, a tap opens the deck itself; then the copy, read only. Without a deck it asks
/// for one.
private struct EventDeckCard: View {
    let event: GameEvent
    let shown: EventDeckShown?
    let cover: ProductRecord?
    let gameID: String
    let missing: Int
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if let shown, shown.isLive {
                Button { model.screen = .deck(shown.deck.id) } label: { card(shown) }
            } else if let shown {
                NavigationLink(value: EventDeckRoute(event: event.id)) { card(shown) }
            } else {
                Button { model.openEventSheet(.deck(event: event.id, game: gameID)) } label: { frame { title("Choose a deck") } }
                    .disabled(!model.library.canChange(game: gameID))
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("event-deck")
    }

    private func card(_ shown: EventDeckShown) -> some View {
        let cards = EventTexts.cards(shown.deck.cards.reduce(0) { $0 + $1.count })
        let isPlayed = !EventRules.followsDeck(event, today: model.library.today, in: model.library.timeZone)
        return frame {
            CardImage(product: cover, size: .tile)
                .frame(width: Theme.eventPictureWidth)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                title(shown.deck.name)
                Group {
                    if shown.isLive, missing > 0 {
                        Text("\(cards), \(Text("\(missing) missing").foregroundStyle(Theme.riskText))")
                    } else {
                        Text(isPlayed ? "\(cards), as played" : cards)
                    }
                }
                .font(Theme.panelLineFont)
                .foregroundStyle(Theme.muted)
            }
        }
    }

    private func title(_ text: String) -> some View {
        Text(text).font(Theme.panelFont.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(2)
    }

    private func frame(@ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: Theme.deckRowGap) {
            content()
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(Theme.panelLineFont.weight(.semibold)).foregroundStyle(Theme.muted)
        }
        .padding(Theme.eventCardPadding)
        .frame(maxWidth: .infinity, minHeight: Theme.eventRowHeight, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.eventCardRadius))
        .contentShape(RoundedRectangle(cornerRadius: Theme.eventCardRadius))
    }
}

private struct EventRounds: View {
    let event: GameEvent
    let gameID: String
    @Environment(AppModel.self) private var model

    var body: some View {
        // The round's sheet has no view yet: nothing may open it.
        let takesRounds = EventSheetView.shows(.round(event: event.id, round: nil, game: gameID)) && model.library.canChange(game: gameID)
        VStack(alignment: .leading, spacing: 0) {
            PhoneSectionHeading(title: "Rounds", count: EventTexts.rounds(event.rounds.count, of: event.plannedRounds),
                                trailing: EventTexts.roundsKind(format: event.format, bestOf: event.bestOf))
            ForEach(Array(event.rounds.enumerated()), id: \.element.id) { index, round in
                Button { open(round.id) } label: { EventRoundRow(number: index + 1, round: round, legends: model.legends) }
                    .buttonStyle(StillButtonStyle())
                    .disabled(!takesRounds)
                    .accessibilityIdentifier("event-round-\(index + 1)")
            }
            Group {
                if EventTexts.wantsRound(event.rounds.count, of: event.plannedRounds) {
                    Button { open(nil) } label: { Text("Add round").frame(maxWidth: .infinity) }
                        .sheetDefaultButton(onReturn: false)
                        .padding(.top, Theme.deckRowGap)
                } else {
                    Button("Add round") { open(nil) }.buttonStyle(.messageLink)
                }
            }
            .disabled(!takesRounds)
            .accessibilityIdentifier("event-add-round")
        }
    }

    private func open(_ round: String?) { model.openEventSheet(.round(event: event.id, round: round, game: gameID)) }
}

/// A row that is a button but looks the same while it is off.
private struct StillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// "2 ●● **Jinx** went second      Lost", its note under it.
private struct EventRoundRow: View {
    let number: Int
    let round: EventRound
    let legends: [Legend]
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var numberWidth = Theme.eventNumberWidth

    var body: some View {
        let opponent = EventTexts.opponent(round, legends: legends)
        HStack(alignment: .firstTextBaseline, spacing: Theme.deckRowSpacing) {
            Text("\(number)").foregroundStyle(Theme.faint).fixedSize().frame(minWidth: numberWidth, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: Theme.deckRowSpacing) {
                        who(opponent).lineLimit(1)
                        turn?.fixedSize()
                        Spacer(minLength: 0)
                        result
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        who(opponent)
                        turn
                        result
                    }
                }
                if let note = round.note {
                    Text(note)
                        .font(Theme.panelLineFont)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(Theme.panelFont)
        .monospacedDigit()
        .multilineTextAlignment(.leading)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, minHeight: Theme.phoneRowHeight, alignment: .leading)
        .overlay(alignment: .bottom) { Theme.rule.frame(height: 1).accessibilityHidden(true) }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func who(_ opponent: (name: String?, domains: [Domain])) -> some View {
        HStack(alignment: .center, spacing: Theme.deckRowSpacing) {
            if !opponent.domains.isEmpty { CardMarksView(marks: opponent.domains.map { .domain($0) }) }
            Text(opponent.name ?? "No opponent")
                .fontWeight(opponent.name == nil ? nil : .semibold)
                .foregroundStyle(opponent.name == nil ? Theme.muted : Theme.text)
        }
    }

    private var turn: Text? {
        round.wentFirst.map { Text($0 ? "went first" : "went second").font(Theme.panelLineFont).foregroundStyle(Theme.muted) }
    }

    /// "2–1  **Won**".
    private var result: some View {
        let isWon = round.result == .won || round.result == .bye
        return HStack(alignment: .firstTextBaseline, spacing: Theme.deckRowSpacing) {
            if let won = round.gamesWon, let lost = round.gamesLost {
                Text("\(won)–\(lost)").font(Theme.panelLineFont).foregroundStyle(Theme.muted)
            }
            Text(EventTexts.result(round)).fontWeight(.semibold).foregroundStyle(isWon ? Theme.text : Theme.muted)
        }
        .fixedSize()
    }
}

/// The event's notes, a field on the page. Every keystroke is kept on the device; the event gets them when the field is left,
/// the page goes away or the app leaves the front.
private struct EventNotes: View {
    let eventID: String
    let stored: String
    let gameID: String
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PhoneSectionHeading(title: "Notes")
                .overlay(alignment: .bottomTrailing) {
                    // Return makes a new line, so the field needs a way out.
                    if focused {
                        Button("Done") { focused = false }
                            .buttonStyle(.messageLink)
                            .accessibilityIdentifier("event-notes-done")
                    }
                }
            TextField("Add a note", text: Binding(get: { text }, set: { typed($0) }),
                      prompt: Text("Add a note").foregroundStyle(Theme.faint), axis: .vertical)
                .font(Theme.panelFont)
                .foregroundStyle(Theme.body)
                .focused($focused)
                .padding(.vertical, 11)
                .frame(minHeight: Theme.phoneRowHeight, alignment: .top)
                .disabled(!model.library.canChange(game: gameID))
                .accessibilityIdentifier("event-notes")
        }
        .onAppear(perform: save)
        .onDisappear(perform: save)
        .onChange(of: focused) { _, focused in if !focused { save() } }
        .onChange(of: scenePhase) { _, phase in if phase != .active { save() } }
        // Another device's notes, an undo. While something typed waits, the field is the user's.
        .onChange(of: stored) { if model.eventDrafts[notes: eventID] == nil { text = stored } }
    }

    private func typed(_ new: String) {
        // The field also writes its own text back.
        guard new != text else { return }
        text = new
        model.typed(new, notesOf: eventID, game: gameID)
    }

    private func save() {
        model.saveNotes(of: eventID, game: gameID)
        let shown = model.shownNotes(of: eventID, game: gameID)
        if text != shown { text = shown }
    }
}

/// What the header does not say.
private struct EventDetails: View {
    let event: GameEvent

    var body: some View {
        let rows = [("Address", event.address), ("Format", EventTexts.format(event.format).rest), ("Fee", event.fee)]
            .compactMap { label, value in value.map { (label: label, value: $0) } }
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                PhoneSectionHeading(title: "Details")
                ForEach(rows, id: \.label) { row in
                    LabelledRow(label: row.label) {
                        Text(row.value).foregroundStyle(Theme.text).textSelection(.enabled).padding(.vertical, 6)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

/// "Store   Sample Game Shop" on a hairline; at the accessibility text sizes the value stands under its label.
struct LabelledRow<Value: View>: View {
    let label: String
    @ViewBuilder let value: Value
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var width = Theme.formLabelWidth

    var body: some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Theme.deckRowSpacing))
        layout {
            Text(label)
                .foregroundStyle(Theme.muted)
                .frame(width: isLarge ? nil : width, alignment: .leading)
                .padding(.top, isLarge ? 8 : 0)
            value.frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(Theme.panelFont)
        .frame(maxWidth: .infinity, minHeight: Theme.formRowHeight, alignment: .leading)
        .overlay(alignment: .bottom) { Theme.rule.frame(height: 1).accessibilityHidden(true) }
    }
}
#endif

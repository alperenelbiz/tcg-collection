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
    #if os(macOS)
    @FocusState private var hasKeys: Bool
    #endif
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
            #if os(macOS)
            .eventPage((stored ?? leaving).map { event in
                EventHeader(name: event.name, cover: cover(content), identifier: "event", trailing: Theme.eventMoreWidth, press: { hasKeys = true }) { EventFacts(event: event, gameID: gameID) }
            })
            #endif
            .navigationTitle(stored?.name ?? "Event")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { UndoButton(identifier: "event-undo") }
                ToolbarItem(placement: .topBarTrailing) {
                    MoreMenu(identifier: "event-more") { if let stored { items(stored) } }
                        .disabled(stored == nil)
                }
            }
            #else
            .toolbar {
                // Alone at the right, over the art.
                ToolbarSpacer(.flexible)
                ToolbarItem {
                    Menu("More", systemImage: "ellipsis") { if let stored { items(stored) } }
                        .menuIndicator(.hidden)
                        .help("More")
                        .disabled(stored == nil)
                        .accessibilityIdentifier("event-more")
                }
            }
            #endif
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

    /// None under the library's lines, as on a deck's page.
    private func cover(_ content: DeckContent?) -> ProductRecord? {
        guard model.library.problem(game: gameID) == nil, model.library.notice == nil else { return nil }
        return content.flatMap { DeckCover.product($0.sections) }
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
            let card = EventDeckCard(event: event, shown: deck, cover: content.flatMap { DeckCover.product($0.sections) }, gameID: gameID,
                                     missing: content.map { DeckPage.summary($0, deck: deck?.deck, game: game) } ?? 0)
            let notes = EventNotes(eventID: event.id, stored: event.notes ?? "", gameID: gameID)
                // Another event's page starts afresh.
                .id(event.id)
            #if os(iOS)
            PhoneArtPage(name: event.name, cover: cover(content), identifier: "event") {
                EventFacts(event: event, gameID: gameID)
            } content: {
                VStack(alignment: .leading, spacing: 0) {
                    card.padding(.top, Theme.controlGap)
                    EventRounds(event: event, gameID: gameID)
                    notes
                    EventDetails(event: event)
                }
                .padding(.horizontal, Theme.margin)
            }
            .scrollDismissesKeyboard(.interactively)
            #else
            GeometryReader { page in
                ScrollView {
                    EventColumns(isWide: page.size.width >= Theme.eventPageWideWidth) {
                        card.padding(.top, Theme.sectionHeadingGap)
                        VStack(alignment: .leading, spacing: 0) {
                            EventRounds(event: event, gameID: gameID)
                            notes
                        }
                        EventDetails(event: event)
                    }
                    .padding(.horizontal, Theme.deckMargin)
                    .padding(.bottom, Theme.deckMargin)
                    .frame(minHeight: page.size.height, alignment: .top)
                    // A press beside the notes leaves them, also one on a text.
                    .contentShape(Rectangle())
                    .onTapGesture { hasKeys = true }
                    // Else a press that only brings the window to the front does nothing, where a button takes it.
                    .allowsWindowActivationEvents(true)
                }
                // The page has the keys when it opens, not the notes: a key pressed by mistake would be typed there.
                .background { KeysRest().focused($hasKeys) }
                .defaultFocus($hasKeys, true)
            }
            #endif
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
        #if os(iOS)
        FlowLayout(spacing: Theme.listTitleGap, lineSpacing: 2) { facts }
            .font(Theme.panelFont)
            .monospacedDigit()
            .foregroundStyle(Theme.muted)
        #else
        facts
        #endif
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
        #if os(iOS)
        let target = Theme.toolHeight
        #else
        let target = Theme.controlHeight
        #endif
        return text.hidden()
            .fixedSize()
            .accessibilityHidden(true)
            .overlay {
                Button { model.openEventSheet(.place(event: event.id, game: gameID)) } label: {
                    text.frame(minWidth: target, minHeight: target).contentShape(Rectangle())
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
                Button { model.openEventDeck(shown.deck.id) } label: { card(shown) }
            } else if let shown {
                NavigationLink(value: EventDeckRoute(event: event.id)) { card(shown) }
            } else {
                Button { model.openEventSheet(.deck(event: event.id, game: gameID)) } label: { EventCard { title("Choose a deck") } }
                    .disabled(!model.library.canChange(game: gameID))
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("event-deck")
    }

    private func card(_ shown: EventDeckShown) -> some View {
        let cards = EventTexts.cards(shown.deck.cards.reduce(0) { $0 + $1.count })
        let isPlayed = !EventRules.followsDeck(event, today: model.library.today, in: model.library.timeZone)
        return EventCard {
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
}

/// A card that opens something: its content on `surface`, with an arrow.
struct EventCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: Theme.deckRowGap) {
            content
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(Theme.panelLineFont.weight(.semibold)).foregroundStyle(Theme.muted)
        }
        .padding(Theme.eventCardPadding)
        .frame(maxWidth: .infinity, minHeight: Theme.eventCardHeight, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.eventCardRadius))
        .contentShape(RoundedRectangle(cornerRadius: Theme.eventCardRadius))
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
    #if os(macOS)
    @Environment(\.controlActiveState) private var activeState
    #endif
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeading(title: "Notes")
                .overlay(alignment: .bottomTrailing) {
                    // Return makes a new line, so the field needs a way out.
                    if focused {
                        Button("Done") { focused = false }
                            .buttonStyle(.messageLink)
                            .frame(minHeight: Theme.sectionHeadingHeight)
                            .accessibilityIdentifier("event-notes-done")
                    }
                }
            let shown = Binding(get: { text }, set: { typed($0) })
            Group {
                #if os(iOS)
                TextField("Add a note", text: shown, prompt: Text("Add a note").foregroundStyle(Theme.faint), axis: .vertical)
                #else
                NoteEditor(label: "Notes", prompt: "Add a note", text: shown)
                    .onKeyPress(.escape) {
                        focused = false
                        return .handled
                    }
                #endif
            }
                .font(Theme.panelFont)
                .foregroundStyle(Theme.body)
                .focused($focused)
                .padding(.vertical, 11)
                .frame(minHeight: Theme.sectionHeadingHeight, alignment: .top)
                #if os(macOS)
                // Also the space around the text takes a press.
                .background { Color.clear.contentShape(Rectangle()).onTapGesture { focused = true } }
                #endif
                .disabled(!model.library.canChange(game: gameID))
                .accessibilityIdentifier("event-notes")
        }
        .onAppear(perform: save)
        .onDisappear(perform: save)
        // Typed in another window: what is typed here goes on from it.
        .onChange(of: focused) { _, focused in if focused { take() } else { save() } }
        #if os(macOS)
        // The field keeps the focus of its window while another one has the keys.
        .onChange(of: activeState) { save() }
        #endif
        .onChange(of: scenePhase) { _, phase in if phase != .active { save() } }
        // Another device's notes, an undo. While something typed waits, the field is the user's. Not `stored`: an undo of
        // what is just being typed leaves that as it was.
        .onChange(of: model.library.version) {
            if text != stored, model.unsavedNotes(of: eventID, game: gameID) == nil { text = model.takeNotes(of: eventID, game: gameID) }
        }
    }

    private func typed(_ new: String) {
        // The field also writes its own text back.
        guard new != text else { return }
        text = new
        model.typed(new, notesOf: eventID, game: gameID)
    }

    private func save() {
        model.saveNotes(of: eventID, game: gameID)
        take()
    }

    private func take() {
        let shown = model.takeNotes(of: eventID, game: gameID)
        if text != shown { text = shown }
    }
}

/// What the header does not say; on the Mac also the day and the store.
private struct EventDetails: View {
    let event: GameEvent
    @Environment(AppModel.self) private var model

    private var first: [(String, String?)] {
        #if os(iOS)
        []
        #else
        let library = model.library, zone = library.timeZone
        return [("Date", "\(EventTexts.day(event.date, today: library.today, in: zone)), \(EventTexts.time(event.date, in: zone))"), ("Store", event.store)]
        #endif
    }

    var body: some View {
        let rows = (first + [("Address", event.address), ("Format", EventTexts.format(event.format).rest), ("Fee", event.fee)])
            .compactMap { label, value in value.map { (label: label, value: $0) } }
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeading(title: "Details")
                ForEach(rows, id: \.label) { row in
                    LabelledRow(label: row.label) {
                        Text(row.value).foregroundStyle(Theme.text).textSelection(.enabled).padding(.vertical, 6)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("event-details")
        }
    }
}

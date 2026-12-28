#if os(iOS)
import SwiftUI

/// What the events show: their open pages. The window keeps it (`ScreenMemory`).
@Observable
final class EventsScreenState: GameScreenState {
    let gameID: String
    var path = NavigationPath()

    init(gameID: String) { self.gameID = gameID }
}

/// The iPhone's events: what they add up to, the field for a link, then the upcoming and the played ones.
struct EventsView: View {
    @Bindable var state: EventsScreenState
    @Environment(AppModel.self) private var model

    var body: some View {
        let library = model.library, game = state.gameID
        let events = library.events(game: game), unreadable = EventTexts.unreadable(library.unreadableEvents(game: game))
        let sorted = EventRules.sorted(events, today: library.today, in: library.timeZone)
        ScrollView {
            // A refused file, a missing folder: the problem line says why. Before the first read: nothing.
            if library.canChange(game: game) || !events.isEmpty {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if !sorted.played.isEmpty {
                        PhoneListFacts(facts: [ListFact(number: "\(sorted.played.count)", word: "played"),
                                               ListFact(number: EventRecord(sorted.played.flatMap(\.rounds)).text, word: "record")],
                                       identifier: "events-totals")
                            .padding(.bottom, Theme.phoneHeadingGap)
                    }
                    EventLinkField(gameID: game)
                        .padding(.top, sorted.played.isEmpty ? Theme.controlGap : 0)
                    section("Upcoming", sorted.upcoming, isPlayed: false)
                    section("Played", sorted.played, isPlayed: true)
                    if let unreadable {
                        Text(unreadable)
                            .font(Theme.panelLineFont)
                            .foregroundStyle(Theme.muted)
                            .frame(minHeight: Theme.phoneRowHeight)
                            .accessibilityIdentifier("events-unreadable")
                    } else if events.isEmpty {
                        EmptyMessage(sentence: "No events yet. Paste a link from playriftbound.com or enter one by hand.",
                                     identifier: "events-empty") {
                            Button("New event…") { model.newEvent() }
                                .buttonStyle(.sheet)
                                .accessibilityIdentifier("events-empty-new")
                        }
                        .containerRelativeFrame(.vertical, alignment: .center) { height, _ in height * 0.7 }
                    }
                }
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, Theme.margin)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .listScreen("events", note: nil)
        .deckWords(true)
        .navigationTitle("Events")
        .navigationDestination(for: EventRoute.self) { EventPageView(gameID: game, eventID: $0.id) }
        .navigationDestination(for: EventDeckRoute.self) { EventDeckView(gameID: game, eventID: $0.event) }
        .task(id: model.pendingEvent) {
            // The stack of the old game is still alive for a moment.
            guard let id = model.pendingEvent, model.gameID == game else { return }
            model.pendingEvent = nil
            $state.path.kept(on: .events, in: model).wrappedValue.append(EventRoute(id: id))
        }
    }

    @ViewBuilder private func section(_ title: String, _ events: [GameEvent], isPlayed: Bool) -> some View {
        if !events.isEmpty {
            PhoneSectionHeading(title: title, count: "\(events.count)")
            ForEach(events) { event in
                NavigationLink(value: EventRoute(id: event.id)) { EventRow(event: event, isPlayed: isPlayed) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("event-row-\(event.id)")
            }
        }
    }
}

/// The white `+` in the bar.
struct NewEventButton: View {
    let gameID: String
    @Environment(AppModel.self) private var model

    var body: some View {
        Button { model.newEvent() } label: {
            Label("New event", systemImage: "plus")
                .fontWeight(.semibold)
                .foregroundStyle(Theme.ground)
        }
        .buttonStyle(.glassProminent)
        .tint(Theme.text)
        .disabled(!model.library.canChange(game: gameID))
        .accessibilityIdentifier("events-new")
    }
}

/// "Paste an event link". Return, or "New event" beside it, opens the form with the text; the text stays here until its event
/// is added.
private struct EventLinkField: View {
    let gameID: String
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        @Bindable var model = model
        let hasText = EventDraft.text(model.eventLink) != nil
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.controlGap))
                                                  : AnyLayout(HStackLayout(spacing: Theme.controlGap))
        layout {
            TextField("Paste an event link", text: $model.eventLink, prompt: Text("Paste an event link").foregroundStyle(Theme.faint))
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .onSubmit(open)
                .plainField()
                .accessibilityIdentifier("events-link")
            if hasText {
                Button("New event", action: open)
                    .buttonStyle(.sheet)
                    .fixedSize()
                    .accessibilityIdentifier("events-link-open")
            }
        }
        .disabled(!model.library.canChange(game: gameID))
    }

    private func open() {
        guard EventDraft.text(model.eventLink) != nil else { return }
        var draft = EventDraft()
        draft.link = model.eventLink
        model.newEvent(draft)
    }
}

/// "**Rounds**  2 of 3      Swiss, best of 1", on a line.
struct PhoneSectionHeading: View {
    let title: String
    var count: String?
    var trailing: String?

    var body: some View {
        let title = Text("\(Text(title).fontWeight(.semibold).foregroundStyle(Theme.text))  \(Text(count ?? "").foregroundStyle(Theme.faint))")
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.deckRowSpacing) {
                title.lineLimit(1)
                Spacer(minLength: 0)
                trailingText?.fixedSize()
            }
            VStack(alignment: .leading, spacing: 0) {
                title
                trailingText
            }
        }
        .font(Theme.panelFont)
        .monospacedDigit()
        .frame(maxWidth: .infinity, minHeight: Theme.phoneRowHeight, alignment: .leading)
        .overlay(alignment: .bottom) { Theme.ruleStrong.frame(height: 1) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .padding(.top, Theme.phoneHeadingGap)
    }

    private var trailingText: Text? { trailing.map { Text($0).foregroundStyle(Theme.muted) } }
}

/// One event of the list: its day, its name over the deck and the store, and at the right the time and the fee, or once it is
/// played the record and the place. At the accessibility text sizes these stand under each other.
private struct EventRow: View {
    let event: GameEvent
    let isPlayed: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .headline) private var dateWidth = Theme.eventDateWidth

    var body: some View {
        let zone = model.library.timeZone
        let place = event.place.map { EventStats.placeText(place: $0, players: event.players) }
        let main = isPlayed ? EventRecord(event.rounds).text : EventTexts.time(event.date, in: zone)
        let second = isPlayed ? place : event.fee
        let about = [event.deck?.name, event.store].compactMap { $0 }.joined(separator: ", ")
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(EventTexts.month(event.date, in: zone)) \(EventTexts.dayNumber(event.date, in: zone))")
                        .font(Theme.panelLineFont)
                        .foregroundStyle(Theme.muted)
                    name.lineLimit(3)
                    if !about.isEmpty { line(about).lineLimit(2) }
                    value(main)
                    if let second { line(second) }
                }
                .padding(.vertical, 8)
            } else {
                HStack(spacing: Theme.eventDateGap) {
                    VStack(spacing: 0) {
                        Text(EventTexts.month(event.date, in: zone)).font(Theme.labelFont).foregroundStyle(Theme.muted)
                        Text(EventTexts.dayNumber(event.date, in: zone)).font(Theme.eventDayFont).foregroundStyle(Theme.text)
                    }
                    .fixedSize()
                    .frame(width: dateWidth)
                    VStack(alignment: .leading, spacing: 2) {
                        name.lineLimit(1)
                        if !about.isEmpty { line(about).lineLimit(1) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .trailing, spacing: 2) {
                        value(main)
                        if let second { line(second).lineLimit(1) }
                    }
                    .fixedSize()
                }
            }
        }
        .monospacedDigit()
        .frame(maxWidth: .infinity, minHeight: Theme.eventRowHeight, alignment: .leading)
        .overlay(alignment: .bottom) { Theme.rule.frame(height: 1) }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([event.name, EventTexts.day(event.date, today: model.library.today, in: zone), about, main, second ?? ""]
            .filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
    }

    private var name: some View {
        Text(event.name).font(Theme.panelFont.weight(.semibold)).foregroundStyle(Theme.text)
    }

    private func value(_ text: String) -> some View {
        Text(text).font(Theme.panelFont.weight(.semibold)).foregroundStyle(Theme.text)
    }

    private func line(_ text: String) -> some View {
        Text(text).font(Theme.panelLineFont).foregroundStyle(Theme.muted)
    }
}
#endif

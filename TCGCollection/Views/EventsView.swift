import SwiftUI

/// What the events show: their open pages. The window keeps it (`ScreenMemory`).
@Observable
final class EventsScreenState: GameScreenState {
    let gameID: String
    var path = NavigationPath()
    #if os(macOS)
    /// The row or heading at the top of the list.
    var scrolledTo: String?
    #endif

    init(gameID: String) { self.gameID = gameID }
}

/// The window's Events state.
typealias EventsMemory = ScreenMemory<EventsScreenState>

/// The events: what they add up to, the field for a link, then the upcoming and the played ones.
struct EventsView: View {
    @Bindable var state: EventsScreenState
    @Environment(AppModel.self) private var model
    @Environment(\.windowID) private var windowID
    #if os(macOS)
    @State private var isWide = true
    #endif

    var body: some View {
        let library = model.library, game = state.gameID
        let events = library.events(game: game), unreadable = EventTexts.unreadable(library.unreadableEvents(game: game))
        let sorted = EventRules.sorted(events, today: library.today, in: library.timeZone)
        let facts = sorted.played.isEmpty ? [] : [ListFact(number: "\(sorted.played.count)", word: "played"),
                                                  ListFact(number: EventRecord(sorted.played.flatMap(\.rounds)).text, word: "record")]
        ScrollView {
            // A refused file, a missing folder: the problem line says why. Before the first read: nothing.
            if library.canChange(game: game) || !events.isEmpty {
                LazyVStack(alignment: .leading, spacing: 0) {
                    #if os(iOS)
                    if !facts.isEmpty {
                        PhoneListFacts(facts: facts, identifier: "events-totals")
                            .padding(.bottom, Theme.phoneHeadingGap)
                    }
                    EventLinkField(gameID: game)
                        .padding(.top, sorted.played.isEmpty ? Theme.controlGap : 0)
                    #else
                    EventLinkField(gameID: game).id("link")
                    #endif
                    section("Upcoming", sorted.upcoming, isPlayed: false)
                    section("Played", sorted.played, isPlayed: true)
                    if let unreadable {
                        Text(unreadable)
                            .font(Theme.panelLineFont)
                            .foregroundStyle(Theme.muted)
                            .frame(minHeight: Theme.sectionHeadingHeight)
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
                #if os(iOS)
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, Theme.margin)
                #else
                .scrollTargetLayout()
                .padding(.horizontal, Theme.deckMargin)
                .padding(.top, Theme.deckToolsTop)
                .padding(.bottom, Theme.deckMargin)
                .onGeometryChange(for: Bool.self) { $0.size.width - 2 * Theme.deckMargin >= Theme.eventRowWideWidth } action: { isWide = $0 }
                #endif
            }
        }
        #if os(iOS)
        .scrollDismissesKeyboard(.interactively)
        .listScreen("events", note: nil)
        .deckWords(true)
        #else
        .scrollPosition(id: $state.scrolledTo, anchor: .top)
        .listScreen("events", note: nil)
        .listPage(ListHeader(name: "Events", facts: library.canChange(game: game) || !events.isEmpty ? facts : []))
        #endif
        .navigationTitle("Events")
        .navigationDestination(for: EventRoute.self) { EventPageView(gameID: game, eventID: $0.id) }
        .navigationDestination(for: EventDeckRoute.self) { EventDeckView(gameID: game, eventID: $0.event) }
        .task(id: model.pendingEvent) {
            // The stack of the old game is still alive for a moment.
            guard let event = model.pendingEvent, model.gameID == game, event.opens(in: windowID) else { return }
            model.pendingEvent = nil
            $state.path.kept(on: .events, in: model).wrappedValue.append(EventRoute(id: event.id))
        }
    }

    @ViewBuilder private func section(_ title: String, _ events: [GameEvent], isPlayed: Bool) -> some View {
        if !events.isEmpty {
            SectionHeading(title: title, count: "\(events.count)")
            ForEach(events) { event in
                row(event, isPlayed: isPlayed)
                    // With one id in both sections the lazy stack keeps the upcoming row of an event that is played now.
                    .id("\(title) \(event.id)")
            }
        }
    }

    private func row(_ event: GameEvent, isPlayed: Bool) -> some View {
        #if os(iOS)
        NavigationLink(value: EventRoute(id: event.id)) { EventRow(event: event, isPlayed: isPlayed) }
            .buttonStyle(.plain)
            .accessibilityIdentifier("event-row-\(event.id)")
        #else
        MacEventRow(event: event, isPlayed: isPlayed, isWide: isWide)
        #endif
    }
}

#if os(iOS)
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
#endif

/// "Paste an event link". A paste, Return, or "New event" beside it, opens the form with the text; the text stays
/// here until its event is added. The Mac's "New event…" is always there: with a text in the field it takes that.
private struct EventLinkField: View {
    let gameID: String
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var isFocused: Bool

    var body: some View {
        let text = Binding(get: { model.eventLink }, set: { new in
            let old = model.eventLink
            model.eventLink = new
            if EventLink.isPaste(new, over: old) { open() }
        })
        #if os(iOS)
        let hasText = EventDraft.text(model.eventLink) != nil
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.controlGap))
                                                  : AnyLayout(HStackLayout(spacing: Theme.controlGap))
        layout {
            field(text)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .submitLabel(.go)
            if hasText {
                Button("New event", action: open)
                    .buttonStyle(.sheet)
                    .fixedSize()
                    .accessibilityIdentifier("events-link-open")
            }
        }
        .disabled(!model.library.canChange(game: gameID))
        #else
        HStack(spacing: Theme.controlGap) {
            field(text).frame(maxWidth: Theme.deckFieldMaxWidth)
            Button("New event…") { if EventDraft.text(model.eventLink) == nil { model.newEvent() } else { open() } }
                .buttonStyle(.sheet)
                .fixedSize()
                .accessibilityIdentifier("events-new")
        }
        .disabled(!model.library.canChange(game: gameID))
        #endif
    }

    private func field(_ text: Binding<String>) -> some View {
        TextField("Paste an event link", text: text, prompt: Text("Paste an event link").foregroundStyle(Theme.faint))
            .autocorrectionDisabled()
            .onSubmit(open)
            .focused($isFocused)
            .plainField()
            .accessibilityIdentifier("events-link")
    }

    private func open() {
        guard EventDraft.text(model.eventLink) != nil else { return }
        isFocused = false
        var draft = EventDraft()
        draft.link = model.eventLink
        model.newEvent(draft)
    }
}

/// "JAN" over "**9**".
struct EventDateColumn: View {
    let date: Date
    @Environment(AppModel.self) private var model
    @ScaledMetric(relativeTo: .headline) private var width = Theme.eventDateColumnWidth

    var body: some View {
        let zone = model.library.timeZone
        VStack(spacing: 0) {
            Text(EventTexts.month(date, in: zone)).font(Theme.labelFont).foregroundStyle(Theme.muted)
            Text(EventTexts.dayNumber(date, in: zone)).font(Theme.eventDateDayFont).foregroundStyle(Theme.text)
        }
        .fixedSize()
        .frame(width: width)
    }
}

/// One event of the list: its day, its name over the deck and the store, and at the right the time and the fee, or once it is
/// played the record and the place. At the accessibility text sizes these stand under each other. The Mac's profile has it too;
/// its list has `MacEventRow`.
struct EventRow: View {
    let event: GameEvent
    let isPlayed: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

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
                    EventDateColumn(date: event.date)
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
        .frame(maxWidth: .infinity, minHeight: Theme.eventDateRowHeight, alignment: .leading)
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

#if os(macOS)
/// One event of the Mac's list: "Dec **28**", its name, its deck, its store, the place and the record; before it is played the
/// time after the store and the fee for the place. In a narrow list the deck and the store stand under the name.
private struct MacEventRow: View {
    let event: GameEvent
    let isPlayed: Bool
    let isWide: Bool
    @Environment(AppModel.self) private var model
    @State private var hovering = false

    var body: some View {
        let zone = model.library.timeZone
        let time = isPlayed ? nil : EventTexts.time(event.date, in: zone)
        let store = [event.store, time].compactMap { $0 }.joined(separator: ", ")
        let place = isPlayed ? event.place.map { EventStats.placeText(place: $0, players: event.players) } : event.fee
        let record = isPlayed ? EventRecord(event.rounds).text : nil
        HStack(spacing: Theme.eventColumnGap) {
            Text("\(EventTexts.monthName(event.date, in: zone)) \(Text(EventTexts.dayNumber(event.date, in: zone)).font(Theme.eventDayFont).foregroundStyle(Theme.text))")
                .foregroundStyle(Theme.muted)
                .fixedSize()
                .frame(width: Theme.eventDateWidth, alignment: .leading)
            if isWide {
                SharedWidths(parts: [0.42, 0.24, 0.34], spacing: Theme.eventColumnGap) {
                    name.lineLimit(2)
                    deck.lineLimit(2)
                    text(store, Theme.muted).lineLimit(2)
                }
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    name.lineLimit(1)
                    HStack(spacing: Theme.eventColumnGap) {
                        deck.lineLimit(1).layoutPriority(1)
                        text(store, Theme.muted).lineLimit(1)
                    }
                    .font(Theme.lineFont)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            text(place ?? "", Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(Theme.setPriceScale)
                .frame(width: Theme.eventPlaceWidth, alignment: .trailing)
            // In a narrow list its room is the store's as long as there is none.
            if isWide || record != nil {
                text(record ?? "", Theme.text)
                    .fontWeight(.semibold)
                    .fixedSize()
                    .frame(width: Theme.eventRecordWidth, alignment: .trailing)
            }
        }
        .font(Theme.bodyFont)
        .monospacedDigit()
        .frame(minHeight: Theme.eventRowHeight)
        .overlay(alignment: .bottom) { Theme.rule.frame(height: 1) }
        .padding(.horizontal, Theme.deckRowInset)
        .background { if hovering { RoundedRectangle(cornerRadius: Theme.pictureRadius).fill(Theme.surface) } }
        // The link says it all, once.
        .accessibilityHidden(true)
        .overlay {
            NavigationLink(value: EventRoute(id: event.id)) { Color.clear.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .help([event.name, event.deck?.name, store].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n"))
                .accessibilityLabel([event.name, EventTexts.day(event.date, today: model.library.today, in: zone), event.deck?.name ?? "",
                                     store, place ?? "", record ?? ""].filter { !$0.isEmpty }.joined(separator: ", "))
                .accessibilityIdentifier("event-row-\(event.id)")
        }
        .onHover { hovering = $0 }
        .padding(.horizontal, -Theme.deckRowInset)
    }

    private var name: some View { text(event.name, Theme.text).fontWeight(.semibold) }
    private var deck: some View { text(event.deck?.name ?? "", Theme.body) }

    private func text(_ text: String, _ color: Color) -> some View {
        Text(text).foregroundStyle(color)
    }
}

/// Views beside each other, each with its part of the width: the columns of all rows stand under each other.
struct SharedWidths: Layout {
    let parts: [CGFloat]
    let spacing: CGFloat
    /// Else about one middle.
    var isAtTop = false

    private func width(_ index: Int, of width: CGFloat) -> CGFloat { max(width - spacing * CGFloat(parts.count - 1), 0) * parts[index] }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? Theme.eventRowWideWidth
        let height = subviews.indices.map { subviews[$0].sizeThatFits(ProposedViewSize(width: self.width($0, of: width), height: nil)).height }.max()
        return CGSize(width: width, height: height ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for index in subviews.indices {
            let width = width(index, of: bounds.width)
            subviews[index].place(at: CGPoint(x: x, y: isAtTop ? bounds.minY : bounds.midY), anchor: isAtTop ? .topLeading : .leading,
                                  proposal: ProposedViewSize(width: width, height: nil))
            x += width + spacing
        }
    }
}
#endif

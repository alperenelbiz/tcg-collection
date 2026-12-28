import SwiftUI

/// The deck as it was played in an event: names and counts, read only.
struct EventDeckView: View {
    let gameID: String
    let eventID: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var join = DeckJoin()

    var body: some View {
        let event = model.library.event(game: gameID, id: eventID)
        let game = Games.game(gameID) ?? Games.all[0]
        let shown = EventDeckShown(event, model: model, gameID: gameID)
        let key = DeckJoin.deckKey(game: gameID, model: model)
        Group {
            if let event, let shown {
                #if os(iOS)
                page(event, shown, content: shown.content(join, game: game, model: model), game: game)
                #else
                columns(shown, content: shown.content(join, game: game, model: model), game: game)
                #endif
            } else if model.library.canChange(game: gameID) {
                EmptyMessage(sentence: event == nil ? "This event was removed." : "This event has no deck.", identifier: "event-deck-gone") {
                    Button("Back") { dismiss() }
                }
            } else {
                Color.clear
            }
        }
        .listScreen("event-deck", note: nil)
        #if os(macOS)
        .eventPage(event.flatMap { event in shown.map { shown in
            EventHeader(name: shown.deck.name, identifier: "event-deck") { facts(event, shown) }
        } })
        #endif
        .navigationTitle(shown?.deck.name ?? "Deck")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task(id: key) {
            if let shown { await join.run(key, cardKeys: Set(shown.deck.cards.map(\.cardKey)), model: model) }
        }
    }

    private func headings(_ shown: EventDeckShown, _ content: DeckContent?, game: GameDefinition) -> [DeckHeading] {
        content.map {
            DeckArrange.headings($0.sections, game: game, format: game.format(shown.deck.format), grouping: .type, sort: .name)
        } ?? []
    }

    @ViewBuilder private func facts(_ event: GameEvent, _ shown: EventDeckShown) -> some View {
        let library = model.library, zone = library.timeZone
        let follows = EventRules.followsDeck(event, today: library.today, in: zone)
        let day = EventTexts.day(event.date, today: library.today, in: zone)
        let count = shown.deck.cards.reduce(0) { $0 + $1.count }
        Text("\(follows ? "For" : "As played on") \(strong(day))").accessibilityIdentifier("event-deck-day")
        #if os(macOS)
        Text(event.name)
        #endif
        Text("\(strong("\(count)")) \(count == 1 ? "card" : "cards")")
    }

    #if os(iOS)
    private func page(_ event: GameEvent, _ shown: EventDeckShown, content: DeckContent?, game: GameDefinition) -> some View {
        let headings = headings(shown, content, game: game)
        return PhoneArtPage(name: shown.deck.name, cover: nil, identifier: "event-deck", keepsArtRoom: false) {
            FlowLayout(spacing: Theme.listTitleGap, lineSpacing: 2) { facts(event, shown) }
            .font(Theme.panelFont)
            .foregroundStyle(Theme.muted)
        } content: {
            CatalogNote(text: content?.note, identifier: "event-deck-note")
            ForEach(headings) { heading in
                SectionHeading(title: heading.name, count: "\(heading.count)")
                    .padding(.horizontal, Theme.margin)
                    .padding(.top, heading.id == headings.first?.id ? -Theme.phoneHeadingGap : 0)
                ForEach(heading.lines) { line in
                    PlayedCardRow(count: line.card.count, name: line.name)
                        .padding(.horizontal, Theme.margin)
                        .accessibilityIdentifier("event-deck-card-\(line.card.cardKey)-\(line.card.section)")
                }
            }
        }
    }
    #else
    /// As the deck page's list: up to three columns.
    private func columns(_ shown: EventDeckShown, content: DeckContent?, game: GameDefinition) -> some View {
        VStack(spacing: 0) {
            CatalogNote(text: content?.note, identifier: "event-deck-note")
            GeometryReader { page in
                let runs = DeckLayout.runs(headings(shown, content, game: game), folded: [],
                                           columns: DeckLayout.deck(width: page.size.width - 2 * Theme.deckMargin).columns)
                ScrollView {
                    HStack(alignment: .top, spacing: DeckLayout.columnGap) {
                        ForEach(Array(runs.enumerated()), id: \.offset) { _, runs in
                            VStack(alignment: .leading, spacing: Theme.deckHeadingGap) {
                                ForEach(runs) { run in
                                    VStack(alignment: .leading, spacing: 0) {
                                        PlayedHeading(run: run)
                                        ForEach(run.heading.lines[run.lines]) { line in
                                            PlayedCardRow(count: line.card.count, name: line.name)
                                                .accessibilityIdentifier("event-deck-card-\(line.card.cardKey)-\(line.card.section)")
                                        }
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                        }
                    }
                    .padding(.horizontal, Theme.deckMargin)
                    .padding(.top, Theme.deckListTop)
                    .padding(.bottom, Theme.deckMargin)
                }
            }
        }
    }
    #endif

    private func strong(_ text: String) -> Text { Text(text).fontWeight(.semibold).foregroundStyle(Theme.text) }
}

#if os(macOS)
/// "**Units** 18", also where a heading goes on in the next column.
private struct PlayedHeading: View {
    let run: DeckRun

    var body: some View {
        let name = Text(run.heading.name).fontWeight(.semibold).foregroundStyle(Theme.text)
        Text(run.isContinued ? "\(name)\(Text(", continued").foregroundStyle(Theme.faint))" : "\(name)  \(Text("\(run.heading.count)").foregroundStyle(Theme.faint))")
            .font(Theme.bodyFont)
            .monospacedDigit()
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: Theme.deckHeadingHeight)
            .overlay(alignment: .bottom) { Theme.ruleStrong.frame(height: 1).accessibilityHidden(true) }
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("event-deck-heading-\(run.id)")
    }
}
#endif

private struct PlayedCardRow: View {
    let count: Int
    let name: String
    @ScaledMetric(relativeTo: .subheadline) private var countWidth = Theme.deckRowCountWidth

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.deckRowSpacing) {
            Text("\(count)").foregroundStyle(Theme.faint).fixedSize().frame(minWidth: countWidth, alignment: .leading)
            Text(name).foregroundStyle(Theme.body)
        }
        .font(Theme.panelFont)
        .monospacedDigit()
        #if os(iOS)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: Theme.eventDeckRowHeight, alignment: .leading)
        #else
        .lineLimit(1)
        .help(name)
        // `DeckLayout.runs` counts with it.
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Theme.deckRowHeight)
        #endif
        .overlay(alignment: .bottom) { Theme.rule.frame(height: 1).accessibilityHidden(true) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(count) \(name)")
    }
}

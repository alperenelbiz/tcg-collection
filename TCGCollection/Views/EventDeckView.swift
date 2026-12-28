#if os(iOS)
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
                page(event, shown, content: shown.content(join, game: game, model: model), game: game)
            } else if model.library.canChange(game: gameID) {
                EmptyMessage(sentence: event == nil ? "This event was removed." : "This event has no deck.", identifier: "event-deck-gone") {
                    Button("Back") { dismiss() }
                }
            } else {
                Color.clear
            }
        }
        .listScreen("event-deck", note: nil)
        .navigationTitle(shown?.deck.name ?? "Deck")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: key) {
            if let shown { await join.run(key, cardKeys: Set(shown.deck.cards.map(\.cardKey)), model: model) }
        }
    }

    private func page(_ event: GameEvent, _ shown: EventDeckShown, content: DeckContent?, game: GameDefinition) -> some View {
        let library = model.library, zone = library.timeZone
        let follows = EventRules.followsDeck(event, today: library.today, in: zone)
        let day = EventTexts.day(event.date, today: library.today, in: zone)
        let count = shown.deck.cards.reduce(0) { $0 + $1.count }
        let headings = content.map {
            DeckArrange.headings($0.sections, game: game, format: game.format(shown.deck.format), grouping: .type, sort: .name)
        } ?? []
        return PhoneArtPage(name: shown.deck.name, cover: nil, identifier: "event-deck", keepsArtRoom: false) {
            FlowLayout(spacing: Theme.listTitleGap, lineSpacing: 2) {
                Text("\(follows ? "For" : "As played on") \(strong(day))").accessibilityIdentifier("event-deck-day")
                Text("\(strong("\(count)")) \(count == 1 ? "card" : "cards")")
            }
            .font(Theme.panelFont)
            .foregroundStyle(Theme.muted)
        } content: {
            CatalogNote(text: content?.note, identifier: "event-deck-note")
            ForEach(headings) { heading in
                PhoneSectionHeading(title: heading.name, count: "\(heading.count)")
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

    private func strong(_ text: String) -> Text { Text(text).fontWeight(.semibold).foregroundStyle(Theme.text) }
}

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
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: Theme.eventDeckRowHeight, alignment: .leading)
        .overlay(alignment: .bottom) { Theme.rule.frame(height: 1).accessibilityHidden(true) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(count) \(name)")
    }
}
#endif

#if os(iOS)
import SwiftUI

/// The rounds of an event, and "Add round".
struct EventRounds: View {
    let event: GameEvent
    let gameID: String
    @Environment(AppModel.self) private var model

    var body: some View {
        let takesRounds = EventSheet.round(event: event.id, round: nil, game: gameID).hasView && model.library.canChange(game: gameID)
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
#endif

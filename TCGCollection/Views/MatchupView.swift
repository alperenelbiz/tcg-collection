import SwiftUI

/// "2–1  **Won**".
struct RoundResultText: View {
    let round: EventRound

    var body: some View {
        let isWon = round.result == .won || round.result == .bye
        HStack(alignment: .firstTextBaseline, spacing: Theme.controlGap) {
            if let won = round.gamesWon, let lost = round.gamesLost {
                Text("\(won)–\(lost)").font(Theme.panelLineFont).foregroundStyle(Theme.muted)
            }
            Text(EventTexts.result(round)).fontWeight(.semibold).foregroundStyle(isWon ? Theme.text : Theme.muted)
        }
        .fixedSize()
    }
}

/// Every round against one opponent, the newest first: its event and result, the day, the deck and who began, and the note. In a
/// wide page of the Mac these are columns, and there a press opens the event.
struct MatchupRounds: View {
    let matchup: Matchup
    var isWide = false
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.windowID) private var windowID

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            #if os(iOS)
            Theme.ruleStrong.frame(height: 1).accessibilityHidden(true)
            #endif
            ForEach(Array(matchup.rounds.enumerated()), id: \.offset) { index, played in
                line(played.event, played.round)
                    .accessibilityIdentifier("matchup-round-\(index + 1)")
            }
        }
    }

    @ViewBuilder private func line(_ event: GameEvent, _ round: EventRound) -> some View {
        #if os(iOS)
        row(event, round).accessibilityElement(children: .combine)
        #else
        Button { model.openEvent(event.id, in: windowID) } label: {
            Group { if isWide { columns(event, round) } else { row(event, round) } }.accessibilityElement(children: .combine)
        }
        .rowButton()
        #endif
    }

    #if os(macOS)
    private func columns(_ event: GameEvent, _ round: EventRound) -> some View {
        HStack(alignment: .top, spacing: Theme.profileRowGap) {
            Text(EventTexts.day(event.date, today: model.library.today, in: model.library.timeZone))
                .foregroundStyle(Theme.muted)
                .frame(width: Theme.matchupDayWidth, alignment: .leading)
            SharedWidths(parts: Theme.matchupParts, spacing: Theme.eventPageGap, isAtTop: true) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.name).fontWeight(.semibold).foregroundStyle(Theme.text)
                    Text([event.deck?.name, EventTexts.turn(round)].compactMap { $0 }.joined(separator: ", "))
                        .font(Theme.panelLineFont)
                        .foregroundStyle(Theme.muted)
                }
                Text(round.note ?? "").foregroundStyle(Theme.body)
            }
            RoundResultText(round: round).frame(width: Theme.matchupResultWidth, alignment: .trailing)
        }
        .padding(.vertical, 9)
        .profileRow()
    }
    #endif

    private func row(_ event: GameEvent, _ round: EventRound) -> some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                             : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Theme.profileRowGap))
        let about = [EventTexts.day(event.date, today: model.library.today, in: model.library.timeZone), event.deck?.name, EventTexts.turn(round)]
        return VStack(alignment: .leading, spacing: 2) {
            layout {
                Text(event.name)
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                RoundResultText(round: round)
            }
            Text(about.compactMap { $0 }.joined(separator: ", "))
                .font(Theme.panelLineFont)
                .foregroundStyle(Theme.muted)
            if let note = round.note {
                Text(note)
                    .foregroundStyle(Theme.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
        }
        .padding(.vertical, 9)
        .profileRow()
    }
}

#if os(iOS)
/// The page of a matchup, inside the profile.
struct MatchupView: View {
    /// Nil once its rounds are gone.
    let matchup: Matchup?

    var body: some View {
        Group {
            if let matchup {
                PhoneArtPage(name: matchup.title, cover: nil, identifier: "matchup", keepsArtRoom: false,
                             marks: matchup.legend?.domains.map { .domain($0) } ?? []) {
                    ProfileHeader(facts: ProfileFacts.line(matchup), identifier: "matchup-facts")
                } content: {
                    MatchupRounds(matchup: matchup).padding(.horizontal, Theme.margin)
                }
            } else {
                EmptyMessage(sentence: "There are no rounds against this opponent.")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background { Theme.ground.ignoresSafeArea() }
        .navigationTitle(matchup?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("matchup-page")
    }
}
#endif

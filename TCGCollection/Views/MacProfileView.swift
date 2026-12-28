#if os(macOS)
import SwiftUI

/// What the profile shows: its open matchup and the deck whose matchups it lists. The window keeps it (`ScreenMemory`).
@Observable
final class ProfileScreenState: GameScreenState {
    let gameID: String
    var path = NavigationPath()
    /// Nil: every deck.
    var deck: String?

    init(gameID: String) { self.gameID = gameID }

    func startAfresh() {
        deck = nil
        if !path.isEmpty { path = NavigationPath() }
    }
}

typealias ProfileMemory = ScreenMemory<ProfileScreenState>

/// Closes an open matchup when the Player role changes, also behind another screen. A game switch drops the whole state.
struct ProfileMemoryKeeper: View {
    let memory: ProfileMemory
    @Environment(AppModel.self) private var model

    var body: some View {
        Color.clear
            .accessibilityHidden(true)
            .onChange(of: model.profile(of: model.gameID).player) { memory.state(game: model.gameID).startAfresh() }
    }
}

/// How he plays the game on screen, or in a game without events what he owns there: matchups, decks, the player ID and
/// "Settings…" at the left, his events at the right; in a narrow page all under each other.
struct MacProfileView: View {
    @Bindable var state: ProfileScreenState
    /// The root's join, for what the decks miss.
    let activeDecks: DeckJoin
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings
    @Environment(\.windowID) private var windowID
    @State private var cover: ProductRecord?

    var body: some View {
        let id = state.gameID, game = Games.game(id) ?? Games.all[0], picture = model.library.me(game: id).picture
        let facts = ProfileFacts(game, model: model, read: activeDecks.read(game: id))
        GeometryReader { page in
            ScrollView {
                columns(facts, isWide: page.size.width >= Theme.profileWideWidth)
                    .padding(.horizontal, Theme.deckMargin)
                    .padding(.bottom, Theme.deckMargin)
            }
        }
        .listScreen("profile", note: nil)
        .eventPage(EventHeader(name: facts.name, cover: showsLines ? nil : cover.flatMap { $0.productID == picture ? $0 : nil },
                               identifier: "profile", trailing: Theme.profileEditWidth, hasBack: false) {
            if !facts.line.isEmpty { ProfileHeader(facts: facts.line, identifier: "profile-facts") }
        })
        .navigationTitle(facts.name)
        .toolbar {
            // Alone at the right, over the art.
            ToolbarSpacer(.flexible)
            ToolbarItem {
                Button("Edit", action: edit)
                    .disabled(model.meLocked(game: id) != nil)
                    .accessibilityIdentifier("profile-edit")
            }
        }
        .navigationDestination(for: ProfileRoute.self) { route in
            if case .matchup(let matchup) = route { MacMatchupView(route: matchup, gameID: id) }
        }
        .productRead(picture, game: id, into: $cover)
        .task(id: model.catalogVersion) { await model.readLegends() }
    }

    /// The library's lines stand under the header, and no art beside them.
    private var showsLines: Bool { model.library.problem(game: state.gameID) != nil || model.library.notice != nil }

    private func edit() { model.openEventSheet(.editMe(game: state.gameID)) }

    @ViewBuilder private func columns(_ facts: ProfileFacts, isWide: Bool) -> some View {
        if isWide {
            HStack(alignment: .top, spacing: Theme.eventPageGap) {
                column {
                    play(facts)
                    ProfilePlayerID(gameID: state.gameID)
                    settings
                }
                column {
                    events("Upcoming", facts.upcoming, isPlayed: false)
                    events("Played", facts.played, isPlayed: true)
                }
            }
        } else {
            column {
                events("Upcoming", facts.upcoming, isPlayed: false)
                play(facts)
                ProfilePlayerID(gameID: state.gameID)
                settings
                // Last: it grows with every event.
                events("Played", facts.played, isPlayed: true)
            }
        }
    }

    private func column(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content).frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func play(_ facts: ProfileFacts) -> some View {
        // The library's line over the page has said why.
        let isSaid = model.library.countsLocked(game: state.gameID) != nil && model.library.problem(game: state.gameID) != nil
        if facts.saysNoEvents, !isSaid {
            ProfileNoEvents(asksForMe: facts.asksForMe, gameID: state.gameID, edit: edit).padding(.top, Theme.deckMargin)
        }
        ProfileMatchups(facts: facts, deck: $state.deck)
        if facts.locked == nil || !isSaid {
            ProfileDecks(facts: facts, gameID: state.gameID).padding(.top, facts.locked == nil ? 0 : Theme.deckMargin)
        }
    }

    @ViewBuilder private func events(_ title: String, _ events: [GameEvent], isPlayed: Bool) -> some View {
        if !events.isEmpty {
            SectionHeading(title: title, count: "\(events.count)")
            ForEach(events) { event in
                Button { model.openEvent(event.id, in: windowID) } label: { EventRow(event: event, isPlayed: isPlayed) }
                    .rowButton()
                    .accessibilityIdentifier("profile-event-\(event.id)")
            }
        }
    }

    private var settings: some View {
        Button { openSettings() } label: {
            HStack(spacing: Theme.profileRowGap) {
                Text("Settings…").foregroundStyle(Theme.body)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(Theme.panelLineFont.weight(.semibold)).foregroundStyle(Theme.muted)
                    .accessibilityHidden(true)
            }
            .font(Theme.panelFont)
            .frame(maxWidth: .infinity, minHeight: Theme.profileRowHeight)
            .overlay(alignment: .top) { Theme.ruleStrong.frame(height: 1).accessibilityHidden(true) }
            .contentShape(Rectangle())
        }
        .rowButton()
        .padding(.top, Theme.deckMargin)
        .accessibilityIdentifier("profile-settings")
    }
}

/// Every round against one opponent, pushed on the profile.
private struct MacMatchupView: View {
    let route: MatchupRoute
    let gameID: String
    @Environment(AppModel.self) private var model

    var body: some View {
        let library = model.library
        let events = GameSections.showsEvents(model.profile(of: gameID), game: gameID) ? library.events(game: gameID) : []
        let played = EventRules.sorted(events, today: library.today, in: library.timeZone).played
        let matchup = ProfileFacts.matchup(route, played: played, legends: model.legends)
        GeometryReader { page in
            if let matchup {
                ScrollView {
                    MatchupRounds(matchup: matchup, isWide: page.size.width >= Theme.eventPageWideWidth)
                        .padding(.horizontal, Theme.deckMargin)
                        .padding(.vertical, Theme.controlGap)
                }
            } else {
                EmptyMessage(sentence: "There are no rounds against this opponent.")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .listScreen("matchup", note: nil)
        .accessibilityIdentifier("matchup-page")
        .eventPage(matchup.map { matchup in
            EventHeader(name: matchup.title, identifier: "matchup", domains: matchup.legend?.domains ?? []) {
                ProfileHeader(facts: ProfileFacts.line(matchup), identifier: "matchup-facts")
            }
        })
        .navigationTitle(matchup?.title ?? "")
        .task(id: model.catalogVersion) { await model.readLegends() }
    }
}

/// The profile's row at the foot of the sidebar: his picture and name, "Profile" without one. It is no row of the list.
struct SidebarProfile: View {
    /// After the press.
    let pressed: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        let game = model.gameID, name = model.library.shownName(game: game), isOn = model.screen == .profile
        Button {
            model.screen = .profile
            pressed()
        } label: {
            HStack(spacing: Theme.controlGap) {
                Avatar(game: game, size: Theme.avatarSize, fill: isOn ? Theme.raisedMark : Theme.raised)
                Text(name ?? "Profile")
                    .font(Theme.bodyFont.weight(isOn ? .semibold : .regular))
                    .foregroundStyle(isOn ? Theme.text : Theme.body)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Theme.controlGap)
            .frame(height: Theme.sidebarProfileHeight)
            .background { if isOn { RoundedRectangle(cornerRadius: Theme.sidebarRowRadius).fill(Theme.raised) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(name ?? "Profile")
        .accessibilityLabel(name.map { "Profile, \($0)" } ?? "Profile")
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("sidebar-profile")
        .padding(.horizontal, Theme.messageSidebarMargin)
        .padding(.vertical, Theme.controlGap)
    }
}
#endif

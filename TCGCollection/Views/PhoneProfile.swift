#if os(iOS)
import SwiftUI

/// The iPhone's profile, a sheet that his picture in the bar opens: how he plays the game on screen, or in a game without events
/// what he owns there, and at its foot Settings (the Mac has its Settings window and its Catalog menu). Matchups and the pages of
/// Settings open inside it; a deck or an event closes it and opens in the Decks tab (`AppModel.afterProfile`).
struct PhoneProfile: View {
    /// The root's join of the decks in play, for what they miss.
    let activeDecks: DeckJoin
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var path: [ProfileRoute] = []
    /// The deck whose matchups are shown; nil: all.
    @State private var deck: String?
    @State private var cover: ProductRecord?
    @State private var editing: EditedGame?
    @State private var confirmRebuild = false

    private struct EditedGame: Identifiable { let id: String }

    var body: some View {
        @Bindable var model = model
        let game = model.game, facts = ProfileFacts(game, model: model, read: activeDecks.read(game: game.id))
        NavigationStack(path: $path) {
            page(facts, game: game)
                .navigationDestination(for: ProfileRoute.self) { route in
                    switch route {
                    case .matchup(let matchup): MatchupView(matchup: facts.matchups(deck: matchup.deck).first { $0.id == matchup.id })
                    case .settings(.games): GamesSettingsPage()
                    case .settings(.folder): FolderSettingsPage()
                    case .settings(.catalog): CatalogSettingsPage(confirmRebuild: $confirmRebuild)
                    }
                }
        }
        .tint(Theme.text)
        .productRead(model.library.me(game: game.id).picture, game: game.id, into: $cover)
        .task(id: model.catalogVersion) { await model.readLegends() }
        .onChange(of: [game.id, "\(model.profile(of: game.id).player)"]) {
            deck = nil
            path = ProfileRoute.kept(path)
        }
        .presentationDetents([.large])
        .presentationBackground(Theme.ground)
        .sheet(item: $editing) { edited in
            ProfileEdit(me: model.library.me(game: edited.id), gameID: edited.id)
                .launchPhoneWidth(model)
                .environment(model)
                .preferredColorScheme(.dark)
        }
        // The root's dialogs cannot show over this sheet: it holds its own two (the Mac's Catalog menu's).
        .confirmationDialog(RootSheets.rebuildQuestion, isPresented: $confirmRebuild, titleVisibility: .visible) {
            Button("Rebuild catalog") { Task { await model.refresh(rebuild: true) } }
        }
        .confirmationDialog(model.backfillDialog?.title ?? "", isPresented: $model.asksBackfill,
                            titleVisibility: .visible) {
            Button(MissingDays.confirmTitle) { model.startBackfill() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(model.backfillDialog?.message ?? "")
        }
        .accessibilityIdentifier("profile-sheet")
    }

    private func page(_ facts: ProfileFacts, game: GameDefinition) -> some View {
        let cover = cover.flatMap { $0.gameID == game.id && $0.productID == model.library.me(game: game.id).picture ? $0 : nil }
        return PhoneArtPage(name: facts.name, cover: cover, identifier: "profile", keepsArtRoom: cover != nil, isPerson: true) {
            if !facts.line.isEmpty { ProfileHeader(facts: facts.line, identifier: "profile-facts") }
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                player(facts, game: game.id)
                ProfilePlayerID(gameID: game.id)
                settings(game: game.id)
            }
            .padding(.horizontal, Theme.margin)
        }
        .background { Theme.ground.ignoresSafeArea() }
        .navigationTitle(facts.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { model.showsProfile = false } label: { Label("Close", systemImage: "xmark") }
                    .accessibilityIdentifier("profile-close")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { edit(game.id) }
                    .disabled(model.meLocked(game: game.id) != nil)
                    .accessibilityIdentifier("profile-edit")
            }
        }
    }

    private func edit(_ game: String) { editing = EditedGame(id: game) }

    // MARK: How he plays

    @ViewBuilder private func player(_ facts: ProfileFacts, game: String) -> some View {
        if let next = facts.next { nextEvent(next) }
        if facts.saysNoEvents { ProfileNoEvents(asksForMe: facts.asksForMe, gameID: game) { edit(game) } }
        ProfileMatchups(facts: facts, deck: $deck)
        ProfileDecks(facts: facts, gameID: game)
    }

    private func nextEvent(_ event: GameEvent) -> some View {
        let zone = model.library.timeZone, when = EventTexts.weekday(event.date, in: zone)
        // At the largest text the day stands over the name, and nothing is cut.
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: Theme.deckRowGap))
        return Button { model.afterProfile { model.openEvent(event.id, in: nil) } } label: {
            EventCard {
                layout {
                    if isLarge {
                        Text("\(EventTexts.month(event.date, in: zone)) \(EventTexts.dayNumber(event.date, in: zone))")
                            .font(Theme.panelLineFont)
                            .foregroundStyle(Theme.muted)
                    } else {
                        EventDateColumn(date: event.date)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.name).font(Theme.panelFont.weight(.semibold)).foregroundStyle(Theme.text)
                        Text([when, event.store].compactMap { $0 }.joined(separator: ", "))
                            .font(Theme.panelLineFont)
                            .foregroundStyle(Theme.muted)
                    }
                    .lineLimit(isLarge ? nil : 2)
                }
                .multilineTextAlignment(.leading)
            }
        }
        .buttonStyle(.plain)
        .padding(.top, Theme.controlGap)
        .accessibilityIdentifier("profile-next")
    }

    // MARK: Settings

    @ViewBuilder private func settings(game: String) -> some View {
        let games = model.followedGames.count
        SectionHeading(title: "Settings")
        link("Games and roles", games == 1 ? "1 game" : "\(games) games", to: .games)
        link("Collection folder", UserFolder.place(model.library.folder?.path)?.short ?? "Not chosen", to: .folder)
        link("Catalog and prices", model.prices.day(game: game).map(PriceChart.label) ?? "No prices", to: .catalog)
        Text(model.statusLineText)
            .font(Theme.panelLineFont)
            .foregroundStyle(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, Theme.sheetSpacing)
            .accessibilityIdentifier("status-line")
    }

    private func link(_ title: String, _ value: String, to page: SettingsPage) -> some View {
        NavigationLink(value: ProfileRoute.settings(page)) { SettingsRow(title: title, value: value) }
            .buttonStyle(.plain)
            .accessibilityIdentifier("profile-settings-\(page.rawValue)")
    }
}

/// "Collection folder      iCloud Drive ›".
private struct SettingsRow: View {
    let title: String
    let value: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                                                  : AnyLayout(HStackLayout(spacing: Theme.profileRowGap))
        HStack(spacing: Theme.profileRowGap) {
            layout {
                Text(title).foregroundStyle(Theme.body).frame(maxWidth: .infinity, alignment: .leading)
                Text(value).foregroundStyle(Theme.muted).lineLimit(1).truncationMode(.middle)
            }
            Image(systemName: "chevron.right").font(Theme.panelLineFont.weight(.semibold)).foregroundStyle(Theme.muted)
                .accessibilityHidden(true)
        }
        .profileRow()
        .accessibilityElement(children: .combine)
    }
}

// MARK: The pages of Settings

private extension View {
    func settingsPage(_ title: String) -> some View {
        ScrollView {
            frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, Theme.margin)
        }
        .background { Theme.ground.ignoresSafeArea() }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.large)
    }
}

/// `GamesSettingsPane`'s rows and binding, and its note under them.
private struct GamesSettingsPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GameProfilesView(profiles: GamesSettingsPane.binding(model: model,
                                                                 rendered: GamesSettingsPane.profiles(model.library)),
                             rows: GamesSettingsPane.rows(model))
            Text(ProfileRows.settingsNote(onboarding: model.onboardingDue, events: true))
                .font(Theme.panelLineFont)
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Theme.ruleSpacing)
                .accessibilityIdentifier("settings-note")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings-games")
        .settingsPage("Games and roles")
    }
}

/// The folder's path, the library's problem and "Choose a folder…" (`askForFolder`: the profile closes first, then the folder
/// sheet opens).
private struct FolderSettingsPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let library = model.library
        VStack(alignment: .leading, spacing: Theme.controlGap) {
            Text(UserFolder.place(library.folder?.path)?.long ?? "No collection folder is chosen.")
                .font(Theme.panelFont)
                .foregroundStyle(Theme.text)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("settings-folder-path")
            Text("Your cards, lists, decks and events are kept here.")
                .font(Theme.panelLineFont)
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            if let problem = library.problem {
                Text(problem)
                    .font(Theme.panelFont)
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("settings-problem")
            }
            Button { model.askForFolder() } label: { Text("Choose a folder…").frame(maxWidth: .infinity) }
                .buttonStyle(.sheet)
                .accessibilityIdentifier("settings-choose-folder")
                .padding(.top, Theme.controlGap)
        }
        .settingsPage("Collection folder")
    }
}

/// The Mac's Catalog menu: off offline, while a sync runs and with a store in memory; the 90-day download only while
/// `canAskBackfill`.
private struct CatalogSettingsPage: View {
    @Binding var confirmRebuild: Bool
    @Environment(AppModel.self) private var model

    var body: some View {
        let catalogOff = model.options.offline || model.status.isSyncing || model.storeFailure != nil
        let day = model.prices.day(game: model.gameID)
        VStack(alignment: .leading, spacing: 0) {
            row("Prices of", day.map { "\(PriceChart.label($0)), \($0.prefix(4))" } ?? "No prices yet", id: "settings-price-day")
            row("Status", model.statusLineText, id: "settings-status")
            VStack(spacing: Theme.controlGap) {
                Button { Task { await model.refresh(rebuild: false) } } label: { wide("Refresh") }
                    .disabled(catalogOff)
                    .accessibilityIdentifier("settings-refresh")
                Button { confirmRebuild = true } label: { wide("Rebuild catalog…") }
                    .disabled(catalogOff)
                    .accessibilityIdentifier("settings-rebuild")
                Button { model.askBackfill() } label: { wide(MissingDays.menuTitle) }
                    .disabled(catalogOff || !model.canAskBackfill)
                    .accessibilityIdentifier("catalog-download-history")
            }
            .buttonStyle(.sheet)
            .padding(.top, Theme.margin)
        }
        .settingsPage("Catalog and prices")
    }

    private func wide(_ title: String) -> some View { Text(title).frame(maxWidth: .infinity) }

    private func row(_ label: String, _ value: String, id: String) -> some View {
        LabelledRow(label: label) {
            Text(value)
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 6)
                .accessibilityIdentifier(id)
        }
    }
}
#endif

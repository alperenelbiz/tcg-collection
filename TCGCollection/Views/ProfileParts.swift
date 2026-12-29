import SwiftUI

/// The pages inside the profile; those of Settings are the iPhone's.
nonisolated enum ProfileRoute: Hashable, Sendable {
    case matchup(MatchupRoute)
    case settings(SettingsPage)

    /// What stays open when the game or its Player role changes: a matchup was the old game's. The pages of Settings are no
    /// game's, and it is there that a game and a role are turned off.
    static func kept(_ path: [ProfileRoute]) -> [ProfileRoute] {
        path.contains { if case .matchup = $0 { true } else { false } } ? [] : path
    }
}

nonisolated enum SettingsPage: String, Hashable, Sendable { case games, folder, catalog }

/// What the profile of one game shows. Events are Riftbound's, and a player's (`GameSections.showsEvents`); every other game has
/// what he owns and his decks.
nonisolated struct ProfileFacts: Sendable {
    /// "best **3rd** of 22".
    struct Fact: Sendable, Equatable {
        var before: String?
        var number: String?
        var after: String?

        var text: String { [before, number, after].compactMap { $0 }.joined(separator: " ") }
    }

    /// A deck of a game without events.
    struct OwnDeck: Sendable, Identifiable {
        let deck: Deck
        let missing: Int

        var id: String { deck.id }
        var countText: String { EventTexts.cards(deck.cards.reduce(0) { $0 + $1.count }) }
        var missingText: String? { missing > 0 ? "\(missing) missing" : nil }
    }

    /// "Profile" without one.
    let name: String
    /// Nil until an event is played.
    let record: EventRecord?
    /// The played ones.
    let events: Int
    let best: (place: Int, players: Int?)?
    let next: GameEvent?
    let matchups: [Matchup]
    let playedDecks: [PlayedDeck]
    let ownDecks: [OwnDeck]
    /// Every copy he owns in the game.
    let cards: Int
    /// Under the name.
    let line: [Fact]
    let saysNoEvents: Bool
    /// Neither a name nor an ID.
    let asksForMe: Bool

    /// Why a game without events shows no number and no deck: its file cannot be read, or not yet.
    let locked: String?

    /// The soonest first; the newest first.
    let upcoming: [GameEvent]
    let played: [GameEvent]
    private let legends: [Legend]

    /// `name`: the one to show (`UserLibrary.shownName`). `legends` empty: the catalog is not read yet, and there are no matchups.
    /// `missing`: the copies each deck misses, by its id. `locked`: `UserLibrary.countsLocked`.
    init(game: GameDefinition, profile: GameProfile, me: Me, name: String?, events: [GameEvent], decks: [Deck], legends: [Legend],
         cards: Int, missing: [String: Int], today: String, zone: TimeZone, locked: String? = nil) {
        let hasEvents = GameSections.showsEvents(profile, game: game.id)
        let sorted = EventRules.sorted(hasEvents ? events : [], today: today, in: zone)
        self.name = name ?? "Profile"
        self.cards = cards
        self.legends = legends
        played = sorted.played
        upcoming = sorted.upcoming
        next = sorted.upcoming.first
        self.events = played.count
        record = played.isEmpty ? nil : EventRecord(played.flatMap(\.rounds))
        best = EventStats.best(played)
        matchups = legends.isEmpty ? [] : EventStats.matchups(played, legends: legends)
        playedDecks = EventStats.decks(played, live: decks)
        ownDecks = game.hasEvents || locked != nil ? [] : GameSections.decks(decks, profile: profile).map { OwnDeck(deck: $0, missing: missing[$0.id] ?? 0) }
        saysNoEvents = hasEvents && events.isEmpty
        self.locked = game.hasEvents ? nil : locked
        asksForMe = name == nil && me.playerID == nil

        var line: [Fact] = []
        if let record {
            line = [Fact(number: record.text, after: "record"), Fact(played.count, "event", "events")]
            if let best {
                line.append(Fact(before: "best", number: EventStats.placeText(place: best.place, players: nil),
                                 after: best.players.map { "of \($0)" }))
            }
        } else if !game.hasEvents {
            line = [Fact(before: game.name)]
            if locked == nil { line.append(Fact(cards, "card", "cards")) }
            if locked == nil, GameSections.showsDecks(profile) { line.append(Fact(decks.count, "deck", "decks")) }
        }
        self.line = line
    }

    /// The matchups of the rounds played with one deck; nil: with any.
    func matchups(deck: String?) -> [Matchup] {
        guard let deck, !legends.isEmpty else { return matchups }
        return EventStats.matchups(played, legends: legends, deck: deck)
    }

    /// The matchup a page shows; nil once its rounds are gone.
    static func matchup(_ route: MatchupRoute, played: [GameEvent], legends: [Legend]) -> Matchup? {
        legends.isEmpty ? nil : EventStats.matchups(played, legends: legends, deck: route.deck, only: route.id).first
    }

    /// "**1–3–0** record  first **1–0–0**  second **0–3–0**".
    static func line(_ matchup: Matchup) -> [Fact] {
        [Fact(number: matchup.record.text, after: "record"), Fact(before: "first", number: matchup.first.text),
         Fact(before: "second", number: matchup.second.text)]
    }

    /// Under the heading "Player ID" a row says "ID"; in a form that label stands alone.
    static func idLabel(game: String, inForm: Bool) -> String {
        let name = Games.game(game)?.playerIDName ?? "ID"
        return inForm && name == "ID" ? "Player ID" : name
    }

    /// In the empty field: what such an ID looks like.
    static func idPrompt(game: String) -> String { game == "riftbound" ? "Name#TAG" : "Your player ID" }
}

extension ProfileFacts {
    /// `read`: the join of the active decks, for what they miss.
    init(_ game: GameDefinition, model: AppModel, read: DeckRead?) {
        let library = model.library, decks = library.decks(game: game.id)
        let needs = DeckPage.needs(decks: model.decksInPlay(game: game.id), sharing: library.sharing(game: game.id), read: read)
        let missing = decks.compactMap { deck in
            DeckPage.sidebarCount(deck, read: read, available: DeckPage.available(to: deck, needs: needs, read: read)).flatMap { Int($0) }.map { (deck.id, $0) }
        }
        self.init(game: game, profile: model.profile(of: game.id), me: library.me(game: game.id),
                  name: library.shownName(game: game.id), events: library.events(game: game.id), decks: decks,
                  legends: model.legends, cards: library.rows(game: game.id).reduce(0) { $0 + $1.count },
                  missing: Dictionary(missing, uniquingKeysWith: { first, _ in first }), today: library.today, zone: library.timeZone,
                  locked: library.countsLocked(game: game.id))
    }
}

nonisolated extension ProfileFacts.Fact {
    init(_ count: Int, _ one: String, _ many: String) {
        let fact = ListFacts.fact(count, one, many)
        self.init(number: fact.number, after: fact.word)
    }
}

// MARK: The person

/// The user in a game: the art of the card he chose, cut round; without one a person.
struct Avatar: View {
    let game: String
    let size: CGFloat
    var fill = Theme.raised
    @Environment(AppModel.self) private var model
    @State private var product: ProductRecord?

    var body: some View {
        let picture = model.library.me(game: game).picture
        AvatarPicture(product: product.flatMap { $0.productID == picture && $0.gameID == game ? $0 : nil }, size: size, fill: fill)
            .productRead(picture, game: game, into: $product)
    }
}

struct AvatarPicture: View {
    let product: ProductRecord?
    let size: CGFloat
    /// Under the person.
    var fill = Theme.raised

    var body: some View {
        ZStack {
            fill
            // Seen until the art over it is loaded.
            Image(systemName: "person")
                .font(.system(size: size * 0.42))
                .foregroundStyle(Theme.text)
            if let product {
                // Wider than round: no art is as high as wide, and under it stands the card's text.
                CoverPicture(product: product, band: CGSize(width: size * 1.4, height: size), fills: true)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

extension View {
    /// Keeps `product` the catalog's card of `id`; nil without one.
    func productRead(_ id: Int?, game: String, into product: Binding<ProductRecord?>) -> some View {
        modifier(ProductRead(id: id, game: game, product: product))
    }
}

private struct ProductRead: ViewModifier {
    let id: Int?
    let game: String
    @Binding var product: ProductRecord?
    @Environment(AppModel.self) private var model

    private struct Key: Hashable {
        let id: Int?
        let game: String
        let catalog: Int
    }

    func body(content: Content) -> some View {
        content.task(id: Key(id: id, game: game, catalog: model.catalogVersion)) {
            guard let id else { product = nil; return }
            // A read that fails keeps the card there is.
            guard let read = try? await model.reader.products(ids: [id], game: game), !Task.isCancelled else { return }
            if product != read[id] { product = read[id] }
        }
    }
}

/// What stands under the name: "**9–5–1** record  **4** events  best **3rd** of 22", on more lines where it does not fit.
struct ProfileHeader: View {
    let facts: [ProfileFacts.Fact]
    let identifier: String

    var body: some View {
        FlowLayout(spacing: Theme.profileFactGap, lineSpacing: 2) {
            ForEach(Array(facts.enumerated()), id: \.offset) { _, fact in Text(text(fact)) }
        }
        .font(Theme.panelFont)
        .monospacedDigit()
        .foregroundStyle(Theme.muted)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(facts.map(\.text).joined(separator: ", "))
        .accessibilityIdentifier(identifier)
    }

    private func text(_ fact: ProfileFacts.Fact) -> AttributedString {
        var number = AttributedString(fact.number ?? "")
        number.font = Theme.panelFont.weight(.semibold)
        number.foregroundColor = Theme.text
        let parts = [fact.before.map { AttributedString($0) }, fact.number == nil ? nil : number, fact.after.map { AttributedString($0) }]
        return parts.compactMap { $0 }.reduce(AttributedString()) { $0.characters.isEmpty ? $1 : $0 + AttributedString(" ") + $1 }
    }
}

// MARK: Sections

/// "Matchups  15 rounds      Deck **All** ⌄", then a row for each opponent, which opens its page.
struct ProfileMatchups: View {
    let facts: ProfileFacts
    /// The deck whose matchups are shown; nil: all.
    @Binding var deck: String?

    var body: some View {
        if !facts.matchups.isEmpty {
            // A deck whose last round is gone is no choice any more.
            let chosen = facts.playedDecks.first { $0.id == deck }, shown = facts.matchups(deck: chosen?.id)
            let rounds = shown.reduce(0) { $0 + $1.record.rounds }
            SectionHeading(title: "Matchups", count: rounds == 1 ? "1 round" : "\(rounds) rounds") {
                #if os(iOS)
                PhoneToolMenu(name: "Deck", value: chosen?.name ?? "All", id: "profile-matchups-deck") { choices(chosen?.id) }
                    .lineLimit(1)
                #else
                ToolMenu(name: "Deck", value: chosen?.name ?? "All", showsName: true, id: "profile-matchups-deck") { choices(chosen?.id) }
                #endif
            }
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, matchup in
                NavigationLink(value: ProfileRoute.matchup(MatchupRoute(id: matchup.id, deck: chosen?.id))) { MatchupRow(matchup: matchup) }
                    .rowButton()
                    .accessibilityIdentifier("profile-matchup-\(index + 1)")
            }
        }
    }

    @ViewBuilder private func choices(_ chosen: String?) -> some View {
        choice("All", nil, chosen: chosen)
        ForEach(facts.playedDecks) { choice($0.name, $0.id, chosen: chosen) }
    }

    private func choice(_ title: String, _ id: String?, chosen: String?) -> some View {
        Toggle(title, isOn: Binding(get: { chosen == id }, set: { if $0 { deck = id } }))
    }
}

/// The played decks with their record, or in a game without events his decks with what they miss.
struct ProfileDecks: View {
    let facts: ProfileFacts
    let gameID: String
    @Environment(AppModel.self) private var model

    var body: some View {
        if !facts.playedDecks.isEmpty {
            SectionHeading(title: "Decks")
            ForEach(facts.playedDecks) { played in
                let row = ProfileDeckRow(played, gameID: gameID, legends: model.legends)
                if played.isGone {
                    row.accessibilityIdentifier("profile-deck-\(played.id)")
                } else {
                    button(played.id) { row }
                }
            }
        }
        if let locked = facts.locked {
            Text(locked)
                .font(Theme.panelFont)
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("profile-locked")
        }
        if !facts.ownDecks.isEmpty {
            SectionHeading(title: "Decks")
            ForEach(facts.ownDecks) { own in button(own.id) { ProfileDeckRow(own, gameID: gameID) } }
        }
    }

    private func button(_ id: String, @ViewBuilder _ row: () -> some View) -> some View {
        Button { model.openProfileDeck(id) } label: { row() }
            .rowButton()
            .accessibilityIdentifier("profile-deck-\(id)")
    }
}

struct ProfilePlayerID: View {
    let gameID: String
    @Environment(AppModel.self) private var model

    var body: some View {
        if let id = model.library.me(game: gameID).playerID {
            SectionHeading(title: "Player ID")
            PlayerIDRow(gameID: gameID, playerID: id)
        }
    }
}

/// In place of the record and the matchups before the first event.
struct ProfileNoEvents: View {
    let asksForMe: Bool
    let gameID: String
    let edit: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        let library = model.library
        // A file that cannot be read, a missing folder: "no events" would not be true.
        let locked = library.countsLocked(game: gameID), unreadable = EventTexts.unreadable(library.unreadableEvents(game: gameID))
        VStack(alignment: .leading, spacing: Theme.sheetSpacing) {
            Text(locked ?? unreadable ?? "No events yet. Your record and matchups come here after your first event.")
                .font(Theme.panelFont)
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("profile-no-events")
            if locked == nil {
                SheetButtons {
                    Button("New event…") { model.afterProfile { model.newEvent() } }
                        .sheetDefaultButton(onReturn: false)
                        .accessibilityIdentifier("profile-new-event")
                    if asksForMe {
                        Button("Add name and ID", action: edit)
                            .buttonStyle(.sheet)
                            .accessibilityIdentifier("profile-add-me")
                    }
                }
            }
        }
    }
}

// MARK: Rows

extension View {
    /// A row that is pressed: on the Mac a fill shows it under the pointer.
    func rowButton() -> some View {
        #if os(iOS)
        buttonStyle(.plain)
        #else
        buttonStyle(HoverRowStyle())
        #endif
    }
}

#if os(macOS)
private struct HoverRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Row(label: configuration.label, isPressed: configuration.isPressed) }

    private struct Row<Label: View>: View {
        let label: Label
        let isPressed: Bool
        @State private var hovering = false

        var body: some View {
            label
                .background {
                    if hovering || isPressed {
                        RoundedRectangle(cornerRadius: Theme.pictureRadius)
                            .fill(isPressed ? Theme.raised : Theme.surface)
                            .padding(.horizontal, -Theme.deckRowInset)
                    }
                }
                .onHover { hovering = $0 }
        }
    }
}
#endif

/// The last results, the oldest first: filled for a win, hollow for a loss, grey for a draw.
struct ResultSquares: View {
    let results: [RoundResult]

    var body: some View {
        HStack(spacing: Theme.resultSquareGap) {
            ForEach(Array(results.enumerated()), id: \.offset) { _, result in
                let square = RoundedRectangle(cornerRadius: Theme.resultSquareRadius)
                switch result {
                case .won, .bye: square.fill(Theme.text)
                case .lost: square.strokeBorder(Theme.faint, lineWidth: 1.5)
                case .draw: square.fill(Theme.faint)
                }
            }
            .frame(width: Theme.resultSquare, height: Theme.resultSquare)
        }
        .accessibilityElement()
        .accessibilityLabel(Self.spoken(results))
    }

    nonisolated static func spoken(_ results: [RoundResult]) -> String {
        results.map { result in
            switch result {
            case .won, .bye: "won"
            case .lost: "lost"
            case .draw: "draw"
            }
        }.joined(separator: ", ")
    }
}

/// "●● Jinx      ■□□□  **1–3–0**".
struct MatchupRow: View {
    let matchup: Matchup
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: Theme.profileRowGap))
        layout {
            HStack(spacing: Theme.profileRowGap) {
                if let domains = matchup.legend?.domains, !domains.isEmpty { DomainDots(domains: domains) }
                Text(matchup.title)
                    .foregroundStyle(Theme.body)
                    .lineLimit(isLarge ? 3 : 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: Theme.profileRowGap) {
                ResultSquares(results: matchup.last)
                Text(matchup.record.text).fontWeight(.semibold).foregroundStyle(Theme.text)
            }
            .fixedSize()
        }
        .profileRow()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(matchup.title), \(matchup.record.text), \(ResultSquares.spoken(matchup.last))")
    }
}

/// "▣ Kai'Sa Burn, 3 events      **8–3–1**", or in a game without events "▣ Mix, 64 cards      **3 missing**".
struct ProfileDeckRow: View {
    /// Whose cover stands before the name: of a played deck, the copy played last.
    let cover: Deck
    let gameID: String
    let name: String
    let about: String
    let value: String?
    var isMissing = false
    /// Only a cover without a picture shows them.
    let legends: [Legend]
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ played: PlayedDeck, gameID: String, legends: [Legend]) {
        // Under an id of its own: it is no deck of the game.
        cover = Deck(id: "played|\(played.id)", name: played.name, format: played.newest.format, active: false, cards: played.newest.cards)
        self.gameID = gameID
        self.legends = legends
        name = played.name
        about = played.events == 1 ? "1 event" : "\(played.events) events"
        value = played.record.text
    }

    init(_ own: ProfileFacts.OwnDeck, gameID: String) {
        cover = own.deck
        self.gameID = gameID
        legends = []
        name = own.deck.name
        about = own.countText
        value = own.missingText
        isMissing = true
    }

    var body: some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: Theme.profileRowGap))
        layout {
            HStack(spacing: Theme.profileRowGap) {
                DeckCoverRead(deck: cover, gameID: gameID) { product in
                    let side = Theme.profileDeckPicture
                    ZStack {
                        Theme.raised
                        if let domains, !domains.isEmpty { DomainDots(domains: domains) }
                        if let product { CoverPicture(product: product, band: CGSize(width: side * 1.4, height: side), fills: true) }
                    }
                    .frame(width: side, height: side)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.pictureRadius))
                    .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).foregroundStyle(Theme.body).lineLimit(isLarge ? 3 : 1)
                    Text(about).font(Theme.panelLineFont).foregroundStyle(Theme.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let value {
                Text(value).fontWeight(.semibold).foregroundStyle(isMissing ? Theme.riskText : Theme.text).fixedSize()
            }
        }
        .profileRow(padding: Theme.profileDeckPadding)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([name, about, value].compactMap { $0 }.joined(separator: ", "))
    }

    private var domains: [Domain]? {
        let keys = Set(cover.cards.map(\.cardKey))
        return legends.first { keys.contains($0.id) }?.domains
    }
}

/// "Riot ID   Sam#0000   ⧉". The button says "Copied" for two seconds.
struct PlayerIDRow: View {
    let gameID: String
    let playerID: String
    @State private var copy = DeckExportCopy(write: Pasteboard.write)
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: Theme.profileRowGap))
        HStack(spacing: Theme.profileRowGap) {
            layout {
                Text(ProfileFacts.idLabel(game: gameID, inForm: false))
                    .foregroundStyle(Theme.muted)
                    .frame(width: isLarge ? nil : Theme.profileLabelWidth, alignment: .leading)
                Text(playerID)
                    .foregroundStyle(Theme.text)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("profile-player-id")
            }
            Button { copy.copy(playerID) } label: {
                Group {
                    if copy.copied { Text("Copied") } else { Image(systemName: "square.on.square") }
                }
                .font(Theme.panelLineFont)
                .foregroundStyle(Theme.muted)
                .frame(minWidth: Theme.profileRowHeight, minHeight: Theme.profileRowHeight, alignment: .trailing)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .fixedSize()
            .accessibilityLabel(copy.copied ? "Copied" : "Copy the player ID")
            .accessibilityIdentifier("profile-copy-id")
        }
        .profileRow()
        .task(id: copy.copied) {
            guard copy.copied else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copy.copied = false }
        }
    }
}

extension View {
    /// A row of the profile, on a hairline.
    func profileRow(padding: CGFloat = 2) -> some View {
        font(Theme.panelFont)
            .monospacedDigit()
            .multilineTextAlignment(.leading)
            .padding(.vertical, padding)
            .frame(maxWidth: .infinity, minHeight: Theme.profileRowHeight, alignment: .leading)
            .overlay(alignment: .bottom) { Theme.rule.frame(height: 1).accessibilityHidden(true) }
            .contentShape(Rectangle())
    }
}

/// Reads the card a deck's cover is made of (`DeckCover`); nil until it is read and when there is none.
struct DeckCoverRead<Content: View>: View {
    let deck: Deck
    let gameID: String
    @ViewBuilder let content: (ProductRecord?) -> Content
    @Environment(AppModel.self) private var model
    @State private var join = DeckJoin()

    var body: some View {
        let game = Games.game(gameID) ?? Games.all[0]
        let read = join.content(deck, game: game, decks: [], sharing: [:]) {
            model.prices.cheapest(game: gameID, productIDs: $0.map(\.productID))
        }
        content(read.flatMap { DeckCover.product($0.sections) })
            .task(id: DeckJoin.deckKey(game: gameID, model: model)) {
                await join.run(DeckJoin.deckKey(game: gameID, model: model), cardKeys: Set(deck.cards.map(\.cardKey)), model: model)
            }
    }
}

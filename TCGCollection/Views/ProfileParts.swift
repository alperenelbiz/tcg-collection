import SwiftUI

/// The pages inside the iPhone's profile.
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

    private let played: [GameEvent]
    private let legends: [Legend]

    /// `name`: the one to show (`UserLibrary.shownName`). `legends` empty: the catalog is not read yet, and there are no matchups.
    /// `missing`: the copies each deck misses, by its id. `locked`: `UserLibrary.countsLocked`.
    init(game: GameDefinition, profile: GameProfile, me: Me, name: String?, events: [GameEvent], decks: [Deck], legends: [Legend],
         cards: Int, missing: [String: Int], today: String, zone: TimeZone, locked: String? = nil) {
        let hasEvents = GameSections.showsEvents(profile, game: game.id), isRiftbound = GameSections.showsEvents(.all, game: game.id)
        let sorted = EventRules.sorted(hasEvents ? events : [], today: today, in: zone)
        self.name = name ?? "Profile"
        self.cards = cards
        self.legends = legends
        played = sorted.played
        next = sorted.upcoming.first
        self.events = played.count
        record = played.isEmpty ? nil : EventRecord(played.flatMap(\.rounds))
        best = EventStats.best(played)
        matchups = legends.isEmpty ? [] : EventStats.matchups(played, legends: legends)
        playedDecks = EventStats.decks(played, live: decks)
        ownDecks = isRiftbound || locked != nil ? [] : GameSections.decks(decks, profile: profile).map { OwnDeck(deck: $0, missing: missing[$0.id] ?? 0) }
        saysNoEvents = hasEvents && events.isEmpty
        self.locked = isRiftbound ? nil : locked
        asksForMe = name == nil && me.playerID == nil

        var line: [Fact] = []
        if let record {
            line = [Fact(number: record.text, after: "record"), Fact(played.count, "event", "events")]
            if let best {
                line.append(Fact(before: "best", number: EventStats.placeText(place: best.place, players: nil),
                                 after: best.players.map { "of \($0)" }))
            }
        } else if !isRiftbound {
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

    /// "**1–3–0** record  first **1–0–0**  second **0–3–0**".
    static func line(_ matchup: Matchup) -> [Fact] {
        [Fact(number: matchup.record.text, after: "record"), Fact(before: "first", number: matchup.first.text),
         Fact(before: "second", number: matchup.second.text)]
    }

    /// Under the heading "Player ID" a row says "ID"; in a form that label stands alone.
    static func idLabel(game: String, inForm: Bool) -> String { game == "riftbound" ? "Riot ID" : inForm ? "Player ID" : "ID" }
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
    @Environment(AppModel.self) private var model
    @State private var product: ProductRecord?

    var body: some View {
        let picture = model.library.me(game: game).picture
        AvatarPicture(product: product.flatMap { $0.productID == picture && $0.gameID == game ? $0 : nil }, size: size)
            .productRead(picture, game: game, into: $product)
    }
}

struct AvatarPicture: View {
    let product: ProductRecord?
    let size: CGFloat

    var body: some View {
        ZStack {
            Theme.raised
            if let product {
                // Wider than round: no art is as high as wide, and under it stands the card's text.
                CoverPicture(product: product, band: CGSize(width: size * 1.4, height: size))
            } else {
                Image(systemName: "person")
                    .font(.system(size: size * 0.42))
                    .foregroundStyle(Theme.text)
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

// MARK: Rows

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
                if let domains = matchup.legend?.domains, !domains.isEmpty { CardMarksView(marks: domains.map { .domain($0) }) }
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
                        if let domains, !domains.isEmpty { CardMarksView(marks: domains.map { .domain($0) }) }
                        if let product { CoverPicture(product: product, band: CGSize(width: side * 1.4, height: side)) }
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
        .profileRow()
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
    func profileRow() -> some View {
        font(Theme.panelFont)
            .monospacedDigit()
            .multilineTextAlignment(.leading)
            .padding(.vertical, 2)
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

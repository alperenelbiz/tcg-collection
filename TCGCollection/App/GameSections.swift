import Foundation

/// Which sections of a game the app shows, from the game's roles (G7–G9). Pure.
/// - The player role: everything about decks (the sidebar's Decks section, a deck screen, the card page's "Decks" block,
///   "Add to deck" and the sharing line, Wanted's decks' part, the Sold dialog's deck message, the sharing notice).
/// - The collector role: Sets (the sidebar's row, the Sets screen, the game's set-index scan).
/// Both may be off (G9): the game then has the Collection, Wanted (hand-added), For Sale and All cards. A role turned off
/// hides and stops; it never deletes: the decks and answers stay in the file and come back with the role.
nonisolated enum GameSections {
    /// G7: the game's deck sections are shown.
    static func showsDecks(_ profile: GameProfile) -> Bool { profile.player }

    /// G8: the game's Sets row and screen are shown, and its set index is made.
    static func showsSets(_ profile: GameProfile) -> Bool { profile.collector }

    /// Events are for the games that have them, and a player's.
    static func showsEvents(_ profile: GameProfile, game: String) -> Bool { Games.game(game)?.hasEvents == true && showsDecks(profile) }

    /// B2 (final fix): a deck sheet's write action may write to the game: it is followed and has the player role.
    static func decksWritable(_ profile: GameProfile, followed: Bool) -> Bool { followed && showsDecks(profile) }

    /// The screen to show when `asked` is wanted (stored, launched, or on screen): a deck screen without the player role,
    /// or of a deck that is gone (`deckExists` false), the iPhone's deck list without the player role, Events where the game
    /// has none (`showsEvents`), and Sets without the collector role open the Collection; any other screen is itself.
    static func screen(_ asked: Screen, profile: GameProfile, game: String, deckExists: (String) -> Bool) -> Screen {
        switch asked {
        case .deck(let id): showsDecks(profile) && deckExists(id) ? asked : .collection
        case .decks: showsDecks(profile) ? asked : .collection
        case .events: showsEvents(profile, game: game) ? asked : .collection
        case .sets: showsSets(profile) ? asked : .collection
        case .collection, .wanted, .forSale, .allCards, .profile: asked
        }
    }

    /// The screens of the Mac sidebar's rows, from the top; the profile's is not in the list.
    static func sidebar(_ profile: GameProfile, game: String, decks: [Deck]) -> [Screen] {
        [.collection, .wanted, .forSale] + (showsSets(profile) ? [.sets] : []) + (showsEvents(profile, game: game) ? [.events] : [])
            + self.decks(decks, profile: profile).map { .deck($0.id) } + [.allCards]
    }

    /// The row an arrow key goes to: none past either end; with no row selected, the end it comes from.
    static func row(_ step: Int, from selected: Screen?, in rows: [Screen]) -> Screen? {
        guard let selected, let index = rows.firstIndex(of: selected) else { return step > 0 ? rows.first : rows.last }
        return rows.indices.contains(index + step) ? rows[index + step] : nil
    }

    /// The decks every deck-derived number and view takes (G7): the game's decks with the player role, none without it.
    static func decks(_ decks: [Deck], profile: GameProfile) -> [Deck] {
        showsDecks(profile) ? decks : []
    }

    /// E8, the count the sidebar's watcher hands to `AppModel.pendingCountChanged`: nil while it is not known (the folder
    /// not read, no read of the active decks) and without the player role (G7: no sharing notice; the base of the role's
    /// time stays, so turning the role on again says nothing for cards that were pending before); 0 with no active deck.
    static func watchedPendingCount(loaded: Bool, profile: GameProfile, decks: [Deck], sharing: [String: Bool],
                                    read: DeckRead?) -> Int? {
        guard loaded, showsDecks(profile) else { return nil }
        return !decks.contains(where: \.active) ? 0 : DeckPage.pendingCount(decks: decks, sharing: sharing, read: read)
    }
}

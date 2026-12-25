import Foundation

/// A58: how the deck page lays out its cards: the gallery (cells with pictures) or the list (one row per card). One choice
/// for every deck, kept on this device only (a preference, `key`), never in the user folder. The first time the list. Only a
/// person's switch writes the preference, so a choice made before the rows came still holds.
nonisolated enum DeckViewMode: String, Sendable, CaseIterable {
    case gallery, list

    /// The preference's key.
    static let key = "deckViewMode"

    static let first = DeckViewMode.list

    var title: String { self == .list ? "List" : "Gallery" }

    /// The stored value; `first` for nil or a value this build does not know.
    init(stored: String?) {
        self = stored.flatMap(Self.init(rawValue:)) ?? Self.first
    }
}

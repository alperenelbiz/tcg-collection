import Testing
@testable import TCGCollection2

/// A58: the deck page's view (gallery or list), one device preference for every deck; the Mac's rows the first time.
struct DeckViewModeTests {
    @Test func anUnknownOrMissingValueIsTheMacsRows() {
        #expect(DeckViewMode(stored: nil) == .list)
        #expect(DeckViewMode(stored: "grid") == .list)
        #expect(DeckViewMode(stored: "") == .list)
        #expect(DeckViewMode(stored: "gallery") == .gallery)
        #expect(DeckViewMode(stored: "list") == .list)
        #expect(DeckViewMode.key == "deckViewMode")
        #expect(DeckViewMode.list.rawValue == "list")
    }
}

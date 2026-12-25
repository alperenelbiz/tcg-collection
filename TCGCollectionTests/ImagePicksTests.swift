import Testing
@testable import TCGCollection2

struct ImagePicksTests {
    private struct Item: Identifiable, Equatable { let id: Int }
    private let shown = [1, 2, 3, 4, 5]

    @Test func aPressPicksAndTakesAway() {
        var picks = ImagePicks<Int>()
        picks.toggle(2)
        picks.toggle(4)
        #expect(picks.ids == [2, 4])
        picks.toggle(2)
        #expect(picks.ids == [4])
    }

    @Test func shiftPicksARange() {
        var picks = ImagePicks([4])
        picks.extend(to: 2, shown: shown)
        #expect(picks.ids == [2, 3, 4])
        picks.extend(to: 5, shown: shown)
        #expect(picks.ids == [2, 3, 4, 5])
        // The card pressed last is hidden by a search: the new one alone.
        picks = ImagePicks([9])
        picks.extend(to: 3, shown: shown)
        #expect(picks.ids == [9, 3])
    }

    /// "Select All" takes the cards on show, and "Select None" leaves what a search hides.
    @Test func allOfTheCardsOnShow() {
        var picks = ImagePicks([9, 1])
        #expect(!picks.hasAll(shown) && !picks.hasAll([]))
        picks.toggleAll(shown)
        #expect(picks.ids == [1, 2, 3, 4, 5, 9])
        #expect(picks.hasAll(shown))
        picks.toggleAll(shown)
        #expect(picks.ids == [9])
    }

    @Test func aCardThatLeftTheListIsNotExported() {
        let picks = ImagePicks([5, 2, 9])
        #expect(picks.picked(in: shown.map(Item.init)).map(\.id) == [2, 5])
    }
}

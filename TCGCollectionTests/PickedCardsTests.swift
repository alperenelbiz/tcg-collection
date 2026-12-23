import Testing
@testable import TCGCollection2

struct PickedCardsTests {
    private let shown = [1, 2, 3, 4, 5]

    @Test func cmdClickAddsAndRemoves() {
        var picks = PickedCards<Int>()
        // With nothing selected it is a click.
        #expect(picks.toggle(2, selected: nil, shown: shown) == 2); #expect(picks.isEmpty)
        #expect(picks.toggle(4, selected: 2, shown: shown) == 4); #expect(picks.ids == [2, 4])
        #expect(picks.toggle(5, selected: 4, shown: shown) == 5); #expect(picks.ids == [2, 4, 5])
        // Another card than the lead goes: the lead stays.
        #expect(picks.toggle(2, selected: 5, shown: shown) == 5); #expect(picks.ids == [4, 5])
        // The lead goes: one card is left, and that is a single selection.
        #expect(picks.toggle(5, selected: 5, shown: shown) == 4); #expect(picks.isEmpty)
        #expect(picks.toggle(4, selected: 4, shown: shown) == nil); #expect(picks.isEmpty)
    }

    @Test func shiftClickTakesTheRangeInTheShownOrder() {
        var picks = PickedCards<Int>()
        #expect(picks.extend(to: 4, selected: nil, shown: shown) == 4); #expect(picks.isEmpty)
        #expect(picks.extend(to: 2, selected: 4, shown: shown) == 2); #expect(picks.ids == [2, 3, 4])
        // From the same start, to the other side of it.
        #expect(picks.extend(to: 5, selected: 2, shown: shown) == 5); #expect(picks.ids == [4, 5])
        #expect(picks.extend(to: 4, selected: 5, shown: shown) == 4); #expect(picks.isEmpty)
        #expect(picks.extend(to: 1, selected: 3, shown: [3, 9, 1, 2]) == 1); #expect(picks.ids == [3, 9, 1])
    }

    @Test func aRangeStartsAtTheCardCmdClickedLast() {
        var picks = PickedCards<Int>()
        _ = picks.toggle(2, selected: 5, shown: shown)
        #expect(picks.extend(to: 3, selected: 2, shown: shown) == 3); #expect(picks.ids == [2, 3])
    }

    @Test func aHiddenCardStaysPicked() {
        var picks = PickedCards<Int>()
        _ = picks.toggle(4, selected: 2, shown: shown)
        // A filter hides 2.
        #expect(picks.toggle(5, selected: 4, shown: [4, 5]) == 5); #expect(picks.ids == [2, 4, 5])
        // No picked card in sight: afresh.
        #expect(picks.toggle(1, selected: 5, shown: [1, 3]) == 1); #expect(picks.isEmpty)
        // A single selected card that is hidden is not taken along either.
        #expect(picks.toggle(1, selected: 5, shown: [1, 3]) == 1); #expect(picks.isEmpty)
        // A range starts at a card in sight only.
        #expect(picks.extend(to: 3, selected: 5, shown: [1, 3]) == 3); #expect(picks.isEmpty)
    }

    @Test func theTablesOwnSelection() {
        var picks = PickedCards<Int>()
        #expect(picks.replace(with: [3], selected: nil, shown: shown, keepsHidden: false) == 3); #expect(picks.isEmpty)
        #expect(picks.replace(with: [3, 4, 5], selected: 3, shown: shown, keepsHidden: false) == 5); #expect(picks.ids == [3, 4, 5])
        #expect(picks.replace(with: [3, 5], selected: 5, shown: shown, keepsHidden: true) == 5); #expect(picks.ids == [3, 5])
        // 3 is hidden: Cmd keeps it, a click does not.
        var cmd = picks
        #expect(cmd.replace(with: [4, 5], selected: 5, shown: [4, 5], keepsHidden: true) == 4); #expect(cmd.ids == [3, 4, 5])
        #expect(picks.replace(with: [4], selected: 5, shown: [4, 5], keepsHidden: false) == 4); #expect(picks.isEmpty)
        #expect(picks.replace(with: [], selected: 4, shown: shown, keepsHidden: false) == nil); #expect(picks.isEmpty)
    }
}

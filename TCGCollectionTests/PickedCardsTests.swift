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

    /// The lead is always in sight: `+` never changes a card nobody sees.
    @Test func takingAwayTheLastCardInSight() {
        for lead in [1, 5] {
            var picks = PickedCards<Int>()
            _ = picks.toggle(5, selected: 1, shown: shown)
            #expect(picks.toggle(1, selected: lead, shown: [1, 2]) == nil); #expect(picks.isEmpty)
            _ = picks.toggle(5, selected: 1, shown: shown)
            #expect(picks.replace(with: [], selected: lead, shown: [1, 2], keepsHidden: true) == nil); #expect(picks.isEmpty)
        }
        // The lead 5 is hidden, 2 goes: 1 leads.
        var picks = PickedCards<Int>()
        _ = picks.toggle(2, selected: 1, shown: shown); _ = picks.toggle(5, selected: 2, shown: shown)
        #expect(picks.toggle(2, selected: 5, shown: [1, 2, 3]) == 1); #expect(picks.ids == [1, 5])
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

/// The Collection's state with several cards: what a filter hides, what is pending, what is gone.
@MainActor struct CollectionPicksTests {
    private func entry(_ id: Int, known: Bool = true) -> CollectionEntry {
        CollectionEntry(row: CollectionRow(productID: id, finish: "Normal", count: 1, condition: "", name: "Card \(id)"),
                        product: known ? product(id: id, name: "Card \(id)") : nil, setName: "", price: nil, copiesOfCard: 1)
    }

    private func content(_ entries: [CollectionEntry]) -> CollectionContent {
        CollectionContent(entries: entries, joined: true, settled: false, note: nil)
    }

    private func keys(_ ids: Int...) -> Set<PrintingKey> { Set(ids.map { PrintingKey(productID: $0, finish: "Normal") }) }

    @Test func onlyWhatIsShownCounts() {
        let state = CollectionScreenState(gameID: "riftbound"), all = (1...4).map { entry($0) }, listed = content(all)
        state.pick(.only, all[0].id, shown: all, listed: listed)
        state.pick(.toggle, all[0].id, shown: all, listed: listed)
        #expect(state.selectedKey == all[0].id && state.picked(in: all) == nil)
        state.pick(.range, all[2].id, shown: all, listed: listed)
        #expect(state.picked(in: all)?.map(\.row.productID) == [1, 2, 3])
        #expect(state.picked(in: Array(all[1...]))?.map(\.row.productID) == [2, 3])
        #expect(state.selection(in: Array(all[2...]))?.entries.map(\.row.productID) == [3])
        #expect(state.menuCards(all[3], picked: state.picked(in: all)).entries.map(\.row.productID) == [4])
        #expect(state.menuCards(all[1], picked: state.picked(in: all)).entries.count == 3)
        // Another single card ends it.
        state.selected = listed.selection(of: all[3], game: "riftbound")
        #expect(state.picks.isEmpty)
    }

    @Test func aPendingRowIsNotSelected() {
        let state = CollectionScreenState(gameID: "riftbound"), all = [entry(1), entry(2, known: false), entry(3)], listed = content(all)
        state.tableSelected(keys(1), rows: all, listed: listed, keepsHidden: false)
        state.tableSelected(keys(2), rows: all, listed: listed, keepsHidden: false)
        #expect(state.selectedKey == all[0].id, "a click on a pending row took the selection away")
        state.tableSelected(keys(1, 2, 3), rows: all, listed: listed, keepsHidden: false)
        #expect(state.picks.ids == keys(1, 3))
        // One of them gone, by a filter or its last copy: the table's own drop, not a person's choice.
        state.tableSelected(keys(3), rows: [all[1], all[2]], listed: listed, keepsHidden: false)
        #expect(state.picks.ids == keys(1, 3))
        // The table drops rows that are gone; a click beside the rows is a person's.
        state.tableSelected([], rows: [all[1]], listed: listed, keepsHidden: false)
        #expect(state.picks.ids == keys(1, 3))
        state.tableSelected([], rows: all, listed: listed, keepsHidden: false)
        #expect(state.picks.isEmpty && state.selected == nil)
    }
}

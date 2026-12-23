import Testing
@testable import TCGCollection2

struct KeptOrderTests {
    @Test func aChangedCountMovesNothing() {
        #expect(KeptOrder.ids(fresh: [3, 1, 2], previous: [1, 2, 3]) == [1, 2, 3])
        #expect(KeptOrder.ids(fresh: [2, 1], previous: []) == [2, 1])
    }

    @Test func aRemovedCardLeaves() {
        #expect(KeptOrder.ids(fresh: [3, 1], previous: [1, 2, 3]) == [1, 3])
        #expect(KeptOrder.ids(fresh: [Int](), previous: [1]) == [])
    }

    @Test func aNewCardGoesBeforeTheOneItIsSortedBefore() {
        #expect(KeptOrder.ids(fresh: [4, 1, 2], previous: [1, 2]) == [4, 1, 2])
        #expect(KeptOrder.ids(fresh: [1, 2, 4], previous: [1, 2]) == [1, 2, 4])
        #expect(KeptOrder.ids(fresh: [5, 4, 2, 1], previous: [1, 2]) == [1, 5, 4, 2])
    }

    private struct Item: Identifiable, Equatable {
        let id: Int
        var count = 0
    }

    @Test @MainActor func theOrderHoldsUntilItsKeyChanges() {
        let keeper = OrderKeeper<Int>()
        #expect(keeper.ordered([Item(id: 1), Item(id: 2)], for: "copies").map(\.id) == [1, 2])
        // The items are the fresh ones, in the kept order.
        #expect(keeper.ordered([Item(id: 2, count: 5), Item(id: 1)], for: "copies") == [Item(id: 1), Item(id: 2, count: 5)])
        #expect(keeper.ordered([Item(id: 2, count: 5), Item(id: 1)], for: "name").map(\.id) == [2, 1])
        // Gone and back: it stands where the sort puts it among the others.
        #expect(keeper.ordered([Item(id: 1)], for: "name").map(\.id) == [1])
        #expect(keeper.ordered([Item(id: 2), Item(id: 1)], for: "name").map(\.id) == [2, 1])
    }
}

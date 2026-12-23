/// A list holds still while its counts change: with Sort by Copies, a card whose count went up would jump away from under
/// the pointer.
nonisolated enum KeptOrder {
    /// `fresh` in the order of `previous`. An id `previous` lacks goes before the next fresh id that it has, else last.
    /// Linear: a collection may hold thousands of rows.
    static func ids<ID: Hashable>(fresh: [ID], previous: [ID]) -> [ID] {
        let known = Set(previous), present = Set(fresh)
        var before: [ID: [ID]] = [:], waiting: [ID] = []
        for id in fresh {
            if known.contains(id) {
                if !waiting.isEmpty { before[id] = waiting }
                waiting = []
            } else {
                waiting.append(id)
            }
        }
        var ordered: [ID] = []
        ordered.reserveCapacity(fresh.count)
        for id in previous where present.contains(id) {
            if let new = before[id] { ordered += new }
            ordered.append(id)
        }
        return ordered + waiting
    }
}

/// The order a list keeps (`KeptOrder`) and what it was sorted for. Not observed: a view asks for it while its body runs.
final class OrderKeeper<ID: Hashable> {
    private var key: AnyHashable?
    private var ids: [ID] = []

    /// `items` in the order shown last while `key` stays, else as they come. The key holds what a person sorts and searches
    /// by, and what the catalog and the prices gave; a change of a count is not in it.
    func ordered<Item: Identifiable>(_ items: [Item], for key: AnyHashable) -> [Item] where Item.ID == ID {
        let fresh = items.map(\.id)
        let kept = key == self.key ? KeptOrder.ids(fresh: fresh, previous: ids) : fresh
        self.key = key
        ids = kept
        guard kept != fresh else { return items }
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return kept.compactMap { byID[$0] }
    }
}

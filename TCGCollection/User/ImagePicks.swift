/// The cards picked for "Export Image…" in a list. A card that a search hides stays picked. Pure.
nonisolated struct ImagePicks<ID: Hashable & Sendable>: Equatable, Sendable {
    private(set) var ids: Set<ID> = []
    /// Where a Shift range starts: the card pressed last.
    private var anchor: ID?

    init(_ first: [ID] = []) {
        ids = Set(first)
        anchor = first.last
    }

    mutating func toggle(_ id: ID) {
        if ids.remove(id) == nil { ids.insert(id) }
        anchor = id
    }

    /// Picks every card from the one pressed last to `id`; with none pressed yet, or that one hidden, `id` alone.
    mutating func extend(to id: ID, shown: [ID]) {
        if let anchor, let from = shown.firstIndex(of: anchor), let to = shown.firstIndex(of: id) {
            ids.formUnion(shown[min(from, to)...max(from, to)])
        } else {
            ids.insert(id)
        }
        anchor = id
    }

    func hasAll(_ shown: [ID]) -> Bool { !shown.isEmpty && ids.isSuperset(of: shown) }

    /// "Select All" and, with all of them picked, "Select None": of the cards on show.
    mutating func toggleAll(_ shown: [ID]) {
        if hasAll(shown) { ids.subtract(shown) } else { ids.formUnion(shown) }
    }

    /// The picked ones among `all`, in its order: a card that left the list is not exported.
    func picked<Item: Identifiable>(in all: [Item]) -> [Item] where Item.ID == ID { all.filter { ids.contains($0.id) } }
}

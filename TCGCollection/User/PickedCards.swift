/// Several cards selected in one list, beside the single `CardSelection`, which stays the card touched last (the lead).
/// A card that a filter hides stays picked; who acts on the picked cards takes those that are shown.
nonisolated struct PickedCards<ID: Hashable & Sendable>: Equatable, Sendable {
    /// Two or more, or none: one card is the single selection's.
    private(set) var ids: Set<ID> = []
    /// Where a Shift range starts while several are picked; with a single card it starts at that card.
    private var anchor: ID?

    var isEmpty: Bool { ids.isEmpty }

    /// A Cmd-click on `id`: adds the card or takes it away. `selected` is the single selection, `shown` the cards of the
    /// list in their order. Returns the new lead, always a card in sight; nil when none is left there, and then nothing
    /// stays picked. With no picked card in sight it starts afresh.
    mutating func toggle(_ id: ID, selected: ID?, shown: [ID]) -> ID? {
        var now = ids.isEmpty ? Set([selected].compactMap { $0 }) : ids
        if !shown.contains(where: now.contains) { now = [] }
        let isNew = now.insert(id).inserted
        if !isNew { now.remove(id) }
        guard let lead = isNew ? id : Self.lead(of: now, selected: selected, shown: shown) else {
            keep([], from: nil)
            return nil
        }
        keep(now, from: id)
        return lead
    }

    /// A Shift-click or a Shift-arrow to `id`: every card from the anchor to it. Returns the new lead, `id`.
    mutating func extend(to id: ID, selected: ID?, shown: [ID]) -> ID {
        let start = ids.isEmpty ? selected : anchor
        guard let start, let from = shown.firstIndex(of: start), let to = shown.firstIndex(of: id) else {
            keep([], from: id)
            return id
        }
        keep(Set(shown[min(from, to)...max(from, to)]), from: start)
        return id
    }

    /// The table made its own selection of the shown cards. `keepsHidden`: the click added or took away one card (Cmd), so
    /// the picked cards that a filter hides stay. Returns the new lead.
    mutating func replace(with new: Set<ID>, selected: ID?, shown: [ID], keepsHidden: Bool) -> ID? {
        let old = ids.isEmpty ? Set([selected].compactMap { $0 }) : ids
        let inSight = Set(shown)
        let added = new.subtracting(old)
        let hidden = keepsHidden && !old.isDisjoint(with: inSight) ? ids.subtracting(inSight) : []
        guard let lead = shown.last(where: added.contains) ?? Self.lead(of: new, selected: selected, shown: shown) else {
            keep([], from: nil)
            return nil
        }
        keep(new.union(hidden), from: lead)
        return lead
    }

    /// The card that leads the picked ones in sight: the one that did, else the first.
    static func lead(of picked: Set<ID>, selected: ID?, shown: [ID]) -> ID? {
        if let selected, picked.contains(selected), shown.contains(selected) { return selected }
        return shown.first(where: picked.contains)
    }

    private mutating func keep(_ now: Set<ID>, from start: ID?) {
        ids = now.count > 1 ? now : []
        anchor = ids.isEmpty ? nil : start
    }
}

import SwiftUI

/// Several selected cards in the Collection (the Mac). Every change sets `selected` first: a new one ends the old picks.
extension CollectionScreenState {
    var selectedKey: PrintingKey? {
        selected.flatMap { card in card.productID.map { PrintingKey(productID: $0, finish: card.finish ?? "") } }
    }

    /// The picked cards the list shows, in its order: what the panel counts and the actions change. Nil with fewer than two
    /// cards picked; it may have one or none, when a filter hides the others or they are gone.
    func picked(in shown: [CollectionEntry]) -> [CollectionEntry]? {
        picks.isEmpty ? nil : shown.filter { picks.ids.contains($0.id) }
    }

    /// What the Cards menu acts on.
    func selection(in shown: [CollectionEntry]) -> SelectedCards? {
        let entries = picked(in: shown) ?? shown.filter { $0.id == selectedKey }
        return entries.isEmpty ? nil : SelectedCards(gameID: gameID, entries: entries)
    }

    func pick(_ pick: CardPick, _ id: PrintingKey, shown: [CollectionEntry], listed: CollectionContent) {
        var now = picks
        let ids = selectable(shown, listed)
        switch pick {
        case .only: picks = PickedCards()
        case .toggle: choose(now.toggle(id, selected: selectedKey, shown: ids), now, listed)
        case .range: choose(now.extend(to: id, selected: selectedKey, shown: ids), now, listed)
        }
    }

    /// The table changed its selection.
    func tableSelected(_ new: Set<PrintingKey>, rows: [CollectionEntry], listed: CollectionContent, keepsHidden: Bool) {
        let ids = selectable(rows, listed)
        // Not a person's choice: the table drops the rows that are gone (a filter, `-` on a last copy) from its selection.
        // The screen keeps those cards, as the gallery does.
        let old = picks.isEmpty ? Set([selectedKey].compactMap { $0 }) : picks.ids, inSight = old.intersection(rows.map(\.id))
        if inSight != old, new == inSight { return }
        let chosen = new.intersection(ids)
        if chosen.isEmpty, !new.isEmpty { return }
        var now = picks
        choose(now.replace(with: chosen, selected: selectedKey, shown: ids, keepsHidden: keepsHidden), now, listed)
    }

    /// A pending card cannot be selected.
    private func selectable(_ entries: [CollectionEntry], _ listed: CollectionContent) -> [PrintingKey] {
        entries.filter { listed.link(for: $0) != .none }.map(\.id)
    }

    private func choose(_ lead: PrintingKey?, _ now: PickedCards<PrintingKey>, _ listed: CollectionContent) {
        if lead != selectedKey {
            selected = lead.flatMap { key in listed.entries.first { $0.id == key } }.flatMap { listed.selection(of: $0, game: gameID) }
        }
        picks = now
    }
}

#if os(macOS)
extension CollectionScreenState {
    /// What a card's context menu acts on: all selected cards when it is one of them, else that card.
    /// `picked`: `picked(in:)`.
    func menuCards(_ entry: CollectionEntry, picked: [CollectionEntry]?) -> SelectedCards {
        SelectedCards(gameID: gameID, entries: picks.ids.contains(entry.id) ? picked ?? [entry] : [entry])
    }

    /// `+` and `-` while several cards are picked. False when they are not.
    func changeAll(by delta: Int, picked: [CollectionEntry]?, model: AppModel) -> Bool {
        guard let picked else { return false }
        if model.library.canChange(game: gameID) { model.change(delta > 0 ? .addOne : .removeOne, picked, game: gameID) }
        return true
    }
}
#endif

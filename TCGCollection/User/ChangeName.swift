import Foundation

/// The one count a change moved: what lets two clicks on one control make one undo step.
nonisolated enum ChangeSubject: Hashable, Sendable {
    case owned(PrintingKey)
    case forSale(PrintingKey)
    case wanted(String)
    case deckCard(deck: String, card: DeckCardKey)
}

/// What a change did, read from the game's file before and after it, so that no caller has to say.
/// Runs on the main actor at every change, on collections of thousands of rows: a list is compared with `==` first and
/// only a list that differs is looked into.
nonisolated struct ChangeName: Equatable, Sendable {
    /// Follows "Undo " and "Redo " in the menu.
    let menu: String
    /// The message once the change is made.
    let done: String
    /// Only a change of one count has one.
    let subject: ChangeSubject?

    init(menu: String, done: String, subject: ChangeSubject? = nil) {
        self.menu = menu
        self.done = done
        self.subject = subject
    }

    static func imported(cards: Int) -> ChangeName {
        let cards = counted(cards, "")
        return ChangeName(menu: "Import of \(cards.menu)", done: "Imported \(cards.done)")
    }

    static func added(cards: Int) -> ChangeName {
        let cards = counted(cards, "")
        return ChangeName(menu: "Add \(cards.menu)", done: "\(cards.done) added")
    }

    /// The order of the checks matters: a sale also lowers the owned and for-sale counts, and a lowered owned count may
    /// lower the for-sale one with it (C8), so the cause is looked for before what follows from it. A deck's change also
    /// changes its copies in the upcoming events.
    static func of(before: GameUserFile, after: GameUserFile) -> ChangeName {
        if after.sold.count == before.sold.count + 1, let sale = after.sold.last {
            let cards = counted(sale.count, sale.name)
            return ChangeName(menu: "Sell \(cards.menu)", done: "Sold \(cards.done)")
        }
        if before.decks != after.decks { return decks(before.decks, after.decks) }
        if before.events != after.events { return events(before.events, after.events) }
        if before.collection != after.collection, let name = collection(before.collection, after.collection) {
            return name
        }
        if before.forSale != after.forSale, let name = forSale(before.forSale, after.forSale) { return name }
        if before.wanted != after.wanted, let name = wanted(before.wanted, after.wanted) { return name }
        if before.sharing != after.sharing { return ChangeName(menu: "Change Sharing", done: "Changed sharing") }
        if before.me != after.me { return ChangeName(menu: "Change Profile", done: "Changed profile") }
        return ChangeName(menu: "Change", done: "Changed")
    }

    // MARK: Lists

    private static func decks(_ before: [Deck], _ after: [Deck]) -> ChangeName {
        let several = ChangeName(menu: "Change Decks", done: "Changed decks")
        if after.count == before.count + 1,
           let i = after.indices.first(where: { i in !before.contains { $0.id == after[i].id } }) {
            var rest = after
            let added = rest.remove(at: i)
            guard rest == before else { return several }
            return ChangeName(menu: "Add Deck \(added.name)", done: "Added deck \(added.name)")
        }
        if before.count == after.count + 1,
           let i = before.indices.first(where: { i in !after.contains { $0.id == before[i].id } }) {
            var rest = before
            let removed = rest.remove(at: i)
            guard rest == after else { return several }
            return ChangeName(menu: "Delete Deck \(removed.name)", done: "Deleted deck \(removed.name)")
        }
        guard before.map(\.id) == after.map(\.id) else { return several }
        let changed = zip(before, after).filter { $0 != $1 }
        guard changed.count == 1, let (old, new) = changed.first else { return several }
        return deck(old, new)
    }

    /// One deck that is not the same as before.
    private static func deck(_ old: Deck, _ new: Deck) -> ChangeName {
        var renamed = old
        renamed.name = new.name
        if renamed == new { return ChangeName(menu: "Rename Deck", done: "Renamed deck to \(new.name)") }

        let other = ChangeName(menu: "Change Deck \(new.name)", done: "Changed deck \(new.name)")
        guard old.name == new.name, old.format == new.format, old.active == new.active else { return other }
        let changes = countChanges(old.cards, new.cards, key: \.key, count: \.count, name: \.name)
        guard changes.count == 1, let change = changes.first else { return other }
        // A line that stays differs in its count at most: a printing set with it is more than a count.
        let earlier = Dictionary(old.cards.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        let onlyCounts = new.cards.allSatisfy { card in
            guard var line = earlier[card.key] else { return true }
            line.count = card.count
            return line == card
        }
        guard onlyCounts else { return other }
        let cards = change.counted
        let subject = ChangeSubject.deckCard(deck: new.id, card: change.key)
        return change.isMore
            ? ChangeName(menu: "Add \(cards.menu) to \(new.name)", done: "Added \(cards.done) to \(new.name)",
                         subject: subject)
            : ChangeName(menu: "Remove \(cards.menu) from \(new.name)", done: "Removed \(cards.done) from \(new.name)",
                         subject: subject)
    }

    private static func events(_ before: [GameEvent], _ after: [GameEvent]) -> ChangeName {
        let several = ChangeName(menu: "Change Events", done: "Changed events")
        if let (_, added) = extra(in: after, over: before) {
            return ChangeName(menu: "Add \(added.name)", done: "Added \(added.name)")
        }
        if let (_, removed) = extra(in: before, over: after) {
            return ChangeName(menu: "Delete \(removed.name)", done: "Deleted \(removed.name)")
        }
        guard before.map(\.id) == after.map(\.id) else { return several }
        let changed = zip(before, after).filter { $0 != $1 }
        guard changed.count == 1, let (old, new) = changed.first else { return several }
        return event(old, new)
    }

    /// One event that is not the same as before.
    private static func event(_ old: GameEvent, _ new: GameEvent) -> ChangeName {
        let other = ChangeName(menu: "Change \(new.name)", done: "Changed \(new.name)")
        var onlyRounds = old
        onlyRounds.rounds = new.rounds
        guard onlyRounds == new else { return other }
        if let (i, _) = extra(in: old.rounds, over: new.rounds) {
            return ChangeName(menu: "Delete Round \(i + 1) of \(new.name)", done: "Deleted round \(i + 1) of \(new.name)")
        }
        var saved = extra(in: new.rounds, over: old.rounds)?.index
        if saved == nil, old.rounds.map(\.id) == new.rounds.map(\.id) {
            let changed = new.rounds.indices.filter { old.rounds[$0] != new.rounds[$0] }
            if changed.count == 1 { saved = changed[0] }
        }
        guard let saved else { return other }
        return ChangeName(menu: "Round \(saved + 1) of \(new.name)", done: "Saved round \(saved + 1) of \(new.name)")
    }

    /// The one entry `longer` has and `shorter` does not, when the others are equal and in the same order.
    private static func extra<Entry: Identifiable & Equatable>(in longer: [Entry], over shorter: [Entry])
        -> (index: Int, entry: Entry)? {
        guard longer.count == shorter.count + 1,
              let i = longer.indices.first(where: { i in !shorter.contains { $0.id == longer[i].id } }) else { return nil }
        var rest = longer
        let entry = rest.remove(at: i)
        return rest == shorter ? (i, entry) : nil
    }

    /// Nil when no owned count differs.
    private static func collection(_ before: [CollectionRow], _ after: [CollectionRow]) -> ChangeName? {
        let changes = countChanges(before, after, key: \.key, count: \.count, name: \.name)
        guard let change = changes.first else { return nil }
        if changes.count > 1 {
            return ChangeName(menu: "Change \(changes.count) Cards", done: "Changed \(changes.count) cards")
        }
        let cards = change.counted, verbs = change.isMore ? ("Add", "Added") : ("Remove", "Removed")
        return ChangeName(menu: "\(verbs.0) \(cards.menu)", done: "\(verbs.1) \(cards.done)",
                          subject: .owned(change.key))
    }

    /// Nil unless exactly one for-sale count differs.
    private static func forSale(_ before: [SaleEntry], _ after: [SaleEntry]) -> ChangeName? {
        let changes = countChanges(before, after, key: \.key, count: \.count, name: \.name)
        guard changes.count == 1, let change = changes.first else { return nil }
        let cards = change.counted, subject = ChangeSubject.forSale(change.key)
        return change.isMore
            ? ChangeName(menu: "Mark \(cards.menu) for Sale", done: "Marked \(cards.done) for sale", subject: subject)
            : ChangeName(menu: "Take \(cards.menu) off Sale", done: "Took \(cards.done) off sale", subject: subject)
    }

    /// One wanted count, or a pin when no count differs; nil otherwise.
    private static func wanted(_ before: [WantedEntry], _ after: [WantedEntry]) -> ChangeName? {
        let changes = countChanges(before, after, key: \.cardKey, count: \.count, name: \.name)
        if changes.isEmpty {
            func pins(_ entries: [WantedEntry]) -> [String: PrintingKey?] {
                Dictionary(entries.map { ($0.cardKey, $0.pin) }, uniquingKeysWith: { first, _ in first })
            }
            guard pins(before) != pins(after) else { return nil }
            return ChangeName(menu: "Change Printing", done: "Changed the wanted printing")
        }
        guard changes.count == 1, let change = changes.first else { return nil }
        let cards = change.counted, subject = ChangeSubject.wanted(change.key)
        return change.isMore
            ? ChangeName(menu: "Add \(cards.menu) to Wanted", done: "Added \(cards.done) to Wanted", subject: subject)
            : ChangeName(menu: "Remove \(cards.menu) from Wanted", done: "Removed \(cards.done) from Wanted",
                         subject: subject)
    }

    // MARK: Counts

    /// An entry whose count differs; a list without the entry counts 0.
    private struct CountChange<Key> {
        let key: Key
        let from: Int
        let to: Int
        let name: String

        var isMore: Bool { to > from }
        var counted: (menu: String, done: String) { ChangeName.counted(abs(to - from), name) }
    }

    /// The name is the entry's after the change, or the one before it when the entry is gone or has none.
    private static func countChanges<Entry, Key: Hashable>(
        _ before: [Entry], _ after: [Entry], key: (Entry) -> Key, count: (Entry) -> Int, name: (Entry) -> String)
        -> [CountChange<Key>] {
        var earlier = Dictionary(before.map { (key($0), $0) }, uniquingKeysWith: { first, _ in first })
        var changes: [CountChange<Key>] = []
        for entry in after {
            let old = earlier.removeValue(forKey: key(entry))
            let from = old.map(count) ?? 0
            guard from != count(entry) else { continue }
            let saved = name(entry)
            changes.append(CountChange(key: key(entry), from: from, to: count(entry),
                                       name: saved.isEmpty ? old.map(name) ?? "" : saved))
        }
        for (key, entry) in earlier where count(entry) != 0 {
            changes.append(CountChange(key: key, from: count(entry), to: 0, name: name(entry)))
        }
        return changes
    }

    /// "Anger" or "3 Anger"; an entry without a saved name is "1 Card" in the menu and "1 card" in the message.
    private static func counted(_ count: Int, _ name: String) -> (menu: String, done: String) {
        if name.isEmpty {
            let s = count == 1 ? "" : "s"
            return ("\(count) Card\(s)", "\(count) card\(s)")
        }
        let named = count == 1 ? name : "\(count) \(name)"
        return (named, named)
    }
}

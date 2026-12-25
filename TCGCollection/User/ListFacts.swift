import Foundation

/// One fact in a list's header: a number and its word ("906 printings"). Without a number it is a word alone ("found",
/// "Complete"), without a word an amount ("$41.50").
nonisolated struct ListFact: Equatable, Sendable {
    let number: String
    let word: String
    /// What a set still misses; `cost` is the price of it.
    var isMissing = false
    var cost: String?
    /// For the tooltip only: "2 without a price".
    var note: String?
}

/// What a list's header says of the cards on show. `found`: a search or a filter chose them. An empty list has no facts:
/// its page has a sentence. Pure.
nonisolated enum ListFacts {
    static func collection(_ shown: [CollectionEntry], found: Bool) -> [ListFact] {
        guard !shown.isEmpty else { return [] }
        return [fact(shown.reduce(0) { $0 + $1.row.count }, "card", "cards"), fact(shown.count, "printing", "printings")]
            + foundFact(found)
    }

    static func sale(_ shown: [CollectionEntry], found: Bool) -> [ListFact] {
        priced(shown.map { ($0.row.count, $0.price) }, found: found)
    }

    static func wanted(_ shown: [WantedCard], found: Bool) -> [ListFact] {
        priced(shown.map { ($0.total, $0.price) }, found: found)
    }

    static func sets(_ count: Int, found: Bool) -> [ListFact] {
        count == 0 ? [] : [fact(count, "set", "sets")] + foundFact(found)
    }

    static func set(_ numbers: SetNumbers) -> [ListFact] {
        guard numbers.total > 0 else { return [] }
        let owned = ListFact(number: grouped(numbers.owned), word: "owned")
        guard !numbers.isComplete else { return [owned, ListFact(number: "", word: "Complete")] }
        return [owned, ListFact(number: grouped(numbers.missing), word: "missing", isMissing: true,
                                cost: CollectionList.priceTail(sum: numbers.missingSum, unpriced: 0),
                                note: without(numbers.missingUnpriced))]
    }

    static func catalog(_ count: Int, hasMore: Bool, found: Bool) -> [ListFact] {
        guard count > 0 else { return [] }
        return [hasMore ? ListFact(number: grouped(count) + "+", word: "cards") : fact(count, "card", "cards")] + foundFact(found)
    }

    /// The facts in one line, without the notes: "187 owned · 225 missing $1,240.50".
    static func text(_ facts: [ListFact]) -> String {
        facts.map { [$0.number, $0.word, $0.cost ?? ""].filter { !$0.isEmpty }.joined(separator: " ") }.joined(separator: " · ")
    }

    /// The copies and what they cost together; the note stands on the price, or on the count when nothing has one.
    private static func priced(_ cards: [(copies: Int, price: ShownPrice?)], found: Bool) -> [ListFact] {
        guard !cards.isEmpty else { return [] }
        let amounts = cards.compactMap { card in card.price.map { $0.amount * Double(card.copies) } }
        let note = without(cards.count - amounts.count)
        var count = fact(cards.reduce(0) { $0 + $1.copies }, "card", "cards")
        guard !amounts.isEmpty, let sum = CollectionList.priceTail(sum: amounts.reduce(0, +), unpriced: 0) else {
            count.note = note
            return [count] + foundFact(found)
        }
        return [count, ListFact(number: sum, word: "", note: note)] + foundFact(found)
    }

    private static func fact(_ count: Int, _ one: String, _ many: String) -> ListFact {
        ListFact(number: grouped(count), word: count == 1 ? one : many)
    }

    private static func foundFact(_ found: Bool) -> [ListFact] { found ? [ListFact(number: "", word: "found")] : [] }

    private static func without(_ unpriced: Int) -> String? { CollectionList.priceTail(sum: nil, unpriced: unpriced) }

    static func grouped(_ number: Int) -> String { number.formatted(.number.locale(Locale(identifier: "en_US"))) }
}

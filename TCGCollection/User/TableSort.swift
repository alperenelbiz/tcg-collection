import Foundation

/// How the Mac's Collection table is sorted: a column, upwards or downwards.
nonisolated struct TableSort: Hashable, Sendable {
    enum Column: Hashable, Sendable, CaseIterable {
        case card, set, number, type, finish, owned, price
    }

    var column: Column
    var ascending = true

    /// The gallery's Sort menu says the same with these.
    init(_ sort: CollectionSort) {
        switch sort {
        case .name: self.init(column: .card)
        case .priceHigh: self.init(column: .price, ascending: false)
        case .priceLow: self.init(column: .price)
        case .count: self.init(column: .owned, ascending: false)
        }
    }

    init(column: Column, ascending: Bool = true) {
        self.column = column
        self.ascending = ascending
    }

    /// The Sort menu's item that means this; nil when the menu has none.
    var menuSort: CollectionSort? { CollectionSort.allCases.first { TableSort($0) == self } }

    /// The entries in this order. An entry without a value in the column comes last both ways; ties go by name, within a
    /// set by card number.
    func sorted(_ entries: [CollectionEntry]) -> [CollectionEntry] {
        if let menuSort { return CollectionList.sorted(entries, by: menuSort) }
        let byName = CollectionList.sorted(entries, by: .name)
        switch column {
        case .card: return ascending ? byName : byName.reversed()
        case .price: return byName
        case .owned: return ordered(byName) { $0.row.count }
        case .number:
            let ranks = Self.numberRanks(byName)
            return ordered(byName) { ranks[$0.id] }
        case .set:
            let ranks = Self.numberRanks(byName)
            let byNumber = TableSort(column: .number).ordered(byName) { ranks[$0.id] }
            return ordered(byNumber) { Self.text($0.setText) }
        case .type: return ordered(byName) { Self.text($0.typeText) }
        case .finish: return ordered(byName) { Self.text($0.row.finish) }
        }
    }

    private static func text(_ text: String) -> String? { text.isEmpty ? nil : text.lowercased() }

    /// Each entry's place by card number (`SetOrder`); none for an entry without a number.
    private static func numberRanks(_ entries: [CollectionEntry]) -> [PrintingKey: Int] {
        let numbered = entries.enumerated().compactMap { index, entry -> (number: String, name: String, id: Int)? in
            guard let number = entry.product?.number, !number.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            return (number, entry.name, index)
        }
        return Dictionary(SetOrder.sorted(numbered).enumerated().map { (entries[$0.element].id, $0.offset) },
                          uniquingKeysWith: { first, _ in first })
    }

    private func ordered<Value: Comparable>(_ entries: [CollectionEntry], by value: (CollectionEntry) -> Value?) -> [CollectionEntry] {
        entries.enumerated().map { (place: $0.offset, entry: $0.element, value: value($0.element)) }.sorted { a, b in
            switch (a.value, b.value) {
            case let (x?, y?) where x != y: ascending ? x < y : x > y
            case (.some, nil): true
            case (nil, .some): false
            default: a.place < b.place
            }
        }.map(\.entry)
    }
}

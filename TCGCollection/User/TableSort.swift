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
            return ordered(byNumber) { Column.set.text($0) }
        case .type: return ordered(byName) { Column.type.text($0) }
        case .finish: return ordered(byName) { Column.finish.text($0) }
        }
    }

    /// Each entry's place by card number (`SetOrder`); none for an entry without a number.
    private static func numberRanks(_ entries: [CollectionEntry]) -> [PrintingKey: Int] {
        let numbered = entries.enumerated().compactMap { index, entry -> (number: String, name: String, id: Int)? in
            guard let number = entry.product?.number, Column.number.text(entry) != nil else { return nil }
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

/// Sorts a table again and again (every key in the search field) without comparing texts or card numbers each time: where
/// an entry stands in a column is worked out once, for the whole list, until `key` changes (the catalog, the prices).
/// Gives the order of `TableSort.sorted`.
final class TableSorter {
    private struct Place {
        /// Equal for entries that say the same; nil for one without a value.
        let value: Int?
        /// Among the entries of one value.
        let tie: Int
    }

    private var key: AnyHashable?
    private var places: [TableSort.Column: [PrintingKey: Place]] = [:]
    /// How often a column was worked out (the tests).
    private(set) var reads = 0

    /// `all`: the whole list, of which `entries` are a part.
    func sorted(_ entries: [CollectionEntry], by sort: TableSort, of all: [CollectionEntry], for key: AnyHashable) -> [CollectionEntry] {
        if key != self.key {
            self.key = key
            places = [:]
        }
        let up = sort.ascending
        func order<Value: Comparable>(_ column: TableSort.Column, _ value: (CollectionEntry, Place) -> Value?) -> [CollectionEntry] {
            let places = places(column, for: entries, of: all)
            return entries.map { entry in
                let place = places[entry.id] ?? Place(value: nil, tie: .max)
                return (entry: entry, value: value(entry, place), tie: place.tie)
            }.sorted { a, b in
                switch (a.value, b.value) {
                case let (x?, y?) where x != y: up ? x < y : x > y
                case (.some, nil): true
                case (nil, .some): false
                default: a.tie < b.tie
                }
            }.map(\.entry)
        }
        switch sort.column {
        case .owned: return order(.card) { entry, _ in entry.row.count }
        case .price: return order(.card) { entry, _ in entry.price?.amount }
        default: return order(sort.column) { _, place in place.value }
        }
    }

    private func places(_ column: TableSort.Column, for entries: [CollectionEntry], of all: [CollectionEntry]) -> [PrintingKey: Place] {
        if let known = places[column], entries.allSatisfy({ known[$0.id] != nil }) { return known }
        reads += 1
        var found: [PrintingKey: Place] = [:], last: String?, value = 0
        for (index, entry) in TableSort(column: column).sorted(all).enumerated() {
            let text = column.text(entry)
            // Every entry of the Card and Number columns has a place of its own.
            if text != last || column == .card || column == .number { value += 1 }
            last = text
            found[entry.id] = Place(value: text == nil ? nil : value, tie: index)
        }
        places[column] = found
        return found
    }
}

nonisolated extension TableSort.Column {
    /// What an entry says in a column that a count or a price does not change; nil for nothing.
    func text(_ entry: CollectionEntry) -> String? {
        let text = switch self {
        case .card, .owned, .price: entry.name
        case .set: entry.setText
        case .number: entry.product?.number.trimmingCharacters(in: .whitespaces) ?? ""
        case .type: entry.typeText
        case .finish: entry.row.finish
        }
        return text.isEmpty ? nil : text.lowercased()
    }
}

/// The columns a table of this width has room for: Type goes first, then Number, then Set. Without them the last ones, Owned
/// and Price, would stand beyond its right edge.
nonisolated struct TableColumns: Equatable, Sendable {
    private let hidden: [TableSort.Column]
    /// The widths a new table starts with: Card gives way first, then all take their least. AppKit fits the columns only
    /// once the table's width changes.
    private var starts: [TableSort.Column: CGFloat] = [:]

    init(width: CGFloat) {
        // AppKit's inset table: 17 pt between two columns, 15 at its ends.
        func needed(without hidden: ArraySlice<TableSort.Column>) -> CGFloat {
            TableSort.Column.allCases.filter { !hidden.contains($0) }.reduce(15) { $0 + Self.least($1) + 17 }
        }
        let first: [TableSort.Column] = [.type, .number, .set]
        hidden = Array(first.prefix((0..<first.count).first { needed(without: first.prefix($0)) <= width } ?? first.count))
        let shown = TableSort.Column.allCases.filter(shows), room = width - 15 - 17 * CGFloat(shown.count)
        for widths in [Self.usual, Self.least] {
            starts = Dictionary(uniqueKeysWithValues: shown.map { ($0, widths($0)) })
            let rest = room - shown.dropFirst().reduce(0) { $0 + widths($1) }
            starts[.card] = max(min(rest, Self.usual(.card)), Self.least(.card))
            if rest >= Self.least(.card) { break }
        }
    }

    func shows(_ column: TableSort.Column) -> Bool { !hidden.contains(column) }

    func start(_ column: TableSort.Column) -> CGFloat { starts[column] ?? Self.usual(column) }

    private static func usual(_ column: TableSort.Column) -> CGFloat {
        switch column {
        case .card: 190
        case .set: 46
        case .number: 66
        case .type: 74
        case .finish, .owned: 56
        case .price: 62
        }
    }

    /// The least width: the heading with its arrow, a price of four digits.
    static func least(_ column: TableSort.Column) -> CGFloat {
        switch column {
        case .card: 104
        case .set: 44
        case .number, .type, .price: 60
        case .finish: 50
        case .owned: 52
        }
    }
}

import Testing
@testable import TCGCollection2

struct TableSortTests {
    private func entry(_ id: Int, _ name: String, set: String, number: String, type: String = "", finish: String = "Normal",
                       count: Int = 1, price: Double? = nil) -> CollectionEntry {
        CollectionEntry(row: CollectionRow(productID: id, finish: finish, count: count, condition: "", name: name),
                        product: product(id: id, name: name, number: number, cardType: type), setName: "Set \(set)",
                        price: price.map { ShownPrice(amount: $0, isLow: false) }, copiesOfCard: count, setCode: set)
    }

    private var entries: [CollectionEntry] {
        [entry(1, "Anger", set: "BB", number: "10", type: "Unit", count: 2, price: 1),
         entry(2, "Calm", set: "AA", number: "2/100", type: "Rune", finish: "Foil", count: 3),
         entry(3, "Doom", set: "AA", number: "010a", type: "Spell", price: 5),
         entry(4, "Echo", set: "", number: "", type: "", count: 2, price: 3),
         CollectionEntry(row: CollectionRow(productID: 5, finish: "Normal", count: 1, condition: "", name: "Gone"),
                         product: nil, setName: "", price: nil, copiesOfCard: 1)]
    }

    private func ids(_ column: TableSort.Column, _ ascending: Bool = true) -> [Int] {
        TableSort(column: column, ascending: ascending).sorted(entries).map(\.row.productID)
    }

    /// An entry without a value is last both ways.
    @Test func everyColumnBothWays() {
        #expect(ids(.card) == [1, 2, 3, 4, 5]); #expect(ids(.card, false) == [5, 4, 3, 2, 1])
        #expect(ids(.number) == [2, 1, 3, 4, 5]); #expect(ids(.number, false) == [3, 1, 2, 4, 5])
        // Within a set by number. Echo has a set without a code: its name.
        #expect(ids(.set) == [2, 3, 1, 4, 5]); #expect(ids(.set, false) == [4, 1, 2, 3, 5])
        #expect(ids(.type) == [2, 3, 1, 4, 5]); #expect(ids(.type, false) == [1, 3, 2, 4, 5])
        #expect(ids(.finish) == [2, 1, 3, 4, 5]); #expect(ids(.finish, false) == [1, 3, 4, 5, 2])
        #expect(ids(.owned) == [3, 5, 1, 4, 2]); #expect(ids(.owned, false) == [2, 1, 4, 3, 5])
        #expect(ids(.price) == [1, 4, 3, 2, 5]); #expect(ids(.price, false) == [3, 4, 1, 2, 5])
    }

    @Test func fiveThousandEntries() {
        let entries = (0..<5000).map { entry($0, "Card \($0 * 7919 % 5000)", set: "S\($0 % 40)", number: "\($0 % 300)/300", count: $0 % 5) }
        for column in TableSort.Column.allCases {
            let time = ContinuousClock().measure { #expect(TableSort(column: column).sorted(entries).count == 5000) }
            print("table: sort 5000 by \(column) in \(time)")
        }
    }

    @Test func theSortMenusItemsAreColumns() {
        for sort in CollectionSort.allCases {
            #expect(TableSort(sort).menuSort == sort)
            #expect(TableSort(sort).sorted(entries) == CollectionList.sorted(entries, by: sort))
        }
        #expect(TableSort(column: .set).menuSort == nil)
        #expect(TableSort(column: .card, ascending: false).menuSort == nil)
    }

    @Test func anUnknownOrMissingViewIsTheGallery() {
        #expect(CollectionViewMode(stored: nil) == .gallery); #expect(CollectionViewMode(stored: "list") == .gallery)
        #expect(CollectionViewMode(stored: "rows") == .rows)
        #expect(CollectionViewMode.key == "collectionViewMode")
    }

    /// The sorter gives the same order, for the whole list and a part of it, and works a column out once.
    @MainActor @Test func theSorterSortsTheSame() {
        let made = (0..<400).map { i in
            entry(i, "Card \(i * 7919 % 50)", set: ["AA", "BB", ""][i % 3], number: i % 7 == 0 ? "" : "\(i * 31 % 90)/90",
                  type: ["Unit", "Spell", ""][i / 5 % 3], finish: i % 2 == 0 ? "Foil" : "Normal", count: i % 5, price: i % 4 == 0 ? nil : Double(i % 9))
        }
        let part = made.filter { $0.row.productID % 3 != 1 }
        for column in TableSort.Column.allCases {
            let sorter = TableSorter()
            for up in [true, false] {
                let sort = TableSort(column: column, ascending: up)
                for entries in [made, part] {
                    #expect(sorter.sorted(entries, by: sort, of: made, for: 0).map(\.id) == sort.sorted(entries).map(\.id), "\(sort)")
                }
            }
            #expect(sorter.reads == 1)
            // A card it does not know, then other prices.
            let new = made + [entry(999, "Card 7", set: "AA", number: "7")]
            #expect(sorter.sorted(new, by: TableSort(column: column), of: new, for: 0).count == 401 && sorter.reads == 2)
            _ = sorter.sorted(new, by: TableSort(column: column), of: new, for: 1)
            #expect(sorter.reads == 3)
        }
    }

    @Test func aNarrowTableLeavesTypeOutFirst() {
        func hidden(_ width: Double) -> [TableSort.Column] { TableSort.Column.allCases.filter { !TableColumns(width: width).shows($0) } }
        #expect(hidden(654).isEmpty)
        #expect(hidden(550) == [.type])
        #expect(Set(hidden(450)) == [.type, .number])
        #expect(Set(hidden(350)) == [.type, .number, .set])
    }

    /// A new table fits its width, whatever that is.
    @Test func theFirstWidthsFit() {
        for width in stride(from: 350.0, through: 1200, by: 1) {
            let columns = TableColumns(width: width), shown = TableSort.Column.allCases.filter(columns.shows)
            let all = shown.reduce(15.0) { $0 + Double(columns.start($1)) + 17 }
            #expect(all <= width && shown.allSatisfy { columns.start($0) >= TableColumns.least($0) }, "\(width): \(all)")
        }
    }
}

import CoreGraphics
import Testing
@testable import TCGCollection2

struct DeckLayoutTests {
    /// The page beside a 230 pt sidebar in the 900 pt test window, without and with the card panel.
    private static let page900: CGFloat = 670, page900WithPanel: CGFloat = 382

    @Test func bothPanesFitTheTestWindowWithoutThePanel() {
        #expect(DeckLayout.panes(width: Self.page900, open: true, over: false, searchWidth: nil) == .both(searchWidth: 308))
        #expect(DeckLayout.panes(width: Self.page900, open: false, over: false, searchWidth: nil) == .deck)
    }

    @Test func withoutRoomTheSearchIsOverTheDeckAndOnlyWhenAsked() {
        // Wanted beside the deck: a deck must not open hidden behind its search.
        #expect(DeckLayout.panes(width: Self.page900WithPanel, open: true, over: false, searchWidth: nil) == .deck)
        #expect(DeckLayout.panes(width: Self.page900WithPanel, open: true, over: true, searchWidth: nil) == .search)
        #expect(DeckLayout.panes(width: Self.page900WithPanel, open: false, over: true, searchWidth: nil) == .search)
        #expect(DeckLayout.panes(width: 580, open: true, over: false, searchWidth: nil) == .deck)
        #expect(DeckLayout.panes(width: 581, open: true, over: false, searchWidth: nil) == .both(searchWidth: 280))
        // Opened over the deck, then the window grows: beside it.
        #expect(DeckLayout.panes(width: 1000, open: false, over: true, searchWidth: nil) == .both(searchWidth: 460))
        #expect(DeckLayout.panes(width: 0, open: true, over: false, searchWidth: nil) == .deck)
    }

    /// Whatever was stored and however wide the page: each pane has its least width, and together they are the page.
    @Test func aPaneIsNeverUnderItsLeastWidth() {
        for width in stride(from: CGFloat(581), through: 2400, by: 7) {
            for stored in [nil, -50, 0, 281, 700, 5000] as [CGFloat?] {
                guard case .both(let search) = DeckLayout.panes(width: width, open: true, over: false, searchWidth: stored) else {
                    Issue.record("one pane at \(width)")
                    continue
                }
                #expect(search >= DeckLayout.searchMinWidth)
                #expect(width - search - DeckLayout.dividerWidth >= DeckLayout.deckMinWidth - 0.5)
            }
        }
    }

    @Test func theColumnsAndThePicture() {
        // The mock: 1,034 pt inside the margins, the picture and three columns.
        let wide = DeckLayout.deck(width: 1034, searchHidden: true)
        #expect(wide.columns == 3 && wide.showsPicture)
        // A 1,280 pt window beside a 230 pt sidebar.
        #expect(DeckLayout.deck(width: 1014, searchHidden: true).columns == 3)
        // Beside the search: two columns, no picture.
        let beside = DeckLayout.deck(width: 530, searchHidden: false)
        #expect(beside.columns == 2 && !beside.showsPicture)
        // The 900 pt window with the search hidden: the picture and one column.
        let narrow = DeckLayout.deck(width: 634, searchHidden: true)
        #expect(narrow.columns == 1 && narrow.showsPicture)
        // And with the panel: no room for the picture.
        let least = DeckLayout.deck(width: 346, searchHidden: true)
        #expect(least.columns == 1 && !least.showsPicture)
        #expect(DeckLayout.deck(width: 5000, searchHidden: false).columns == 3)
        #expect(DeckLayout.deck(width: 0, searchHidden: true).columns == 1)
        for width in stride(from: CGFloat(264), through: 2400, by: 5) {
            for hidden in [true, false] {
                let deck = DeckLayout.deck(width: width, searchHidden: hidden)
                let used = deck.columnWidth * CGFloat(deck.columns) + DeckLayout.columnGap * CGFloat(deck.columns - 1)
                    + (deck.showsPicture ? DeckLayout.pictureWidth + DeckLayout.columnGap : 0)
                #expect(used <= width + 0.01, "\(width)")
                #expect(deck.columnWidth >= DeckLayout.columnMinWidth - 0.01, "\(width)")
            }
        }
    }

    @Test func theBlocksKeepTheirOrderAndTheTallestColumnIsShort() {
        #expect(DeckLayout.split([], columns: 3).isEmpty)
        #expect(DeckLayout.split([5], columns: 3) == [0..<1])
        #expect(DeckLayout.split([1, 9, 5, 3, 7, 3], columns: 1) == [0..<6])
        // 1 + 9 | 5 + 3 | 7 + 3
        #expect(DeckLayout.split([1, 9, 5, 3, 7, 3], columns: 3) == [0..<2, 2..<4, 4..<6])
        // One long group is never cut.
        #expect(DeckLayout.split([40, 1, 1, 1], columns: 2) == [0..<1, 1..<4])
        #expect(DeckLayout.split([2, 2], columns: 3) == [0..<1, 1..<2])
    }

    @Test func theSplitIsTheBestOne() {
        var random = SystemRandomNumberGenerator()
        for _ in 0..<200 {
            let heights = (0..<Int.random(in: 1...8, using: &random)).map { _ in CGFloat(Int.random(in: 1...20, using: &random)) }
            for columns in 1...3 {
                let runs = DeckLayout.split(heights, columns: columns)
                #expect(runs.count <= columns)
                #expect(Array(runs.joined()) == Array(heights.indices), "\(heights)")
                func best(_ from: Int, _ left: Int) -> CGFloat {
                    if left == 1 { return heights[from...].reduce(0, +) }
                    return (from...heights.count).map { max(heights[from..<$0].reduce(0, +), best($0, left - 1)) }.min()!
                }
                #expect(runs.map { heights[$0].reduce(0, +) }.max() == best(0, columns), "\(heights) in \(columns)")
            }
        }
    }

    @Test func thePictureFollowsThePointerThenTheSelection() {
        let lines = ["a", "b", "c"]
        #expect(DeckLayout.pictured(hovered: "b", selected: "c", last: "a", in: lines) == "b")
        #expect(DeckLayout.pictured(hovered: nil, selected: "c", last: "b", in: lines) == "c")
        #expect(DeckLayout.pictured(hovered: nil, selected: nil, last: "b", in: lines) == "b")
        // A result of the search is selected, or the card has left the deck.
        #expect(DeckLayout.pictured(hovered: "gone", selected: "x", last: nil, in: lines) == "a")
        #expect(DeckLayout.pictured(hovered: nil, selected: nil, last: nil, in: []) == nil)
    }

    // MARK: The headings in columns

    private func heading(_ id: String, _ count: Int) -> DeckHeading {
        DeckHeading(id: id, name: id, count: count, worth: nil, lines: (0..<count).map { index in
            DeckLine(card: DeckCard(cardKey: "\(id) \(index)", name: "", section: id, count: 1), shown: nil, kind: nil, isBasic: false,
                     owned: 0, missing: 0, price: nil)
        })
    }

    private func headings(_ counts: [Int]) -> [DeckHeading] { counts.enumerated().map { heading("h\($0.offset)", $0.element) } }

    /// The heading's own row, or that of "…, continued", and one per line.
    private func rows(_ column: [DeckRun]) -> Int { column.reduce(0) { $0 + 1 + $1.lines.count } }

    @Test func aLongHeadingGoesOnInTheNextColumn() {
        let creatures = heading("Creatures", 28)
        #expect(DeckLayout.runs([creatures], folded: [], columns: 2) == [
            [DeckRun(heading: creatures, lines: 0..<14, isContinued: false)], [DeckRun(heading: creatures, lines: 14..<28, isContinued: true)],
        ])
        let three = headings([1, 28, 9])
        #expect(DeckLayout.runs(three, folded: [], columns: 1) == [three.map { DeckRun(heading: $0, lines: 0..<$0.lines.count, isContinued: false) }])
        #expect(DeckLayout.runs([], folded: [], columns: 3).isEmpty)
        #expect(DeckLayout.runs(three, folded: [], columns: 0).count == 1)
    }

    @Test func aFoldedHeadingIsOneRow() {
        let all = headings([1, 28, 9])
        let columns = DeckLayout.runs(all, folded: ["h1"], columns: 2)
        #expect(columns.map { $0.map(\.heading.id) } == [["h0", "h1", "h2"], ["h2"]])
        #expect(columns.map { $0.map(\.lines) } == [[0..<1, 0..<0, 0..<3], [3..<9]])
        #expect(DeckLayout.runs(all, folded: ["h0", "h1", "h2"], columns: 3).map(rows) == [1, 1, 1])
    }

    @Test func aHundredCardsFillThreeColumnsEvenly() {
        for counts in [[1, 28, 10, 8, 9, 7, 2, 35], [100], [1, 99], [50, 1, 49]] {
            let columns = DeckLayout.runs(headings(counts), folded: [], columns: 3).map(rows)
            #expect(columns.count == 3)
            #expect(Double(columns.max()!) <= Double(columns.reduce(0, +)) / 3 + 2, "\(counts): \(columns)")
        }
    }

    /// Against every other way to cut: each line once and in order, no heading alone at a column's foot, the tallest column
    /// as short as it can be.
    @Test func theColumnsAreTheBestOnes() {
        var random = SystemRandomNumberGenerator()
        for _ in 0..<300 {
            let all = headings((0..<Int.random(in: 1...6, using: &random)).map { _ in Int.random(in: 1...9, using: &random) })
            let folded = Set(all.map(\.id).filter { _ in Int.random(in: 0..<4, using: &random) == 0 })
            for count in 1...3 {
                let columns = DeckLayout.runs(all, folded: folded, columns: count), about = "\(all.map(\.count)) \(folded) in \(count)"
                #expect(columns.count <= count && columns.allSatisfy { !$0.isEmpty }, "\(about)")
                let drawn = columns.joined().flatMap { run in run.lines.map { run.heading.lines[$0].id } }
                #expect(drawn == DeckArrange.shown(all, folded: folded).map(\.id), "\(about)")
                #expect(columns.joined().filter { !$0.isContinued }.map(\.heading.id) == all.map(\.id), "\(about)")
                for (index, column) in columns.enumerated() {
                    for (place, run) in column.enumerated() {
                        #expect(run.isContinued == (run.lines.lowerBound > 0), "\(about)")
                        #expect(!run.isContinued || (index > 0 && place == 0), "\(about)")
                        #expect(run.lines.isEmpty == folded.contains(run.heading.id), "\(about)")
                    }
                }
                #expect(columns.map(rows).max() == best(all, folded: folded, columns: count), "\(about)")
            }
        }
    }

    /// The shortest tallest column, by trying every cut between two rows but the one under a heading.
    private func best(_ all: [DeckHeading], folded: Set<String>, columns: Int) -> Int {
        // One entry per row: may a column start here, and what a column that starts here has above it ("…, continued").
        let units: [(canStart: Bool, extra: Int)] = all.flatMap { heading in
            [(true, 0)] + (folded.contains(heading.id) ? [] : heading.lines.indices.map { ($0 > 0, 1) })
        }
        func least(_ from: Int, _ left: Int) -> Int {
            let whole = units[from].extra + units.count - from
            guard left > 1 else { return whole }
            return (from + 1..<max(units.count, from + 1)).filter { units[$0].canStart }.map {
                max(units[from].extra + $0 - from, least($0, left - 1))
            }.reduce(whole, min)
        }
        return least(0, columns)
    }

    @Test func aThousandLinesAreQuick() {
        let all = headings([1, 400, 300, 200, 99])
        let time = ContinuousClock().measure { _ = DeckLayout.runs(all, folded: [], columns: 3) }
        #expect(time < .milliseconds(50))
    }
}

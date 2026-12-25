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
        #expect(DeckLayout.panes(width: 1000, open: false, over: true, searchWidth: nil) == .both(searchWidth: 396))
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

    @Test func theColumnsFitTheirWidth() {
        // A 1,440 pt window beside the sidebar and the card panel.
        #expect(DeckLayout.deck(width: 874) == DeckLayout.Deck(columns: 3, columnWidth: (874 - 48) / 3))
        #expect(DeckLayout.deck(width: 600).columns == 2)
        #expect(DeckLayout.deck(width: 530).columns == 1)
        #expect(DeckLayout.deck(width: 5000).columns == 3)
        // Narrower than a column wants to be: still one, no wider than the page.
        #expect(DeckLayout.deck(width: 252) == DeckLayout.Deck(columns: 1, columnWidth: 252))
        #expect(DeckLayout.deck(width: 0).columns == 1)
        for width in stride(from: DeckLayout.columnMinWidth, through: 2400, by: 5) {
            let deck = DeckLayout.deck(width: width)
            #expect(deck.columnWidth * CGFloat(deck.columns) + DeckLayout.columnGap * CGFloat(deck.columns - 1) <= width + 0.01, "\(width)")
            #expect(deck.columnWidth >= DeckLayout.columnMinWidth - 0.01, "\(width)")
        }
    }

    // MARK: The headings in columns

    private func heading(_ id: String, _ count: Int) -> DeckHeading {
        DeckHeading(id: id, name: id, count: count, worth: nil, lines: (0..<count).map { index in
            DeckLine(card: DeckCard(cardKey: "\(id) \(index)", name: "", section: id, count: 1), shown: nil, kind: nil, isBasic: false,
                     owned: 0, missing: 0, price: nil)
        })
    }

    private func headings(_ counts: [Int]) -> [DeckHeading] { counts.enumerated().map { heading("h\($0.offset)", $0.element) } }

    private static let row = Int(Theme.deckRowHeight), title = Int(Theme.deckHeadingHeight), gap = Int(Theme.deckHeadingGap)

    /// A column's height in points: a heading (or "…, continued") per run, a gap above all but the first, and its rows.
    private func height(_ column: [DeckRun]) -> Int {
        column.reduce(0) { $0 + Self.title + $1.lines.count * Self.row } + (column.count - 1) * Self.gap
    }

    private func lines(_ columns: [[DeckRun]]) -> [[Range<Int>]] { columns.map { $0.map(\.lines) } }

    /// h0 with 4 rows and h1 with 2 in the first column, h2 with 7 in the second.
    @Test func theArrowsGoAcrossTheColumns() {
        let all = headings([4, 2, 7]), shown = all.flatMap(\.lines), runs = DeckLayout.runs(all, folded: [], columns: 2)
        #expect(lines(runs) == [[0..<4, 0..<2], [0..<7]])
        func next(_ index: Int, _ direction: GridMove.Direction, canSelect: (Int) -> Bool = { _ in true }) -> Int {
            DeckLayout.next(from: index, direction, shown: shown, runs: runs, canSelect: canSelect)
        }
        #expect((0...5).map { next($0, .right) } == [6, 7, 8, 9, 12, 12])
        #expect((6...12).map { next($0, .left) } == [0, 1, 2, 3, 3, 4, 4])
        #expect(next(0, .left) == 0 && next(6, .right) == 6)
        // Up and down in the list's order, on into the next column.
        #expect(next(5, .down) == 6 && next(6, .up) == 5 && next(0, .up) == 0 && next(12, .down) == 12)
        #expect(next(0, .right) { $0 != 6 } == 7 && next(0, .down) { $0 > 1 } == 2 && next(0, .right) { $0 < 6 } == 0)
    }

    /// The selected card of a folded heading counts as the heading.
    @Test func theArrowsFromAFoldedHeading() {
        let all = headings([4, 2, 7]), folded: Set = ["h1"], runs = DeckLayout.runs(all, folded: folded, columns: 2)
        let selected = all[1].lines[1].id, shown = DeckArrange.shown(all, folded: folded, selected: selected)
        #expect(lines(runs) == [[0..<4, 0..<0], [0..<7]])
        #expect(shown[4].id == selected)
        #expect(DeckLayout.next(from: 4, .right, shown: shown, runs: runs) == 10)
        #expect(DeckLayout.next(from: 4, .down, shown: shown, runs: runs) == 5)
    }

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

    @Test func aFoldedHeadingHasNoRows() {
        let all = headings([1, 28, 9])
        #expect(lines(DeckLayout.runs(all, folded: ["h1"], columns: 1)) == [[0..<1, 0..<0, 0..<9]])
        #expect(DeckLayout.runs(all, folded: ["h0", "h1", "h2"], columns: 3).map(height) == [Self.title, Self.title, Self.title])
    }

    @Test func aHeadingOfSixRowsIsNeverCut() {
        #expect(lines(DeckLayout.runs(headings([6]), folded: [], columns: 3)) == [[0..<6]])
        #expect(lines(DeckLayout.runs(headings([6, 6, 6]), folded: [], columns: 2)) == [[0..<6, 0..<6], [0..<6]])
        #expect(lines(DeckLayout.runs(headings([7]), folded: [], columns: 2)) == [[0..<4], [4..<7]])
    }

    /// The Yu-Gi-Oh! deck of the pictures: one row stood alone under "Monsters, continued".
    @Test func threeRowsStandOnEachSideOfACut() {
        #expect(lines(DeckLayout.runs(headings([18, 8, 4, 15]), folded: [], columns: 3)) == [[0..<18], [0..<8, 0..<4], [0..<15]])
        #expect(lines(DeckLayout.runs(headings([8, 8]), folded: [], columns: 3)) == [[0..<5], [5..<8, 0..<3], [3..<8]])
    }

    @Test func aRunKeepsItsIdWhereverItsHeadingIsCut() {
        let creatures = heading("Creatures", 28)
        #expect(DeckRun(heading: creatures, lines: 14..<28, isContinued: true).id == DeckRun(heading: creatures, lines: 13..<28, isContinued: true).id)
        #expect(DeckRun(heading: creatures, lines: 0..<9, isContinued: false).id != DeckRun(heading: creatures, lines: 9..<28, isContinued: true).id)
    }

    @Test func aHundredCardsFillThreeColumnsEvenly() {
        for counts in [[1, 28, 10, 8, 9, 7, 2, 35], [100], [1, 99], [50, 1, 49]] {
            let columns = DeckLayout.runs(headings(counts), folded: [], columns: 3).map(height)
            #expect(columns.count == 3)
            #expect(columns.max()! <= columns.reduce(0, +) / 3 + 5 * Self.row, "\(counts): \(columns)")
        }
    }

    /// Against every other way to cut: each line once and in order, no heading alone at a column's foot, no short heading cut,
    /// three rows on each side of a cut, and the tallest column as short as it can be (a column of a heading and five rows is
    /// never too tall).
    @Test func theColumnsAreTheBestOnes() {
        var random = SystemRandomNumberGenerator()
        for _ in 0..<300 {
            let all = headings((0..<Int.random(in: 1...5, using: &random)).map { _ in Int.random(in: 1...14, using: &random) })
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
                        let isWhole = run.lines.isEmpty || run.lines.count == run.heading.lines.count
                        #expect(isWhole || (run.heading.lines.count > 6 && run.lines.count >= 3), "\(about)")
                    }
                }
                let least = max(best(all, folded: folded, columns: count), Self.title + 5 * Self.row), tallest = columns.map(height).max() ?? 0
                #expect(tallest <= least, "\(about)")
            }
        }
    }

    /// The shortest tallest column, by trying every cut the rule allows.
    private func best(_ all: [DeckHeading], folded: Set<String>, columns: Int) -> Int {
        // One entry per heading and line: its height, what it adds above itself inside a column and at a column's top, and
        // how many of the heading's rows stand above and below a cut there (nil: at a heading).
        let units: [(height: Int, inside: Int, top: Int, sides: (above: Int, below: Int)?)] = all.flatMap { heading in
            let count = folded.contains(heading.id) ? 0 : heading.lines.count
            return [(Self.title, Self.gap, 0, nil)] + (0..<count).map { (Self.row, 0, Self.title, ($0, count - $0)) }
        }
        func tall(_ range: Range<Int>) -> Int {
            units[range].reduce(units[range.lowerBound].top - units[range.lowerBound].inside) { $0 + $1.height + $1.inside }
        }
        func canCut(_ at: Int, from: Int) -> Bool {
            guard let sides = units[at].sides else { return true }
            return sides.above + sides.below > 6 && sides.above >= 3 && sides.below >= 3
                // Of a heading that itself goes on in this column.
                && (units[from].sides == nil || at - from >= 3 || units[from..<at].contains { $0.sides == nil })
        }
        func least(_ from: Int, _ left: Int) -> Int {
            let rest = tall(from..<units.count)
            guard left > 1 else { return rest }
            return (from + 1..<max(units.count, from + 1)).filter { canCut($0, from: from) }.map {
                max(tall(from..<$0), least($0, left - 1))
            }.reduce(rest, min)
        }
        return least(0, columns)
    }

    @Test func aThousandLinesAreQuick() {
        let all = headings([1, 400, 300, 200, 99])
        let time = ContinuousClock().measure { _ = DeckLayout.runs(all, folded: [], columns: 3) }
        #expect(time < .milliseconds(50))
    }
}

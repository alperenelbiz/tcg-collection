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

    @Test func aShortHeadingIsNotCutWhenThatCostsLittle() {
        // The shortest columns would be 6 + 2 | 4 + 4.
        #expect(lines(DeckLayout.runs(headings([6, 6, 4]), folded: [], columns: 2)) == [[0..<6], [0..<6, 0..<4]])
        // Seven rows are not short.
        #expect(DeckLayout.runs(headings([6, 7, 4]), folded: [], columns: 2)[1][0].isContinued)
        // Whole, it would make the tallest column four rows taller.
        #expect(lines(DeckLayout.runs(headings([6]), folded: [], columns: 3)) == [[0..<2], [2..<4], [4..<6]])
    }

    @Test func aHundredCardsFillThreeColumnsEvenly() {
        for counts in [[1, 28, 10, 8, 9, 7, 2, 35], [100], [1, 99], [50, 1, 49]] {
            let columns = DeckLayout.runs(headings(counts), folded: [], columns: 3).map(height)
            #expect(columns.count == 3)
            #expect(columns.max()! <= columns.reduce(0, +) / 3 + 5 * Self.row, "\(counts): \(columns)")
        }
    }

    /// Against every other way to cut: each line once and in order, no heading alone at a column's foot, the tallest column
    /// as short as it can be with the short headings that are whole; one that is cut would have cost more than three rows.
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
                let cut = Set(columns.joined().filter(\.isContinued).map(\.heading.id))
                let whole = Set(all.filter { $0.lines.count <= 6 && !cut.contains($0.id) }.map(\.id))
                let least = best(all, folded: folded, whole: [], columns: count), tallest = columns.map(height).max() ?? 0
                #expect(tallest <= best(all, folded: folded, whole: whole, columns: count), "\(about)")
                #expect(tallest <= least + 3 * Self.row, "\(about)")
                for short in all where short.lines.count <= 6 && cut.contains(short.id) {
                    #expect(best(all, folded: folded, whole: whole.union([short.id]), columns: count) > least + 3 * Self.row, "\(about)")
                }
            }
        }
    }

    /// The shortest tallest column, by trying every cut between two rows but the one under a heading and those in `whole`.
    private func best(_ all: [DeckHeading], folded: Set<String>, whole: Set<String>, columns: Int) -> Int {
        // One entry per heading and line: its height, what it adds above itself inside a column and at a column's top, and
        // whether a column may start there.
        let units: [(height: Int, inside: Int, top: Int, canStart: Bool)] = all.flatMap { heading in
            [(Self.title, Self.gap, 0, true)] + (folded.contains(heading.id) ? [] : heading.lines.indices.map {
                (Self.row, 0, Self.title, $0 > 0 && !whole.contains(heading.id))
            })
        }
        func tall(_ range: Range<Int>) -> Int {
            units[range].reduce(units[range.lowerBound].top - units[range.lowerBound].inside) { $0 + $1.height + $1.inside }
        }
        func least(_ from: Int, _ left: Int) -> Int {
            let rest = tall(from..<units.count)
            guard left > 1 else { return rest }
            return (from + 1..<max(units.count, from + 1)).filter { units[$0].canStart }.map {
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

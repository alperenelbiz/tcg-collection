import CoreGraphics
import Testing
@testable import TCGCollection2

struct DeckPilesTests {
    private static let strip = 0.115

    private func heading(_ id: String, _ count: Int, kind: CardKind? = nil) -> DeckHeading {
        DeckHeading(id: id, name: id, count: count, worth: nil, lines: (0..<count).map { index in
            DeckLine(card: DeckCard(cardKey: "\(id) \(index)", name: "", section: id, count: 1), shown: nil, kind: kind, isBasic: false,
                     owned: 0, missing: 0, price: nil)
        })
    }

    private func piles(_ headings: [DeckHeading], width: CGFloat = 950) -> DeckPiles.Layout {
        DeckPiles.columns(headings, width: width, strip: Self.strip)
    }

    // MARK: Piles

    @Test func theColumnsOfAWidth() {
        #expect(piles([heading("a", 1)]).columns.count == 6)
        #expect(piles([heading("a", 1)], width: 897).columns.count == 6)
        #expect(piles([heading("a", 1)], width: 300).columns.count == 2)
        for width in stride(from: CGFloat(200), through: 2600, by: 3) {
            let layout = piles([heading("a", 1)], width: width), columns = CGFloat(layout.columns.count)
            #expect(columns == 2 || layout.columnWidth >= 130, "\(layout.columnWidth) at \(width)")
            #expect(layout.columnWidth * columns + DeckPiles.gap * (columns - 1) <= width + 0.01)
        }
    }

    @Test func aPileHasAtMostSeventeenCards() {
        let layout = piles([heading("Creatures", 40)])
        #expect(layout.columns.prefix(4).map { $0.map(\.lines) } == [[0..<17], [17..<34], [34..<40], []])
        #expect(layout.columns.joined().map(\.isContinued) == [false, true, true])
        #expect(piles([heading("a", 17)]).columns.joined().count == 1)
    }

    /// Beside its first pile a continued one has no name, as in the picture; under other cards it says what it is.
    @Test func aContinuedPileIsNamedOnlyAwayFromItsStart() {
        #expect(piles([heading("Creatures", 20)]).columns.joined().map(\.isNamed) == [true, false])
        let two = piles([heading("a", 17), heading("Creatures", 20)], width: 300)
        #expect(two.columns.map { $0.map(\.heading.id) } == [["a", "Creatures"], ["Creatures"]])
        #expect(two.columns[0][1].isContinued && two.columns[0][1].isNamed)
    }

    @Test func pilesGoToTheShortestColumn() {
        // Two equal columns: the left one; then the other; then under the shorter.
        let layout = piles([heading("a", 5), heading("b", 2), heading("c", 1), heading("d", 1)], width: 300)
        #expect(layout.columns.map { $0.map(\.heading.id) } == [["a", "d"], ["b", "c"]])
        let equal = piles([heading("a", 3), heading("b", 3), heading("c", 1)], width: 300)
        #expect(equal.columns.map { $0.map(\.heading.id) } == [["a", "c"], ["b"]])
    }

    @Test func everyLineOnceAndNoPileOverAnother() {
        for counts in [[1, 28, 12, 15, 36, 8], [100], [17, 17, 18], [1], []] {
            for width in [252, 640, 950, 1900] as [CGFloat] {
                let headings = counts.enumerated().map { heading("h\($0.offset)", $0.element) }
                let layout = piles(headings, width: width)
                let drawn = layout.columns.joined().flatMap { pile in pile.heading.lines[pile.lines].map(\.id) }
                #expect(drawn.count == Set(drawn).count)
                #expect(Set(drawn) == Set(headings.flatMap(\.lines).map(\.id)))
                for column in layout.columns {
                    for (above, below) in zip(column, column.dropFirst()) {
                        #expect(below.top >= layout.top(of: above.lines.count - 1, in: above) + layout.card.height)
                    }
                }
            }
        }
    }

    @Test func aCoveredCardShowsItsStrip() {
        let layout = piles([heading("a", 3)]), pile = layout.columns[0][0]
        let strip = layout.card.height * CGFloat(Self.strip)
        #expect(abs(layout.strip - strip) <= 0.5)
        #expect(layout.top(of: 0, in: pile) == DeckPiles.headingHeight)
        #expect(layout.top(of: 2, in: pile) - layout.top(of: 1, in: pile) == layout.strip)
    }

    // MARK: The grid

    private static let shape: CGFloat = 63.0 / 88.0
    private let field = CardKind(group: "Battlefields", flags: [CardKind.battlefield])

    private func grid(_ headings: [DeckHeading], width: CGFloat = 897, height: CGFloat = 738) -> DeckGrid.Layout {
        DeckGrid.layout(headings, page: CGSize(width: width, height: height), shape: Self.shape)
    }

    /// As large as the page can show the whole deck.
    @Test func theSizeOfThePictures() {
        #expect(grid([heading("Main", 5)]).card.width == 118)
        // About the approved pictures 6 and 8.
        #expect(grid([heading("Main", 30), heading("Extra", 15)]).columns == 10)
        #expect(grid([heading("Main", 30), heading("Extra", 15)], height: 600).columns == 11)
        #expect(grid([heading("Lead", 7), heading("Main", 18), heading("Side", 6)], height: 1000).card.width == 118)
        #expect(grid([heading("Lead", 7), heading("Main", 18), heading("Side", 6)]).columns == 9)
        // It scrolls in any size.
        #expect(grid([heading("Main", 90)], height: 200).columns == 11)
        for count in [1, 9, 18, 30, 60] {
            for width in stride(from: CGFloat(200), through: 2600, by: 7) {
                let layout = grid([heading("Main", count)], width: width)
                #expect((66...118).contains(layout.card.width), "\(layout.card.width) at \(width)")
                #expect(CGFloat(layout.columns) * (layout.card.width + DeckGrid.gap) - DeckGrid.gap <= width)
                #expect(layout.height <= 738 || layout.columns == Int((width + 10) / 76), "small pictures would show more")
                #expect(layout.bands.flatMap { $0 }.flatMap(\.rows).flatMap { $0 } == Array(0..<count))
            }
        }
    }

    @Test func headingsStandBesideEachOtherWhereTheyFit() {
        let headings = [heading("Legend", 1), heading("Champion", 1), heading("Battlefields", 3, kind: field), heading("Runes", 2),
                        heading("Main", 18), heading("Sideboard", 6)]
        let layout = grid(headings, height: 640)
        #expect(layout.bands.map { $0.map(\.heading.id) } == [["Legend", "Champion", "Battlefields", "Runes"], ["Main"], ["Sideboard"]])
        #expect(layout.bands[1][0].rows == [0..<9, 9..<18])
        // The arrows: a band is one group.
        #expect(layout.groups == [7, 18, 6])
        // In a narrow page one under the other, no row wider than the page.
        let narrow = grid(headings, width: 252)
        #expect(narrow.bands.count > 3)
        for part in narrow.bands.joined() {
            for row in part.rows {
                let width = part.heading.lines[row].reduce(-DeckGrid.gap) { $0 + narrow.size(of: $1).width + DeckGrid.gap }
                #expect(width <= 252)
            }
        }
    }

    @Test func aBattlefieldLiesOnItsSide() {
        let layout = grid([heading("Battlefields", 3, kind: field)]), line = heading("Battlefields", 1, kind: field).lines[0]
        #expect(layout.size(of: line) == CGSize(width: layout.card.height, height: layout.card.width))
        #expect(abs(layout.size(of: line).width / layout.size(of: line).height - 1.4) < 0.02)
        #expect(layout.size(of: heading("Main", 1).lines[0]) == layout.card)
    }
}

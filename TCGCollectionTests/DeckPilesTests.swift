import CoreGraphics
import Testing
@testable import TCGCollection2

struct DeckPilesTests {
    private static let strip = 0.115, shape = 63.0 / 88.0

    private func heading(_ id: String, _ count: Int, kind: CardKind? = nil) -> DeckHeading {
        DeckHeading(id: id, name: id, count: count, worth: nil, lines: (0..<count).map { index in
            DeckLine(card: DeckCard(cardKey: "\(id) \(index)", name: "", section: id, count: 1), shown: nil, kind: kind, isBasic: false,
                     owned: 0, missing: 0, price: nil)
        })
    }

    private func piles(_ headings: [DeckHeading], width: CGFloat = 950) -> DeckPiles.Layout {
        DeckPiles.columns(headings, width: width, shape: Self.shape, strip: Self.strip)
    }

    // MARK: Piles

    @Test func theColumnsOfAWidth() {
        #expect(piles([heading("a", 1)]).columns.count == 6)
        #expect(piles([heading("a", 1)], width: 897).columns.count == 6)
        #expect(piles([heading("a", 1)], width: 300).columns.count == 2)
        for width in stride(from: CGFloat(200), through: 2600, by: 3) {
            let layout = piles([heading("a", 1)], width: width), columns = CGFloat(layout.columns.count)
            #expect(columns == 2 || layout.columnWidth >= 130, "\(layout.columnWidth) at \(width)")
            #expect(layout.columnWidth * columns + Theme.deckPileColumnGap * (columns - 1) <= width + 0.01)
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
        #expect(layout.top(of: 0, in: pile) == Theme.deckGalleryHeading)
        #expect(layout.top(of: 2, in: pile) - layout.top(of: 1, in: pile) == layout.strip)
    }

    /// The iPhone: two columns, and of every covered card as much as a finger needs. Its title stays as high as it is.
    @Test func thePilesOfTheIPhone() {
        for width in [370, 343] as [CGFloat] {
            let headings = [heading("Commander", 1), heading("Creatures", 28), heading("Lands", 36)]
            let layout = DeckPiles.columns(headings, width: width, shape: Self.shape, strip: Self.strip, minStrip: 44)
            #expect(layout.columns.count == 2)
            #expect(layout.strip == 44 && layout.title == (layout.card.height * CGFloat(Self.strip)).rounded())
            let drawn = layout.columns.joined().flatMap { pile in pile.heading.lines[pile.lines].map(\.id) }
            #expect(drawn.count == 65 && Set(drawn) == Set(headings.flatMap(\.lines).map(\.id)))
            for column in layout.columns {
                for pile in column { #expect((1..<max(pile.lines.count, 1)).allSatisfy { layout.top(of: $0, in: pile) - layout.top(of: $0 - 1, in: pile) >= 44 }) }
                for (above, below) in zip(column, column.dropFirst()) {
                    #expect(below.top >= layout.top(of: above.lines.count - 1, in: above) + layout.card.height)
                }
            }
        }
        // Never less than the title.
        #expect(DeckPiles.columns([heading("a", 2)], width: 2600, shape: Self.shape, strip: 0.5, minStrip: 44).strip > 44)
        #expect(piles([heading("a", 2)]).strip == piles([heading("a", 2)]).title)
    }

    @Test func theArrowsInThePiles() {
        // a: 0–4 and d: 9 in the left column, b: 5–7 and c: 8 in the right one.
        let layout = piles([heading("a", 5), heading("b", 3), heading("c", 1), heading("d", 1)], width: 300)
        #expect(layout.columns.map { $0.map(\.cards) } == [[0..<5, 9..<10], [5..<8, 8..<9]])
        #expect(layout.next(from: 0, .down) == 1 && layout.next(from: 1, .up) == 0 && layout.next(from: 0, .up) == 0)
        // On along the column, not into the next heading.
        #expect(layout.next(from: 4, .down) == 9 && layout.next(from: 9, .up) == 4 && layout.next(from: 9, .down) == 9)
        // Beside it at the same height; a whole card reaches far down.
        #expect((0...4).map { layout.next(from: $0, .right) } == [5, 6, 7, 7, 7])
        #expect((5...7).map { layout.next(from: $0, .left) } == [0, 1, 2])
        #expect(layout.next(from: 0, .left) == 0 && layout.next(from: 5, .right) == 5)
        // Nothing in the columns beside it.
        #expect(piles([heading("a", 3)]).next(from: 1, .right) == 1)
    }

    /// A card without a printing cannot be selected: the nearest one that can, in the same column.
    @Test func theArrowsPassOverCardsWithoutAPrinting() {
        let layout = piles([heading("a", 5), heading("b", 3), heading("c", 1), heading("d", 1)], width: 300)
        #expect(layout.next(from: 0, .right) { $0 != 5 } == 6)
        #expect(layout.next(from: 1, .right) { $0 < 5 || $0 == 8 } == 8)
        #expect(layout.next(from: 0, .down) { $0 != 1 } == 2 && layout.next(from: 2, .up) { $0 != 1 } == 0)
        #expect(layout.next(from: 5, .left) { $0 > 4 } == 9)
        #expect(layout.next(from: 0, .right) { $0 < 5 } == 0 && layout.next(from: 0, .down) { $0 == 0 } == 0)
        // A column with none is passed over.
        let three = piles([heading("a", 2), heading("b", 2), heading("c", 2)])
        #expect(three.next(from: 0, .right) { !(2...3).contains($0) } == 4)
        #expect(three.next(from: 4, .left) { !(2...3).contains($0) } == 0)
    }

    // MARK: The grid

    private let field = CardKind(group: "Battlefields", flags: [CardKind.battlefield])

    private func grid(_ headings: [DeckHeading], width: CGFloat = 870) -> DeckGrid.Layout {
        DeckGrid.layout(headings, width: width, shape: Self.shape)
    }

    /// By the number of different cards, in whole columns; one card more changes it only at a step.
    @Test func theSizeOfThePictures() {
        let widths = (1...80).map { grid([heading("Main", $0)]).card.width }
        #expect(Set(widths[..<18]) == [115] && Set(widths[18..<36]) == [87] && Set(widths[36...]) == [70])
        // The same card in two sections is one card.
        let main = heading("Main", 18), side = DeckHeading(id: "Side", name: "Side", count: 9, worth: nil, lines: Array(main.lines[..<9]))
        #expect(grid([main, side]).card.width == 115)
        for count in [1, 18, 30, 60] {
            for width in stride(from: CGFloat(200), through: 2600, by: 7) {
                let layout = grid([heading("Main", count)], width: width), across = CGFloat(layout.rows[0].count)
                #expect((66...118).contains(layout.card.width), "\(layout.card.width) at \(width)")
                #expect(across * (layout.card.width + Theme.deckTileGap) - Theme.deckTileGap <= width)
                #expect(layout.bands.flatMap { $0 }.flatMap(\.rows).flatMap { $0 } == Array(0..<count))
            }
        }
    }

    @Test func thePicturesOfTheIPhone() {
        #expect([18, 36, 60].map { grid([heading("Main", $0)], width: 370).rows[0].count } == [3, 4, 5])
        for count in 1...80 { #expect(grid([heading("Main", count)], width: 343).card.width >= 60) }
    }

    /// The approved decks (pictures 6, 8 and 10) in a 1,440 pt window with the panel open.
    @Test func theApprovedDecks() {
        #expect(grid([heading("Monsters", 18), heading("Spells", 8), heading("Traps", 4), heading("Extra", 15)]).card.width == 70)
        #expect(grid([heading("Legend", 1), heading("Champion", 1), heading("Units", 7), heading("Spells", 11), heading("Runes", 2),
                      heading("Battlefields", 3, kind: field), heading("Sideboard", 6)]).card.width == 87)
        #expect(grid([heading("Legends", 3), heading("Units", 9), heading("Programs", 5), heading("Gear", 4)]).card.width == 87)
    }

    @Test func theArrowsInTheGrid() {
        // 0–2 beside 3–4, wider ones; then 5–16 in rows of 9 and 3; 17–20.
        let layout = grid([heading("Runes", 3), heading("Battlefields", 2, kind: field), heading("Main", 12), heading("Side", 4)])
        #expect(layout.rows.map(\.count) == [5, 9, 3, 4])
        #expect(layout.next(from: 2, .right) == 3 && layout.next(from: 5, .left) == 4)
        #expect(layout.next(from: 0, .up) == 0 && layout.next(from: 0, .left) == 0 && layout.next(from: 20, .right) == 20)
        #expect(layout.next(from: 1, .down) == 6)
        // By place, not by number: the second Battlefield is over the sixth picture of the row.
        #expect(layout.next(from: 4, .down) == 10 && layout.next(from: 10, .up) == 4)
        #expect(layout.next(from: 13, .down) == 16, "the last of a shorter row")
        #expect(layout.next(from: 16, .down) == 19 && layout.next(from: 19, .down) == 19)
        // Past a card without a printing: the nearest other one of the row, and a row without any.
        #expect(layout.next(from: 1, .down) { $0 != 6 } == 5 && layout.next(from: 2, .right) { $0 != 3 } == 4)
        #expect(layout.next(from: 13, .down) { !(14...16).contains($0) } == 20)
        #expect(layout.next(from: 5, .up) { $0 > 4 } == 5)
    }

    @Test func headingsStandBesideEachOtherWhereTheyFit() {
        let headings = [heading("Legend", 1), heading("Champion", 1), heading("Battlefields", 3, kind: field), heading("Runes", 2),
                        heading("Main", 18), heading("Sideboard", 6)]
        let layout = grid(headings)
        #expect(layout.bands.map { $0.map(\.heading.id) } == [["Legend", "Champion", "Battlefields", "Runes"], ["Main"], ["Sideboard"]])
        #expect(layout.bands[1][0].rows == [0..<9, 9..<18])
        #expect(layout.rows.map(\.count) == [7, 9, 9, 6])
        // In a narrow page one under the other, no row wider than the page.
        let narrow = grid(headings, width: 252)
        #expect(narrow.bands.count > 3)
        for part in narrow.bands.joined() {
            for row in part.rows {
                let width = part.heading.lines[row].reduce(-Theme.deckTileGap) { $0 + narrow.size(of: $1).width + Theme.deckTileGap }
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

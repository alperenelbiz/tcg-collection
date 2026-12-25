import Testing
@testable import TCGCollection2

struct GridMoveTests {
    private func move(_ from: Int?, _ direction: GridMove.Direction, count: Int = 10) -> Int? {
        GridMove.index(from: from, count: count, columns: 4, direction)
    }

    @Test func theFirstMoveSelectsTheFirstCell() {
        #expect(move(nil, .right) == 0)
        #expect(move(nil, .down) == 0)
        #expect(move(0, .right, count: 0) == nil)
        #expect(move(nil, .right, count: 0) == nil)
    }

    @Test func sidewaysMovesRunThroughTheRows() {
        #expect(move(3, .right) == 4)
        #expect(move(4, .left) == 3)
        #expect(move(0, .left) == 0)
        #expect(move(9, .right) == 9)
    }

    @Test func upAndDownKeepTheColumn() {
        #expect(move(5, .up) == 1)
        #expect(move(1, .up) == 1)
        #expect(move(5, .down) == 9)
        #expect(move(7, .down) == 9, "the shorter last row: its last cell")
        #expect(move(9, .down) == 9)
    }

    @Test func theColumnsAreThoseOfAnAdaptiveGrid() {
        #expect(GridMove.columns(width: 330, minimum: 150, gap: 16) == 2)
        #expect(GridMove.columns(width: 316, minimum: 150, gap: 16) == 2)
        #expect(GridMove.columns(width: 315, minimum: 150, gap: 16) == 1)
        #expect(GridMove.columns(width: 100, minimum: 150, gap: 16) == 1)
        // 900 pt window, panel open: 318 pt with the overlay scroll bar, 301 pt with a mouse's.
        #expect(GridMove.minimum(width: 318, least: 150, tight: 130, gap: 16) == 150)
        #expect(GridMove.minimum(width: 301, least: 150, tight: 130, gap: 16) == 130)
        #expect(GridMove.minimum(width: 260, least: 150, tight: 130, gap: 16) == 150)
        #expect(GridMove.minimum(width: 638, least: 150, tight: 130, gap: 16) == 150)
    }

    /// A deck's groups, 4 columns: 0–5 (two rows), none, 6–7, 8–12 (two rows).
    @Test func upAndDownCrossTheGroupsOfADeck() {
        func move(_ from: Int, _ direction: GridMove.Direction) -> Int? {
            GridMove.index(from: from, groups: [6, 0, 2, 5], columns: 4, direction)
        }
        #expect(move(1, .down) == 5)
        #expect(move(3, .down) == 5, "the group's own shorter last row first")
        #expect(move(5, .down) == 7)
        #expect(move(4, .down) == 6)
        #expect(move(7, .down) == 9)
        #expect(move(12, .down) == 12)
        #expect(move(9, .up) == 7)
        #expect(move(11, .up) == 7, "a shorter row above: its last cell")
        #expect(move(7, .up) == 5)
        #expect(move(6, .up) == 4)
        #expect(move(2, .up) == 2)
        #expect(move(5, .right) == 6)
        #expect(move(6, .left) == 5)
    }

    /// The selected cell is gone (counted down to 0): on to the card that took its place, or back to the one before.
    @Test func aMoveGoesOnFromTheLostCell() {
        #expect(GridMove.index(fromLost: 2, count: 5, .right) == 2)
        #expect(GridMove.index(fromLost: 2, count: 5, .down) == 2)
        #expect(GridMove.index(fromLost: 2, count: 5, .left) == 1)
        #expect(GridMove.index(fromLost: 2, count: 5, .up) == 1)
        #expect(GridMove.index(fromLost: 0, count: 5, .left) == 0)
        #expect(GridMove.index(fromLost: 5, count: 5, .right) == 4, "it was the last one")
        #expect(GridMove.index(fromLost: 0, count: 0, .right) == nil)
    }
}

import CoreGraphics

/// Moving the selection through a gallery with the arrow keys.
nonisolated enum GridMove {
    enum Direction: Sendable { case left, right, up, down }

    /// How many columns an adaptive `GridItem(.adaptive(minimum:), spacing: gap)` makes in `width`; at least 1.
    static func columns(width: CGFloat, minimum: CGFloat, gap: CGFloat) -> Int {
        max(1, Int((width + gap) / (minimum + gap)))
    }

    /// The least width of a column in `width`: `least`, or a little less where that brings a second column. A mouse's scroll
    /// bar takes 17 pt from the list, and beside the panel of a small window one card would fill the page.
    static func minimum(width: CGFloat, least: CGFloat, tight: CGFloat, gap: CGFloat) -> CGFloat {
        columns(width: width, minimum: least, gap: gap) == 1 && columns(width: width, minimum: tight, gap: gap) == 2 ? tight : least
    }

    /// The cell after the move: the first one when none is selected, the same one at an edge, and the last one below a
    /// shorter last row. Nil without cells.
    static func index(from: Int?, count: Int, columns: Int, _ direction: Direction) -> Int? {
        guard count > 0 else { return nil }
        guard let from else { return 0 }
        switch direction {
        case .left: return max(from - 1, 0)
        case .right: return min(from + 1, count - 1)
        case .up: return from >= columns ? from - columns : from
        case .down: return min(from + columns, count - 1)
        }
    }

    /// The move when the selected cell has left the list, from the place where it stood: on to the cell that took its place,
    /// back to the one before.
    static func index(fromLost place: Int, count: Int, _ direction: Direction) -> Int? {
        guard count > 0 else { return nil }
        let onward = direction == .right || direction == .down
        return min(max(onward ? place : place - 1, 0), count - 1)
    }

    /// The same over a page of several grids one above the other (a deck's groups), `groups` their sizes: up from a group's
    /// first row goes to the last row of the group above, down from its last row to the first row of the group below, in
    /// the same column or that row's last cell.
    static func index(from: Int?, groups: [Int], columns: Int, _ direction: Direction) -> Int? {
        let count = groups.reduce(0, +)
        guard let from, direction == .up || direction == .down else {
            return index(from: from, count: count, columns: columns, direction)
        }
        var start = 0
        for (number, size) in groups.enumerated() {
            guard from >= start + size else {
                let place = from - start, column = place % columns
                if direction == .up {
                    if place >= columns { return from - columns }
                    guard let above = groups[..<number].last(where: { $0 > 0 }) else { return from }
                    let lastRow = (above - 1) / columns * columns
                    return start - above + min(lastRow + column, above - 1)
                }
                if place / columns < (size - 1) / columns { return start + min(place + columns, size - 1) }
                guard let below = groups[(number + 1)...].first(where: { $0 > 0 }) else { return start + size - 1 }
                return start + size + min(column, below - 1)
            }
            start += size
        }
        return count > 0 ? count - 1 : nil
    }
}

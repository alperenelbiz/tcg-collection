#if os(macOS)
import CoreGraphics

/// The Mac's deck gallery of the other games: every card whole, in pictures of one size, the headings beside each other where
/// they fit. Pure.
nonisolated enum DeckGrid {
    static let minWidth: CGFloat = 66
    static let maxWidth: CGFloat = 118

    struct Part: Equatable, Sendable {
        let heading: DeckHeading
        let rows: [Range<Int>]
        /// Its place in the band.
        let x: CGFloat
        let width: CGFloat
    }

    struct Layout: Equatable, Sendable {
        /// An upright card.
        let card: CGSize
        /// From top to bottom: the headings that stand beside each other, each with one row, or one heading alone.
        let bands: [[Part]]
        /// The middle of every card, row by row through the whole page.
        let rows: [[CGFloat]]

        /// A Battlefield lies on its side.
        func size(of line: DeckLine) -> CGSize { DeckGrid.size(of: line, card: card) }

        /// The card an arrow key goes to from the card `index` (its place among all cards): left and right in their order, up
        /// and down to the nearest one of the row above or below. The same card at an edge. Only to a card that `canSelect`.
        func next(from index: Int, _ direction: GridMove.Direction, canSelect: (Int) -> Bool = { _ in true }) -> Int {
            var starts: [Int] = [], count = 0
            for row in rows {
                starts.append(count)
                count += row.count
            }
            guard (0..<count).contains(index), let row = starts.lastIndex(where: { $0 <= index }) else { return index }
            switch direction {
            case .left: return (0..<index).last(where: canSelect) ?? index
            case .right: return (index + 1..<count).first(where: canSelect) ?? index
            case .up, .down:
                let middle = rows[row][index - starts[row]]
                let onward = direction == .up ? Array((0..<row).reversed()) : Array(row + 1..<rows.count)
                for other in onward {
                    let cards = rows[other].indices.filter { canSelect(starts[other] + $0) }
                    if let nearest = cards.min(by: { abs(rows[other][$0] - middle) < abs(rows[other][$1] - middle) }) {
                        return starts[other] + nearest
                    }
                }
                return index
            }
        }
    }

    static func isTurned(_ line: DeckLine) -> Bool { line.kind?.flags.contains(CardKind.battlefield) == true }

    /// About how wide the pictures are, by the deck's different cards: a change only at two steps.
    static func targetWidth(cards: Int) -> CGFloat { cards <= 18 ? maxWidth : cards <= 36 ? 90 : minWidth }

    /// `shape`: a card's width to its height. Whole columns of about the target width fill the page's width.
    static func layout(_ headings: [DeckHeading], width: CGFloat, shape: Double) -> Layout {
        let gap = Theme.deckTileGap, target = targetWidth(cards: Set(headings.flatMap(\.lines).map(\.card.cardKey)).count)
        let most = ((width + gap) / (minWidth + gap)).rounded(.down)
        let across = max(min(((width + gap) / (target + gap)).rounded(), most), 1)
        let cardWidth = min(max(((width + gap) / across - gap).rounded(.down), minWidth), maxWidth)
        let card = CGSize(width: cardWidth, height: (cardWidth / shape).rounded())

        var bands: [[Part]] = [], middles: [[CGFloat]] = []
        for heading in headings {
            let widths = heading.lines.map { size(of: $0, card: card).width }, rows = rows(widths, width: width)
            // About the width of its title.
            let title = CGFloat(heading.name.count + 4) * 8
            let own = rows.count > 1 ? width : max(widths.reduce(-gap) { $0 + $1 + gap }, title)
            let beside = bands.last?.last.map { $0.x + $0.width + Theme.deckTileHeadingGap }
            let x = beside.flatMap { $0 + own <= width ? $0 : nil }
            let part = Part(heading: heading, rows: rows, x: x ?? 0, width: own)
            var drawn = rows.map { row in
                var left = part.x
                return row.map { index in
                    defer { left += widths[index] + gap }
                    return left + widths[index] / 2
                }
            }
            if x == nil {
                bands.append([part])
            } else {
                bands[bands.count - 1].append(part)
                middles[middles.count - 1] += drawn.removeFirst()
            }
            middles += drawn
        }
        return Layout(card: card, bands: bands, rows: middles)
    }

    private static func size(of line: DeckLine, card: CGSize) -> CGSize {
        isTurned(line) ? CGSize(width: card.height, height: card.width) : card
    }

    private static func rows(_ widths: [CGFloat], width: CGFloat) -> [Range<Int>] {
        var rows: [Range<Int>] = [], start = 0, used: CGFloat = 0
        for (index, next) in widths.enumerated() {
            if index > start, used + Theme.deckTileGap + next > width {
                rows.append(start..<index)
                start = index
            }
            used = index == start ? next : used + Theme.deckTileGap + next
        }
        return widths.isEmpty ? [] : rows + [start..<widths.count]
    }
}
#endif

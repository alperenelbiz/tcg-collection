#if os(macOS)
import CoreGraphics

/// The Mac's deck gallery of a game whose cards have their name at the top (`GameDefinition.titleStrip`): piles, each card's
/// strip on the next one, the last card whole. Pure.
nonisolated enum DeckPiles {
    static let maxCards = 17
    static let minColumnWidth: CGFloat = 130

    struct Pile: Equatable, Identifiable, Sendable {
        let heading: DeckHeading
        let lines: Range<Int>
        /// The heading's first cards are in another pile.
        let isContinued: Bool
        /// A continued pile beside the one before it needs no name.
        let isNamed: Bool
        /// Of its heading in the page.
        let top: CGFloat
        /// The place of its first card among all cards.
        let start: Int

        var id: String { "\(heading.id)|\(lines.lowerBound)" }
        /// Its cards among all cards.
        var cards: Range<Int> { start..<start + lines.count }
    }

    struct Layout: Equatable, Sendable {
        let columnWidth: CGFloat
        let card: CGSize
        /// What is seen of a covered card.
        let strip: CGFloat
        var columns: [[Pile]]

        /// The top in the page of the pile's card `index`, counted in the pile.
        func top(of index: Int, in pile: Pile) -> CGFloat { pile.top + Theme.deckGalleryHeading + CGFloat(index) * strip }

        /// The card an arrow key goes to from the card `index`: up and down along the pile, then along the column to the next
        /// one; left and right to the card at the same height in the column beside it. The same card at an edge. Only to a card
        /// that `canSelect`: a column without one is passed over.
        func next(from index: Int, _ direction: GridMove.Direction, canSelect: (Int) -> Bool = { _ in true }) -> Int {
            guard let column = columns.firstIndex(where: { $0.contains { $0.cards.contains(index) } }) else { return index }
            let cards = columns[column].flatMap(\.cards), place = cards.firstIndex(of: index) ?? 0
            switch direction {
            case .up: return cards[..<place].last(where: canSelect) ?? index
            case .down: return cards[(place + 1)...].first(where: canSelect) ?? index
            case .left, .right:
                guard let pile = columns[column].first(where: { $0.cards.contains(index) }) else { return index }
                // Its title: of a whole card too.
                let height = top(of: index - pile.start, in: pile) + strip / 2
                func distance(_ other: Int, in pile: Pile) -> CGFloat {
                    let top = top(of: other - pile.start, in: pile), bottom = top + (other == pile.cards.last ? card.height : strip)
                    return max(top - height, height - bottom, 0)
                }
                let onward = direction == .left ? Array(columns[..<column].reversed()) : Array(columns[(column + 1)...])
                for piles in onward {
                    let cards = piles.flatMap { pile in pile.cards.filter(canSelect).map { (card: $0, distance: distance($0, in: pile)) } }
                    if let nearest = cards.min(by: { $0.distance < $1.distance }) { return nearest.card }
                }
                return index
            }
        }
    }

    /// Each pile goes to the shortest column so far, the left one of equal ones. `shape`: a card's width to its height;
    /// `strip`: in parts of its height.
    static func columns(_ headings: [DeckHeading], width: CGFloat, shape: Double, strip: Double) -> Layout {
        let count = max(Int((width + Theme.deckPileColumnGap) / (minColumnWidth + Theme.deckPileColumnGap)), 2)
        let columnWidth = max((width - Theme.deckPileColumnGap * CGFloat(count - 1)) / CGFloat(count), 1).rounded(.down)
        let card = CGSize(width: columnWidth, height: (columnWidth / shape).rounded())
        var layout = Layout(columnWidth: columnWidth, card: card, strip: (card.height * strip).rounded(), columns: Array(repeating: [], count: count))
        var heights = Array(repeating: CGFloat(0), count: count)
        var first = 0
        for heading in headings {
            var before: (column: Int, top: CGFloat)?
            for start in stride(from: 0, to: heading.lines.count, by: maxCards) {
                let lines = start..<min(start + maxCards, heading.lines.count)
                let column = heights.indices.min { heights[$0] < heights[$1] } ?? 0, top = heights[column]
                let isBeside = before.map { $0.column + 1 == column && $0.top == top } ?? false
                let pile = Pile(heading: heading, lines: lines, isContinued: start > 0, isNamed: !isBeside, top: top, start: first + start)
                layout.columns[column].append(pile)
                heights[column] = layout.top(of: lines.count - 1, in: pile) + card.height + Theme.deckPileGap
                before = (column, top)
            }
            first += heading.lines.count
        }
        return layout
    }
}
#endif

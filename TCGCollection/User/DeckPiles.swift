import CoreGraphics

/// The Mac's deck gallery of a game whose cards have their name at the top (`GameDefinition.titleStrip`): piles, each card's
/// strip on the next one, the last card whole. Pure.
nonisolated enum DeckPiles {
    static let maxCards = 17
    static let minColumnWidth: CGFloat = 130
    static let gap: CGFloat = 12
    /// A heading with the space under it, and the space between a pile and the heading of the next one.
    static let headingHeight: CGFloat = 28
    static let pileGap: CGFloat = 20

    struct Pile: Equatable, Identifiable, Sendable {
        let heading: DeckHeading
        let lines: Range<Int>
        /// The heading's first cards are in another pile.
        let isContinued: Bool
        /// A continued pile beside the one before it needs no name.
        let isNamed: Bool
        /// Of its heading in the page.
        let top: CGFloat

        var id: String { "\(heading.id)|\(lines.lowerBound)" }
    }

    struct Layout: Equatable, Sendable {
        let columnWidth: CGFloat
        let card: CGSize
        /// What is seen of a covered card.
        let strip: CGFloat
        var columns: [[Pile]]

        /// The top in the page of the pile's card `index`, counted in the pile.
        func top(of index: Int, in pile: Pile) -> CGFloat { pile.top + headingHeight + CGFloat(index) * strip }
    }

    /// Each pile goes to the shortest column so far, the left one of equal ones. `strip`: in parts of a card's height.
    static func columns(_ headings: [DeckHeading], width: CGFloat, strip: Double) -> Layout {
        let count = max(Int((width + gap) / (minColumnWidth + gap)), 2)
        let columnWidth = max((width - gap * CGFloat(count - 1)) / CGFloat(count), 1).rounded(.down)
        let card = CGSize(width: columnWidth, height: (columnWidth * 88 / 63).rounded())
        var layout = Layout(columnWidth: columnWidth, card: card, strip: (card.height * strip).rounded(), columns: Array(repeating: [], count: count))
        var heights = Array(repeating: CGFloat(0), count: count)
        for heading in headings {
            var before: (column: Int, top: CGFloat)?
            for start in stride(from: 0, to: heading.lines.count, by: maxCards) {
                let lines = start..<min(start + maxCards, heading.lines.count)
                let column = heights.indices.min { heights[$0] < heights[$1] } ?? 0, top = heights[column]
                let isBeside = before.map { $0.column + 1 == column && $0.top == top } ?? false
                let pile = Pile(heading: heading, lines: lines, isContinued: start > 0, isNamed: !isBeside, top: top)
                layout.columns[column].append(pile)
                heights[column] = layout.top(of: lines.count - 1, in: pile) + card.height + pileGap
                before = (column, top)
            }
        }
        return layout
    }
}

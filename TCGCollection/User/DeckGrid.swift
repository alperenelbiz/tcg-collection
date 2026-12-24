import CoreGraphics

/// The Mac's deck gallery of the other games: every card whole, in pictures of one size, the headings beside each other where
/// they fit. Pure.
nonisolated enum DeckGrid {
    static let minWidth: CGFloat = 66
    static let maxWidth: CGFloat = 118
    static let gap: CGFloat = 10
    /// Between two headings beside each other.
    static let headingGap: CGFloat = 22
    static let rowGap: CGFloat = 14
    static let headingHeight = DeckPiles.headingHeight

    struct Part: Equatable, Sendable {
        let heading: DeckHeading
        let rows: [Range<Int>]
    }

    struct Layout: Equatable, Sendable {
        /// An upright card.
        let card: CGSize
        /// The cards in a full row.
        let columns: Int
        /// From top to bottom: the headings that stand beside each other, each with one row, or one heading alone.
        let bands: [[Part]]

        /// The cards of each band, for the arrow keys.
        var groups: [Int] { bands.map { $0.reduce(0) { $0 + $1.heading.lines.count } } }

        var height: CGFloat {
            bands.reduce(-rowGap) { height, band in
                height + rowGap + headingHeight + (band.map { part in
                    part.rows.reduce(-rowGap) { $0 + rowGap + (part.heading.lines[$1].map { size(of: $0).height }.max() ?? 0) }
                }.max() ?? 0)
            }
        }

        /// A Battlefield lies on its side.
        func size(of line: DeckLine) -> CGSize { DeckGrid.size(of: line, card: card) }
    }

    static func isTurned(_ line: DeckLine) -> Bool { line.kind?.flags.contains(CardKind.battlefield) == true }

    /// `page`: the room for the cards; `shape`: a card's width to its height. The largest pictures with which the whole deck is
    /// seen at once, their full rows as wide as the page; the smallest where it has to scroll anyway.
    static func layout(_ headings: [DeckHeading], page: CGSize, shape: CGFloat) -> Layout {
        func columns(_ cardWidth: CGFloat) -> Int { max(Int((page.width + gap) / (cardWidth + gap)), 1) }
        let least = columns(maxWidth), most = columns(minWidth)
        for across in least..<most {
            let layout = layout(headings, across: across, width: page.width, shape: shape)
            if layout.height <= page.height { return layout }
        }
        return layout(headings, across: most, width: page.width, shape: shape)
    }

    private static func layout(_ headings: [DeckHeading], across: Int, width: CGFloat, shape: CGFloat) -> Layout {
        let cardWidth = min(max(((width + gap) / CGFloat(across) - gap).rounded(.down), minWidth), maxWidth)
        let card = CGSize(width: cardWidth, height: (cardWidth / shape).rounded())

        var bands: [[Part]] = [], used: CGFloat = 0
        for heading in headings {
            let widths = heading.lines.map { size(of: $0, card: card).width }, rows = rows(widths, width: width)
            // About the width of its title.
            let title = CGFloat(heading.name.count + 4) * 8
            let own = rows.count > 1 ? width : max(widths.reduce(-gap) { $0 + $1 + gap }, title)
            let part = Part(heading: heading, rows: rows)
            if !bands.isEmpty, used + headingGap + own <= width {
                bands[bands.count - 1].append(part)
                used += headingGap + own
            } else {
                bands.append([part])
                used = own
            }
        }
        return Layout(card: card, columns: across, bands: bands)
    }

    private static func size(of line: DeckLine, card: CGSize) -> CGSize {
        isTurned(line) ? CGSize(width: card.height, height: card.width) : card
    }

    private static func rows(_ widths: [CGFloat], width: CGFloat) -> [Range<Int>] {
        var rows: [Range<Int>] = [], start = 0, used: CGFloat = 0
        for (index, next) in widths.enumerated() {
            if index > start, used + gap + next > width {
                rows.append(start..<index)
                start = index
            }
            used = index == start ? next : used + gap + next
        }
        return widths.isEmpty ? [] : rows + [start..<widths.count]
    }
}

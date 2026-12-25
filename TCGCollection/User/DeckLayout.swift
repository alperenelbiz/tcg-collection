import CoreGraphics

/// How the Mac's deck page shares its width between the card search and the deck. Pure. The page measures what it has and
/// asks here: nothing in it asks for more, so the window never grows for it.
///
/// What yields first in a narrower page: the deck's columns, then the search pane down to `searchMinWidth`; with less than
/// both panes need, the deck has the page and the search opens over it. The card panel never closes by itself.
nonisolated enum DeckLayout {
    /// Two columns of results.
    static let searchMinWidth: CGFloat = 280
    /// One column of rows with their count controls.
    static let deckMinWidth: CGFloat = 300
    static let dividerWidth: CGFloat = 1
    /// The search in a page whose divider was never moved: this part of it, up to three columns of results.
    static let searchPart: CGFloat = 0.46
    static let searchFirstWidth: CGFloat = 396
    /// Room for a count, about 20 letters, the marks and the price; a 1,440 pt window has three beside the card panel.
    static let columnMinWidth: CGFloat = 270
    static let columnGap: CGFloat = 24
    static let maxColumns = 3
    /// A heading of this many rows is never cut, and at least so many rows of a longer one stand on each side of a cut.
    static let shortHeading = 6
    static let leastRows = 3

    enum Panes: Equatable, Sendable {
        case both(searchWidth: CGFloat)
        case deck
        /// The search lies over the deck.
        case search
    }

    static func hasRoomForBoth(_ width: CGFloat) -> Bool { width >= searchMinWidth + dividerWidth + deckMinWidth }

    /// `open`: the search is wanted beside the deck. `over`: it was opened where there was no room for that.
    /// `searchWidth`: where the divider was left; nil when it was never moved.
    static func panes(width: CGFloat, open: Bool, over: Bool, searchWidth: CGFloat?) -> Panes {
        guard hasRoomForBoth(width) else { return over ? .search : .deck }
        return open || over ? .both(searchWidth: clamped(searchWidth ?? min(width * searchPart, searchFirstWidth), in: width)) : .deck
    }

    /// The divider's place, so that both panes keep their smallest width.
    static func clamped(_ searchWidth: CGFloat, in width: CGFloat) -> CGFloat {
        max(searchMinWidth, min(searchWidth, width - dividerWidth - deckMinWidth)).rounded()
    }

    struct Deck: Equatable, Sendable {
        let columns: Int
        let columnWidth: CGFloat
    }

    /// The rows' columns in `width` (inside the pane's margins).
    static func deck(width: CGFloat) -> Deck {
        let width = max(width, 0)
        let columns = min(max(Int((width + columnGap) / (columnMinWidth + columnGap)), 1), maxColumns)
        return Deck(columns: columns, columnWidth: (width - columnGap * CGFloat(columns - 1)) / CGFloat(columns))
    }

    /// The headings with their rows in at most `columns` columns, in their order, the tallest column as short as it can be;
    /// the first columns are filled first. One that goes on in the next column has its name there too ("…, continued"); where
    /// it may be cut: `shortHeading`, `leastRows`.
    static func runs(_ headings: [DeckHeading], folded: Set<String>, columns: Int) -> [[DeckRun]] {
        guard !headings.isEmpty else { return [] }
        let row = Int(Theme.deckRowHeight), title = Int(Theme.deckHeadingHeight), gap = Int(Theme.deckHeadingGap)
        let items = headings.map { (heading: $0, lines: folded.contains($0.id) ? 0 : $0.lines.count) }
        /// In points.
        func fill(_ limit: Int) -> [[DeckRun]] {
            var result: [[DeckRun]] = [[]], height = 0
            for item in items {
                var drawn = 0
                repeat {
                    let left = item.lines - drawn
                    var top = height == 0 ? 0 : height + gap
                    var next = rows(left, of: item.lines, room: (limit - top - title) / row, fits: top + title <= limit)
                    if next == nil {
                        result.append([])
                        top = 0
                        next = rows(left, of: item.lines, room: (limit - title) / row, fits: true)
                    }
                    let end = drawn + (next ?? left)
                    result[result.count - 1].append(DeckRun(heading: item.heading, lines: drawn..<end, isContinued: drawn > 0))
                    height = top + title + (end - drawn) * row
                    drawn = end
                } while drawn < item.lines
            }
            return result
        }
        // What is left of a cut heading and cannot be cut again must fit in a column: then the furthest cut is the best one.
        let leftover = 2 * leastRows - 1
        var low = items.map { title + ($0.lines > shortHeading ? leftover : $0.lines) * row }.max() ?? 0
        var high = items.reduce(-gap) { $0 + gap + title + $1.lines * row }
        while low < high {
            let middle = (low + high) / 2
            if fill(middle).count <= max(columns, 1) { high = middle } else { low = middle + 1 }
        }
        return fill(low)
    }

    /// The card an arrow key goes to from `shown[index]` (`DeckArrange.shown`): up and down in the list's order, left and right
    /// to the nearest row of the column beside it. The same card at an edge. Only to a card that `canSelect`.
    static func next(from index: Int, _ direction: GridMove.Direction, shown: [DeckLine], runs: [[DeckRun]],
                     canSelect: (Int) -> Bool = { _ in true }) -> Int {
        switch direction {
        case .up: return shown[..<index].indices.last(where: canSelect) ?? index
        case .down: return shown[(index + 1)...].indices.first(where: canSelect) ?? index
        case .left, .right: break
        }
        let places = Dictionary(shown.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        var from: (column: Int, y: CGFloat)?
        let columns = runs.enumerated().map { column, runs in
            var y: CGFloat = 0, cards: [(card: Int, y: CGFloat)] = []
            for run in runs {
                // Folded away, the selected card counts as its heading.
                if run.lines.isEmpty, run.heading.lines.contains(where: { $0.id == shown[index].id }) {
                    from = (column, y + (Theme.deckHeadingHeight - Theme.deckRowHeight) / 2)
                }
                y += Theme.deckHeadingHeight
                for line in run.heading.lines[run.lines] {
                    if let card = places[line.id] {
                        if card == index { from = (column, y) }
                        cards.append((card, y))
                    }
                    y += Theme.deckRowHeight
                }
                y += Theme.deckHeadingGap
            }
            return cards.filter { canSelect($0.card) }
        }
        guard let from else { return index }
        let onward = direction == .left ? Array(columns[..<from.column].reversed()) : Array(columns[(from.column + 1)...])
        return onward.first { !$0.isEmpty }?.min { abs($0.y - from.y) < abs($1.y - from.y) }?.card ?? index
    }

    /// How many of the `left` rows of a heading of `lines` go into a column with room for `room`; nil: none may.
    private static func rows(_ left: Int, of lines: Int, room: Int, fits: Bool) -> Int? {
        guard fits else { return nil }
        if left <= room { return left }
        let cut = min(room, left - leastRows)
        return lines > shortHeading && cut >= leastRows ? cut : nil
    }
}

/// A part of a heading in one column: `lines` of it (none when it is folded), under its name, or under "…, continued".
nonisolated struct DeckRun: Identifiable, Equatable, Sendable {
    let heading: DeckHeading
    let lines: Range<Int>
    let isContinued: Bool

    /// Its own in a column, wherever the heading is cut.
    var id: String { isContinued ? "\(heading.id)|continued" : heading.id }
}

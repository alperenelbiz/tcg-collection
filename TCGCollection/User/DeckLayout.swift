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
    /// The search's part of a page whose divider was never moved.
    static let searchPart: CGFloat = 0.46
    /// Room for a count, about 20 letters, the marks and the price; a 1,440 pt window has three beside the card panel.
    static let columnMinWidth: CGFloat = 270
    static let columnGap: CGFloat = 24
    static let maxColumns = 3
    /// A heading of this many cards is short: it is not cut where that costs few rows (`runs`).
    static let shortHeading = 6
    static let rowsForAWholeHeading = 3

    enum Panes: Equatable, Sendable {
        case both(searchWidth: CGFloat)
        case deck
        /// The search lies over the deck.
        case search
    }

    static func hasRoomForBoth(_ width: CGFloat) -> Bool { width >= searchMinWidth + dividerWidth + deckMinWidth }

    /// `open`: the search is wanted beside the deck (a preference). `over`: it was opened where there was no room for that.
    /// `searchWidth`: where the divider was left; nil when it was never moved.
    static func panes(width: CGFloat, open: Bool, over: Bool, searchWidth: CGFloat?) -> Panes {
        guard hasRoomForBoth(width) else { return over ? .search : .deck }
        return open || over ? .both(searchWidth: clamped(searchWidth ?? width * searchPart, in: width)) : .deck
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
    /// the first columns are filled first. A heading stays with its first line; one that goes on in the next column has its
    /// name there too ("…, continued"). A short heading is cut only where the tallest column would else be more than
    /// `rowsForAWholeHeading` rows taller than it has to be.
    static func runs(_ headings: [DeckHeading], folded: Set<String>, columns: Int) -> [[DeckRun]] {
        guard !headings.isEmpty else { return [] }
        let count = { (heading: DeckHeading) in folded.contains(heading.id) ? 0 : heading.lines.count }
        var whole: Set<String> = [], refused: Set<String> = []
        var best = shortest(headings, count: count, whole: whole, columns: columns)
        let limit = best.height + rowsForAWholeHeading * row
        while let cut = best.runs.joined().first(where: {
            $0.isContinued && count($0.heading) <= shortHeading && !refused.contains($0.heading.id)
        })?.heading.id {
            let next = shortest(headings, count: count, whole: whole.union([cut]), columns: columns)
            if next.height <= limit {
                whole.insert(cut)
                best = next
            } else {
                refused.insert(cut)
            }
        }
        return best.runs
    }

    private static let row = Int(Theme.deckRowHeight), title = Int(Theme.deckHeadingHeight), gap = Int(Theme.deckHeadingGap)

    /// The shortest limit (in points) that needs no more than `columns` columns, and the runs under it. No heading in
    /// `whole` is cut.
    private static func shortest(_ headings: [DeckHeading], count: (DeckHeading) -> Int, whole: Set<String>,
                                 columns: Int) -> (height: Int, runs: [[DeckRun]]) {
        // `least`: the lines that stay with their heading.
        let items = headings.map { heading in
            let lines = count(heading)
            return (heading: heading, lines: lines, least: whole.contains(heading.id) ? lines : min(lines, 1))
        }
        func fill(_ limit: Int) -> [[DeckRun]] {
            var result: [[DeckRun]] = [[]], height = 0
            for item in items {
                var drawn = 0
                repeat {
                    var top = height == 0 ? 0 : height + gap
                    if height > 0, top + title + item.least * row > limit {
                        result.append([])
                        top = 0
                    }
                    let next = min(item.lines, drawn + (limit - top - title) / row)
                    result[result.count - 1].append(DeckRun(heading: item.heading, lines: drawn..<next, isContinued: drawn > 0))
                    height = top + title + (next - drawn) * row
                    drawn = next
                } while drawn < item.lines
            }
            return result
        }
        var low = items.map { title + $0.least * row }.max() ?? 0
        var high = items.reduce(-gap) { $0 + gap + title + $1.lines * row }
        while low < high {
            let middle = (low + high) / 2
            if fill(middle).count <= max(columns, 1) { high = middle } else { low = middle + 1 }
        }
        return (low, fill(low))
    }
}

/// A part of a heading in one column: `lines` of it (none when it is folded), under its name, or under "…, continued".
nonisolated struct DeckRun: Identifiable, Equatable, Sendable {
    let heading: DeckHeading
    let lines: Range<Int>
    let isContinued: Bool

    var id: String { "\(heading.id)|\(lines.lowerBound)" }
}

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
    /// So that a 1,280 pt window with the sidebar has three beside the picture.
    static let columnMinWidth: CGFloat = 232
    static let columnGap: CGFloat = 24
    static let maxColumns = 3
    static let pictureWidth: CGFloat = 230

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
        let showsPicture: Bool
    }

    /// The rows' columns in `width` (inside the pane's margins). The large picture: only without the search beside the deck,
    /// and where at least one column fits next to it.
    static func deck(width: CGFloat, searchHidden: Bool) -> Deck {
        let rest = width - pictureWidth - columnGap
        let showsPicture = searchHidden && rest >= columnMinWidth
        let room = max(showsPicture ? rest : width, 0)
        let columns = min(max(Int((room + columnGap) / (columnMinWidth + columnGap)), 1), maxColumns)
        return Deck(columns: columns, columnWidth: (room - columnGap * CGFloat(columns - 1)) / CGFloat(columns),
                    showsPicture: showsPicture)
    }

    /// `heights` of blocks one after the other, cut into at most `columns` runs in their order, the tallest run as short as
    /// it can be; the first columns are filled first.
    static func split(_ heights: [CGFloat], columns: Int) -> [Range<Int>] {
        guard !heights.isEmpty else { return [] }
        func fill(_ limit: CGFloat) -> [Range<Int>] {
            var runs: [Range<Int>] = [], start = 0, height: CGFloat = 0
            for (index, next) in heights.enumerated() {
                if index > start, height + next > limit {
                    runs.append(start..<index)
                    start = index
                    height = 0
                }
                height += next
            }
            return runs + [start..<heights.count]
        }
        // The best limit is the height of some run.
        var limits: Set<CGFloat> = []
        for start in heights.indices {
            var height: CGFloat = 0
            for next in heights[start...] {
                height += next
                limits.insert(height)
            }
        }
        let tallest = heights.max() ?? 0
        for limit in limits.sorted() where limit >= tallest {
            let runs = fill(limit)
            if runs.count <= max(columns, 1) { return runs }
        }
        return [0..<heights.count]
    }

    /// The headings with their rows in at most `columns` columns, in their order, the tallest column as short as it can be;
    /// the first columns are filled first. A heading and each line are one row; a heading stays with its first line, and one
    /// that goes on in the next column takes a row there too ("…, continued").
    static func runs(_ headings: [DeckHeading], folded: Set<String>, columns: Int) -> [[DeckRun]] {
        guard !headings.isEmpty else { return [] }
        let items = headings.map { (heading: $0, lines: folded.contains($0.id) ? 0 : $0.lines.count) }
        func fill(_ limit: Int) -> [[DeckRun]] {
            var result: [[DeckRun]] = [[]], rows = 0
            for item in items {
                var drawn = 0
                repeat {
                    if rows > 0, rows + min(item.lines, 1) + 1 > limit {
                        result.append([])
                        rows = 0
                    }
                    let next = min(item.lines, drawn + limit - rows - 1)
                    result[result.count - 1].append(DeckRun(heading: item.heading, lines: drawn..<next, isContinued: drawn > 0))
                    rows += 1 + next - drawn
                    drawn = next
                } while drawn < item.lines
            }
            return result
        }
        // The smallest limit that needs no more columns than there are.
        var low = items.contains { $0.lines > 0 } ? 2 : 1
        var high = items.reduce(0) { $0 + 1 + $1.lines }
        while low < high {
            let middle = (low + high) / 2
            if fill(middle).count <= max(columns, 1) { high = middle } else { low = middle + 1 }
        }
        return fill(low)
    }

    /// The card of the large picture: under the pointer, else the selected one, else the one shown last, else the first.
    /// Each only while the deck has it.
    static func pictured(hovered: String?, selected: String?, last: String?, in lines: [String]) -> String? {
        let there = Set(lines)
        return [hovered, selected, last].compactMap { $0 }.first { there.contains($0) } ?? lines.first
    }
}

/// A part of a heading in one column: `lines` of it (none when it is folded), under its name, or under "…, continued".
nonisolated struct DeckRun: Equatable, Sendable {
    let heading: DeckHeading
    let lines: Range<Int>
    let isContinued: Bool
}

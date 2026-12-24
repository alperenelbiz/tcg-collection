import Foundation
#if os(macOS)
import AppKit
#endif

/// What the headings of the deck page are: the card types of the main section, or the sections alone. Kept as
/// `DeckViewMode` is: one choice for every deck, on this device.
nonisolated enum DeckGrouping: String, Sendable, CaseIterable {
    case type, none

    static let key = "deckGrouping"

    init(stored: String?) { self = stored.flatMap(Self.init(rawValue:)) ?? .type }

    var title: String { self == .type ? "Type" : "None" }
}

/// The order of the cards under a heading. In a game without costs `cost` is the order by name.
nonisolated enum DeckSort: String, Sendable, CaseIterable {
    case name, price, cost

    static let key = "deckSort"

    init(stored: String?) { self = stored.flatMap(Self.init(rawValue:)) ?? .name }

    /// "Cost" only in a game whose cards have one in the catalog.
    static func offered(game: String) -> [DeckSort] { CardMarks.hasCosts(game: game) ? allCases : [.name, .price] }

    /// The order a deck of `game` has with this choice.
    func shown(game: String) -> DeckSort { Self.offered(game: game).contains(self) ? self : .name }

    var title: String {
        switch self {
        case .name: "Name"
        case .price: "Price"
        case .cost: "Cost"
        }
    }
}

/// A heading of the deck page with its cards: a section (`id` is the section's), or a card type of the main section
/// (`<section>|<type>`).
nonisolated struct DeckHeading: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    /// The copies under it.
    let count: Int
    /// Every copy at the price in its row; nil when no card has one.
    let worth: Double?
    let lines: [DeckLine]
}

/// Where a line of the deck stands.
nonisolated struct DeckPlace: Equatable, Sendable {
    let heading: String
    let count: Int
    /// The catalog has said what it is; else it waits under "Other".
    let isKnown: Bool
}

/// What the deck page lists, and in which order. Pure.
nonisolated enum DeckArrange {
    /// Only headings with cards, in the order of `sections` (the format's, then those it lacks).
    static func headings(_ sections: [DeckSectionView], game: GameDefinition, format: DeckFormat, grouping: DeckGrouping,
                         sort: DeckSort) -> [DeckHeading] {
        let main = game.mainSection(format)
        return sections.flatMap { view -> [DeckHeading] in
            if grouping == .type, view.id == main {
                return view.groups.compactMap { group in
                    heading("\(view.id)|\(group.name)", group.name, group.lines, game: game, sort: sort)
                }
            }
            return [heading(view.id, view.section.name, view.groups.flatMap(\.lines), game: game, sort: sort)].compactMap { $0 }
        }
    }

    /// The cards on show, for the arrow keys; the `selected` one (`DeckLine.id`) also under a folded heading, so the arrows
    /// go on from there.
    static func shown(_ headings: [DeckHeading], folded: Set<String>, selected: String? = nil) -> [DeckLine] {
        headings.flatMap { heading in
            folded.contains(heading.id) ? heading.lines.filter { $0.id == selected } : heading.lines
        }
    }

    /// The headings with a missing card.
    static func missing(_ headings: [DeckHeading]) -> Set<String> {
        Set(headings.filter { $0.lines.contains { $0.missing > 0 } }.map(\.id))
    }

    static func places(_ headings: [DeckHeading]) -> [String: DeckPlace] {
        Dictionary(headings.flatMap { heading in
            heading.lines.map { ($0.id, DeckPlace(heading: heading.id, count: $0.card.count, isKnown: $0.shown != nil)) }
        }, uniquingKeysWith: { first, _ in first })
    }

    /// The headings to open after a change of the deck: those of a new card, of one with more copies, and of one the catalog
    /// has just put in its group. None for a deck read for the first time (`old` nil).
    static func opened(from old: [String: DeckPlace]?, to new: [String: DeckPlace]) -> Set<String> {
        guard let old else { return [] }
        return Set(new.compactMap { id, place in
            guard let before = old[id] else { return place.heading }
            let isPlaced = !before.isKnown && place.isKnown && before.heading != place.heading
            return place.count > before.count || isPlaced ? place.heading : nil
        })
    }

    #if os(macOS)
    /// A text as wide as the widest price of the column: that one with a 0 for every digit, which are all as wide.
    static func widestPrice(_ headings: [DeckHeading]) -> String {
        let shapes = Set(headings.lazy.flatMap(\.lines).map { line in
            String(DeckPage.columnPrice(line).map { $0.isNumber ? "0" : $0 })
        })
        let font = NSFont.monospacedDigitSystemFont(ofSize: Theme.bodySize, weight: .semibold)
        return shapes.map { (text: $0, width: ($0 as NSString).size(withAttributes: [.font: font]).width) }.max { $0.width < $1.width }?.text ?? ""
    }
    #endif

    private static func heading(_ id: String, _ name: String, _ lines: [DeckLine], game: GameDefinition, sort: DeckSort) -> DeckHeading? {
        guard !lines.isEmpty else { return nil }
        let amounts = lines.compactMap { line in line.shownPrice.map { $0.amount * Double(line.card.count) } }
        return DeckHeading(id: id, name: name, count: lines.reduce(0) { $0 + $1.card.count },
                           worth: amounts.isEmpty ? nil : amounts.reduce(0, +), lines: sorted(lines, game: game, by: sort))
    }

    private static func sorted(_ lines: [DeckLine], game: GameDefinition, by sort: DeckSort) -> [DeckLine] {
        // The lowest first, no value last.
        func value(_ line: DeckLine) -> Double {
            switch sort {
            case .name: 0
            case .price: line.shownPrice.map { -$0.amount } ?? .infinity
            case .cost: line.shown.flatMap { CardMarks.cost($0, game: game) }.map(Double.init) ?? .infinity
            }
        }
        return lines.enumerated().map { (value: value($0.element), index: $0.offset, line: $0.element) }.sorted { a, b in
            guard a.value == b.value else { return a.value < b.value }
            let names = DeckMaths.nameOrder(a.line, b.line)
            return names == .orderedSame ? a.index < b.index : names == .orderedAscending
        }.map(\.line)
    }
}

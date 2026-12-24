import Foundation

/// What a button of the deck summary looks at: the other cards of the deck are then faded.
nonisolated enum DeckFocus: Hashable, Sendable {
    case missing
    /// The cards of one type (`CardKind.group`) in the format's main section.
    case type(String)
    /// Every card of another section.
    case section(String)

    /// The end of the button's identifier: `deck-focus-<this>`.
    var id: String {
        switch self {
        case .missing: "missing"
        case .type(let name): "type-\(name)"
        case .section(let id): "section-\(id)"
        }
    }
}

/// The deck summary of both platforms: how full the deck is, what it costs, what is missing, and the buttons that look at a
/// part of it. Made from the deck page's sections (all of them, not the searched ones), whose missing copies already follow
/// the shared copies (`DeckNeeds`). Pure.
nonisolated struct DeckSummary: Equatable, Sendable {
    /// A section's count against its size: "Runes", 13, "of 12 · 1 too many".
    struct Goal: Equatable, Sendable, Identifiable {
        let id: String
        let name: String
        let count: Int
        let text: String
    }

    struct FocusButton: Equatable, Sendable, Identifiable {
        let focus: DeckFocus
        let name: String
        let count: Int
        var id: DeckFocus { focus }
    }

    /// The large number, and what follows it. A format with one size to reach (Commander, Constructed, Yu-Gi-Oh!'s Main
    /// Deck) says that one; a format with several (Riftbound, Cyberpunk) counts all cards: "49", "cards · 7 to go".
    let count: Int
    let text: String
    /// Every card of the deck, whatever its section.
    let cards: Int
    /// How much of the needed cards is there, 0 to 1. A section beyond its size fills no other one.
    let progress: Double
    /// Section by section: every size of a format with several, and the sections nobody has to fill (Side Deck) once they
    /// hold a card.
    let parts: [Goal]
    /// "$82.37"; nil when no card has a price or the catalog still downloads.
    let price: String?
    /// "+ 2 without a price", beside `price`.
    let priceNote: String?
    let missing: Int
    /// "$36.10"; nil when no missing card has a price.
    let missingCost: String?
    /// "3 missing · $36.10"; nil when nothing is missing. Always said by the "Missing" button.
    let missingText: String?
    /// One per card type of the main section and one per other section, in the format's order, only with cards. Every card
    /// of the deck is in exactly one, so the counts add up to the deck.
    let buttons: [FocusButton]
    /// The rule warnings of the sections, each with its section's name. The deck page has them beside its section titles.
    let warnings: [String]
    /// Those of too many copies: the sizes are the counts' ("of 40 · 2 too many").
    let copyWarnings: [String]
    /// All of it as one sentence, for VoiceOver.
    let sentence: String
    private let mainSection: String

    init(sections: [DeckSectionView], format: DeckFormat, game: GameDefinition, showsWorth: Bool = true) {
        let main = game.mainSection(format)
        let numbers = DeckMaths.numbers(sections)
        let sizes = Self.sizes(sections, format: format)
        let needed = sizes.filter { !$0.isOptional && !$0.isInner }
        let toGo = needed.reduce(0) { $0 + $1.toGo }
        if needed.count == 1, let only = needed.first {
            count = only.count
            text = only.text(saysToGo: true)
            // With 100 cards and no commander the number alone would look right.
            parts = sizes.filter { $0.isInner ? $0.isBroken : $0.isOptional && $0.count > 0 }.map(\.goal)
        } else {
            let excess = sizes.filter { !$0.isInner }.reduce(0) { $0 + $1.excess }
            count = numbers.cards
            text = [numbers.cards == 1 ? "card" : "cards", toGo > 0 ? "\(toGo) to go" : nil,
                    excess > 0 ? "\(excess) too many" : nil].compactMap { $0 }.joined(separator: " · ")
            parts = sizes.filter { !$0.isOptional || $0.count > 0 }.map(\.goal)
        }
        let goal = needed.reduce(0) { $0 + $1.minimum }
        progress = goal == 0 ? 1 : 1 - Double(toGo) / Double(goal)

        cards = numbers.cards
        price = showsWorth ? numbers.worth.map(Self.money) : nil
        priceNote = price == nil || numbers.unpriced == 0 ? nil : "+ \(numbers.unpriced) without a price"
        missing = numbers.missing
        missingCost = numbers.missingCost.map(Self.money)
        missingText = numbers.missing == 0 ? nil
            : (["\(numbers.missing) missing"] + (missingCost.map { [$0] } ?? [])).joined(separator: " · ")

        buttons = sections.flatMap { section -> [FocusButton] in
            guard section.section.id == main else {
                return section.count == 0 ? []
                    : [FocusButton(focus: .section(section.section.id), name: section.section.name, count: section.count)]
            }
            return section.groups.map { group in
                FocusButton(focus: .type(group.name), name: group.name, count: group.lines.reduce(0) { $0 + $1.card.count })
            }
        }
        warnings = numbers.cards == 0 ? [] : sections.compactMap { section in
            // A total's warning brings its own name: "Commander deck: needs 100 cards".
            section.warning.map { text in
                format.totals.contains { text.hasPrefix("\($0.name): ") } ? text : "\(section.section.name): \(text)"
            }
        }
        // The last part of a section's warning (`DeckMaths.warnings`).
        copyWarnings = sections.compactMap { section in
            section.warning.flatMap { text in text.range(of: "more than ").map { String(text[$0.lowerBound...]) } }
        }
        let spokenParts = parts.map { "\($0.name) \($0.count) \($0.text)" }
        let said = ["\(count) \(text)"] + spokenParts + [price.map { "\($0) total" }, priceNote.map { String($0.dropFirst(2)) },
                                                         missingText.map { numbers.missingCost == nil ? $0 : "\($0) to complete" }].compactMap { $0 }
        sentence = said.map { $0.replacingOccurrences(of: " · ", with: ", ") }.joined(separator: ", ")
        mainSection = main
    }

    /// The focus as long as it still has a button: the last missing copy bought ends "Missing", so no page stays faded.
    func valid(_ focus: DeckFocus?) -> DeckFocus? {
        guard let focus else { return nil }
        return focus == .missing ? (missing > 0 ? focus : nil) : buttons.contains { $0.focus == focus } ? focus : nil
    }

    func fades(_ line: DeckLine, focus: DeckFocus?) -> Bool {
        switch valid(focus) {
        case nil: false
        case .missing: line.missing == 0
        case .type(let name): line.card.section != mainSection || (line.kind?.group ?? CardKind.other) != name
        case .section(let id): line.card.section != id
        }
    }

    // MARK: The sizes

    /// One size rule with the deck's count: of a section, or of several together (`DeckTotal`).
    private struct Size {
        let id: String
        let name: String
        let count: Int
        let min: Int?
        let max: Int?
        /// A section that a total counts too: it has its own part, and its cards are the total's.
        var isInner = false
        /// Nobody has to fill the section: it is named only with cards, and the deck is full without it.
        var isOptional = false
        /// Cards still needed, and cards too many. Of a total also what its sections lack by themselves: 40 cards without
        /// a Champion still need one.
        var toGo = 0
        var excess = 0

        var minimum: Int { min ?? 0 }
        var isBroken: Bool { toGo > 0 || excess > 0 }

        /// "of 100 · 51 to go". A part leaves the second half out: five of them share a few lines.
        func text(saysToGo: Bool) -> String {
            let rule = switch (min, max) {
            case let (low?, high?) where low == high: "of \(low)"
            case let (low?, high?): "of \(low)–\(high)"
            case let (low?, nil): "of at least \(low)"
            case let (nil, high?): "of at most \(high)"
            case (nil, nil): count == 1 ? "card" : "cards"
            }
            // Without a most, "of at least 60" says it all.
            return rule + (max != nil && toGo > 0 && saysToGo ? " · \(toGo) to go" : "") + (excess > 0 ? " · \(excess) too many" : "")
        }

        var goal: Goal { Goal(id: id, name: name, count: count, text: text(saysToGo: false)) }
    }

    /// The sizes in the format's order; a total stands at its last section, which it replaces when that one has no rule of
    /// its own (Riftbound's Main Deck, Commander's Deck).
    private static func sizes(_ sections: [DeckSectionView], format: DeckFormat) -> [Size] {
        func count(_ ids: [String]) -> Int { sections.filter { ids.contains($0.section.id) }.reduce(0) { $0 + $1.count } }
        func size(id: String, name: String, count: Int, min: Int?, max: Int?) -> Size {
            var size = Size(id: id, name: name, count: count, min: min, max: max)
            size.toGo = Swift.max(0, (min ?? 0) - count)
            size.excess = max.map { Swift.max(0, count - $0) } ?? 0
            return size
        }
        var result: [Size] = []
        for view in sections {
            let section = view.section, total = format.totals.first { $0.sections.contains(section.id) }
            // A list of sizes (0 or 7): nobody has to fill the section, but a started one goes to the next size.
            let next = section.sizes.sorted().first { $0 >= view.count } ?? section.sizes.max()
            var own = section.sizes.isEmpty
                ? size(id: section.id, name: section.name, count: view.count, min: section.min, max: section.max)
                : size(id: section.id, name: section.name, count: view.count, min: next, max: next)
            own.isInner = total != nil
            own.isOptional = total == nil && (section.min ?? section.sizes.min() ?? 0) == 0
            if total == nil || own.min != nil || own.max != nil { result.append(own) }
            if let total, total.sections.last == section.id {
                var all = size(id: "total-\(section.id)", name: total.name, count: count(total.sections), min: total.min, max: total.max)
                let inner = result.filter { total.sections.contains($0.id) }
                all.toGo = Swift.max(all.toGo, inner.reduce(0) { $0 + $1.toGo })
                all.excess = Swift.max(all.excess, inner.reduce(0) { $0 + $1.excess })
                result.append(all)
            }
        }
        return result
    }

    private static func money(_ amount: Double) -> String { CardFacts.priceText(ShownPrice(amount: amount, isLow: false)) }
}

nonisolated extension DeckPage {
    /// The page's summary, from all its sections. The price waits as the totals line's does.
    static func summary(_ content: DeckContent, deck: Deck, game: GameDefinition) -> DeckSummary {
        DeckSummary(sections: content.sections, format: game.format(deck.format), game: game,
                    showsWorth: content.note != CollectionList.catalogDownloading)
    }
}

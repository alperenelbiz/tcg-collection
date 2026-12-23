import Foundation

/// What was typed into Quick Add: `235`, `3x30`, `30f`, `angel`. Pure.
nonisolated struct QuickAddEntry: Equatable, Sendable {
    static let maximumCopies = 99

    /// 1 without a count.
    let copies: Int
    /// What is looked for, without the count.
    let query: String

    /// False for `0x30` and `100x30`: nothing is added then.
    var copiesAreValid: Bool { (1...Self.maximumCopies).contains(copies) }

    init(_ typed: String) {
        let (count, rest) = Self.split(typed)
        // A count of many digits is over the maximum, whatever it is.
        copies = count.map { Int($0) ?? Self.maximumCopies + 1 } ?? 1
        query = rest.trimmingCharacters(in: .whitespaces)
    }

    /// A single word with a digit is a card number, all else a name: "7 Colored Fish" has a space.
    var isNumber: Bool { !query.contains(" ") && query.contains(where: \.isASCIIDigit) }

    /// A number with a letter before its digits may be a name too ("Exodd2"); `235` and `30f` are not.
    var mayBeName: Bool { !isNumber || query.first?.isLetter == true }

    /// The iPhone's ×2 and ×3: the same text with that count, or without one when it has it already.
    static func setting(copies: Int, in typed: String) -> String {
        let (count, rest) = split(typed)
        return count.flatMap { Int($0) } == copies ? rest : "\(copies)x\(rest)"
    }

    /// The digits before a leading `x`, and what follows it: `3x30`, `3 x 30`, `3×30`.
    private static func split(_ typed: String) -> (count: String?, rest: String) {
        let text = typed.trimmingCharacters(in: .whitespaces)
        let digits = text.prefix(while: \.isASCIIDigit)
        let after = text[digits.endIndex...].drop { $0 == " " }
        guard !digits.isEmpty, let sign = after.first, "xX×".contains(sign) else { return (nil, text) }
        return (String(digits), after.dropFirst().trimmingCharacters(in: .whitespaces))
    }
}

private nonisolated extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}

/// A card number in its parts: `BETB-EN001` is `betb-en`, `1`, ``; `063/167` is ``, `63`, ``; `058a` is ``, `58`, `a`.
nonisolated struct CardNumber: Hashable, Sendable {
    let prefix: String
    /// The last run of digits, without leading zeros.
    let digits: String
    let suffix: String

    /// Nil without a digit.
    init?(_ text: String) {
        let part = text.prefix { $0 != "/" }.trimmingCharacters(in: .whitespaces).lowercased()
        guard let last = part.lastIndex(where: \.isASCIIDigit) else { return nil }
        let end = part.index(after: last)
        let start = part[..<end].lastIndex { !$0.isASCIIDigit }.map { part.index(after: $0) } ?? part.startIndex
        prefix = String(part[..<start])
        let significant = part[start..<end].drop { $0 == "0" }
        digits = significant.isEmpty ? "0" : String(significant)
        suffix = String(part[end...])
    }

    /// How well a card's number answers a typed one; the best first.
    enum Match: Int, Comparable, Sendable {
        case equal
        /// Equal but for a set code before it: `1` and `BETB-EN001`.
        case setCode
        /// The same digits, then a letter that was not typed: `58` and `058a`.
        case letter
        /// Typed with an `f`: this card in foil.
        case foil

        static func < (a: Match, b: Match) -> Bool { a.rawValue < b.rawValue }
        /// It is the number typed, not only like it.
        var isExact: Bool { self != .letter }
    }

    /// Nil: another card. `self` is the typed one.
    func match(_ card: CardNumber) -> Match? {
        guard digits == card.digits else { return nil }
        let hasCode: Bool
        if prefix == card.prefix {
            hasCode = false
        } else if prefix.isEmpty {
            hasCode = true
        } else if card.prefix.hasSuffix(prefix), card.prefix.dropLast(prefix.count).last?.isLetter == false {
            // `EN001` of `BETB-EN001`; not `N001`.
            hasCode = true
        } else {
            return nil
        }
        if suffix == card.suffix { return hasCode ? .setCode : .equal }
        if suffix.isEmpty { return .letter }
        return suffix == card.suffix + "f" ? .foil : nil
    }
}

nonisolated enum QuickAddFinish {
    static func isFoil(_ finish: String) -> Bool { finish.lowercased().contains("foil") }

    /// The finishes to choose from: those the price table has for the set's cards, in its order.
    static func choices(priced: [[String]], order: [String]) -> [String] {
        let found = Set(priced.joined())
        let choices = order.filter(found.contains)
        return choices.isEmpty ? ["Normal"] : choices
    }

    /// The finish in effect: the chosen one while the choices have it (it comes back with the next set that does).
    static func current(chosen: String?, choices: [String]) -> String {
        if let chosen, choices.contains(chosen) { return chosen }
        return choices.contains("Normal") ? "Normal" : choices.first ?? "Normal"
    }

    /// What is added of a card that comes in `offered`: the finish in effect, else the card's first. Nil: foil was asked
    /// for (`30f`) and the card has none.
    static func added(current: String, offered: [String], wantsFoil: Bool) -> String? {
        if wantsFoil {
            if isFoil(current), offered.contains(current) { return current }
            return offered.first { $0 == "Foil" } ?? offered.first(where: isFoil)
        }
        return offered.contains(current) ? current : offered.first ?? "Normal"
    }
}

/// The search of the Set field.
nonisolated enum QuickAddSets {
    static let recentLimit = 8

    /// With no text every set, the ones used last first; else the sets that have every word in their name or as their
    /// code: an equal code first, then names that start with the text, else in the order given (newest first).
    static func filtered(_ sets: [SetRecord], text: String, recent: [Int]) -> [SetRecord] {
        let typed = CardName.searchKey(text)
        guard !typed.isEmpty else {
            let used = recent.compactMap { id in sets.first { $0.groupID == id } }
            let ids = Set(used.map(\.groupID))
            return used + sets.filter { !ids.contains($0.groupID) }
        }
        let words = typed.split(separator: " ")
        return sets.compactMap { set -> (rank: Int, set: SetRecord)? in
            let name = CardName.searchKey(set.name), code = CardName.searchKey(set.abbreviation)
            if code == typed { return (0, set) }
            if name.hasPrefix(typed) { return (1, set) }
            return words.allSatisfy { name.contains($0) || code.hasPrefix($0) } ? (2, set) : nil
        }
        .enumerated().sorted { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }.map(\.element.set)
    }

    static func using(_ id: Int, recent: [Int]) -> [Int] {
        Array(([id] + recent.filter { $0 != id }).prefix(recentLimit))
    }
}

/// The name search: every card name of a game is ranked, and only then the list is cut.
nonisolated enum QuickAddNames {
    /// `keys`: the folded names (`CardName.searchKey`), in alphabetical order. Names equal to the text come first, then
    /// names that start with it, names with a word that starts with it, names where every typed word starts a word, and
    /// names that hold every typed word; in each group by the alphabet.
    static func best(_ text: String, in keys: [String], limit: Int) throws -> [String] {
        let typed = CardName.searchKey(text)
        guard !typed.isEmpty else { return [] }
        let words = typed.split(separator: " ").map(String.init)
        var groups = [[String]](repeating: [], count: 5)
        for (index, key) in keys.enumerated() {
            if index % 2_000 == 0 { try Task.checkCancellation() }
            guard !key.isEmpty, let rank = rank(typed, words, key), groups[rank].count < limit else { continue }
            groups[rank].append(key)
        }
        return Array(groups.joined().prefix(limit))
    }

    private static func rank(_ typed: String, _ words: [String], _ key: String) -> Int? {
        if key.hasPrefix(typed) { return key.utf8.count == typed.utf8.count ? 0 : 1 }
        guard words.allSatisfy({ key.contains($0) }) else { return nil }
        if key.contains(" " + typed) { return 2 }
        return words.allSatisfy { key.hasPrefix($0) || key.contains(" " + $0) } ? 3 : 4
    }
}

import Foundation

/// How a game's catalog marks its special printings. Every text is lowercase. The values are those of the catalog of
/// 2026-12-23; what is not named here is normal, but for a bracket: an unknown one is special.
nonisolated struct PrintingMarks: Sendable {
    /// A card shows its first release, else its newest (the first ones of the old games are collector's pieces).
    var showsFirstRelease = false
    /// Brackets of normal printings, such as a rarity the name repeats.
    var plainBrackets: Set<String> = []
    var rarities: [String: PlainPrinting.Rank] = ["promo": .promo, "showcase": .alternate]
    /// Parts of the names of special rarities.
    var rarityParts: [String] = []
    /// Parts of the names of sets with special printings only.
    var setParts: [(part: String, rank: PlainPrinting.Rank)] = []
    /// The number says it too: `039a/298`, `299*/298`, `299/298`, `SP1/006`.
    var readsNumbers = false

    static let magic = PrintingMarks(
        rarities: ["p": .promo, "s": .alternate],
        setParts: [("secret lair", .alternate), ("double feature", .alternate), ("playtest", .alternate), ("masterpiece", .collector),
                   ("30th anniversary edition", .collector), ("summer magic", .collector), ("oversize", .collector),
                   ("collector's edition", .collector), ("international edition", .collector), ("world championship decks", .collector),
                   // Sheets of special frames and full pictures without a bracket.
                   ("mythic edition", .alternate), ("expeditions", .alternate), ("mystical archive", .alternate),
                   ("multiverse legends", .alternate), ("enchanting tales", .alternate), ("breaking news", .alternate),
                   ("retro frame artifacts", .alternate), ("(foreign", .alternate)])

    static let yugioh = PrintingMarks(
        plainBrackets: ["rare", "super rare", "sr", "ultra rare", "ur", "secret rare", "secret", "psr", "gold secret rare"],
        rarities: ["promo": .promo],
        rarityParts: ["quarter century", "platinum secret", "ultimate", "starlight", "starfoil", "shatterfoil", "mosaic", "collector's",
                      "ghost", "grand master", "emblazoned", "pharaoh", "10000", "duel terminal technology"],
        setParts: [("ultimate kaiba set", .collector)])

    static let riftbound = PrintingMarks(showsFirstRelease: true, plainBrackets: ["starter"], readsNumbers: true)

    static let cyberpunk = PrintingMarks(
        showsFirstRelease: true, plainBrackets: ["rare", "epic", "secret"],
        rarities: ["nr": .promo, "il": .alternate, "io": .alternate, "is": .alternate],
        setParts: [("beta", .early)])
}

/// The order of a card's printings: the normal ones, then the special ones, the mildest first. The first is what a card
/// shows. Worked out from what the catalog's rows say. One value orders many cards: it remembers what it read of a set and
/// a rarity.
nonisolated struct PlainPrinting {
    enum Rank: Int, Sendable, Comparable {
        case normal
        /// One of several pictures in its set, told apart by its number: `Forest (0280)`.
        case numbered
        /// An early print before the game's release: Cyberpunk's Beta.
        case early
        /// The normal picture, given away: a rarity or a set of promos.
        case promo
        /// Another picture, frame or foil, and every bracket not named elsewhere.
        case alternate
        case overnumbered
        case signature
        /// Metal, serial numbered, oversized, prizes and editions for collectors.
        case collector

        static func < (a: Rank, b: Rank) -> Bool { a.rawValue < b.rawValue }
    }

    private let game: GameDefinition
    private let published: (Int) -> Date?
    private let setName: (Int) -> String?
    /// `date`: smaller first.
    private var sets: [Int: (rank: Rank, date: Double)] = [:]
    private var rarities: [String: Rank] = [:]

    /// `published` and `setName` tell of a set by its group id. A set without a date is a collection of promos or drops of
    /// many years: it comes last among equals.
    init(game: GameDefinition, published: @escaping (Int) -> Date?, setName: @escaping (Int) -> String? = { _ in nil }) {
        self.game = game
        self.published = published
        self.setName = setName
    }

    static func order(_ printings: [ProductRecord], game: GameDefinition, published: @escaping (Int) -> Date?,
                      setName: @escaping (Int) -> String? = { _ in nil }) -> [ProductRecord] {
        var plain = PlainPrinting(game: game, published: published, setName: setName)
        return plain.order(printings)
    }

    mutating func order(_ printings: [ProductRecord]) -> [ProductRecord] {
        guard printings.count > 1 else { return printings }
        return printings.map { (printing: $0, place: place($0)) }.sorted { $0.place < $1.place }.map(\.printing)
    }

    /// The first of `order`.
    mutating func shown(_ printings: [ProductRecord]) -> ProductRecord? {
        guard printings.count > 1 else { return printings.first }
        return printings.map { (printing: $0, place: place($0)) }.min { $0.place < $1.place }?.printing
    }

    private struct Place: Comparable {
        let rank: Rank
        let date: Double
        let number: String
        let id: Int

        static func < (a: Place, b: Place) -> Bool {
            if a.rank != b.rank { return a.rank < b.rank }
            if a.date != b.date { return a.date < b.date }
            let numbers = SetOrder.compare(number: a.number, b.number)
            return numbers == .orderedSame ? a.id < b.id : numbers == .orderedAscending
        }
    }

    private mutating func place(_ printing: ProductRecord) -> Place {
        let set = set(printing.groupID)
        var rank = max(set.rank, rank(rarity: printing.rarity))
        for bracket in CardName.printingBrackets(printing.name, game: game) {
            rank = max(rank, self.rank(bracket: bracket.lowercased(), number: printing.number))
        }
        if game.marks.readsNumbers { rank = max(rank, Self.rank(number: printing.number)) }
        return Place(rank: rank, date: set.date, number: printing.number, id: printing.productID)
    }

    private mutating func set(_ id: Int) -> (rank: Rank, date: Double) {
        if let known = sets[id] { return known }
        let name = setName(id)?.lowercased() ?? "", day = published(id)?.timeIntervalSinceReferenceDate
        var rank = Rank.normal
        if name.contains("promo") || name.contains("prerelease") || name.contains("pre-release") { rank = .promo }
        if name.contains("prize card") { rank = .collector }
        for mark in game.marks.setParts where name.contains(mark.part) { rank = max(rank, mark.rank) }
        let set = (rank: rank, date: day.map { game.marks.showsFirstRelease ? $0 : -$0 } ?? .infinity)
        sets[id] = set
        return set
    }

    private mutating func rank(rarity: String) -> Rank {
        if let known = rarities[rarity] { return known }
        let text = rarity.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
        let rank = game.marks.rarities[text] ?? (game.marks.rarityParts.contains(where: text.contains) ? .alternate : .normal)
        rarities[rarity] = rank
        return rank
    }

    private func rank(bracket: String, number: String) -> Rank {
        if game.marks.plainBrackets.contains(bracket) { return .normal }
        let own = bracket.drop { $0 == "0" }
        if !own.isEmpty, number.lowercased().hasSuffix(own) { return .numbered }
        if bracket.contains("overnumbered") { return .overnumbered }
        if bracket.contains("signature") { return .signature }
        return ["metal", "serial", "oversize", "ultimate"].contains(where: bracket.contains) ? .collector : .alternate
    }

    private static func rank(number: String) -> Rank {
        if number.hasPrefix("SP") { return .alternate }
        let parts = number.split(separator: "/", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard let own = parts.first, let last = own.last else { return .normal }
        if last == "*" { return .signature }
        if last.isLowercase, own.dropLast().last?.isNumber == true { return .alternate }
        if parts.count == 2, let place = Int(own), let size = Int(parts[1]), place > size { return .overnumbered }
        return .normal
    }
}

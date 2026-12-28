import Foundation

/// The colour of a mark; `Theme` holds what each looks like.
nonisolated enum MarkTint: CaseIterable, Hashable, Sendable {
    case neutral, red, yellow, paleYellow, green, cyan, blue, periwinkle, orange, teal, pink, purple, white, gray
}

nonisolated enum CardMark: Hashable, Sendable {
    case note(String)
    case number(String, MarkTint)
    case domain(Domain)
    case frame(MarkTint)
}

/// A Riftbound domain, as the catalog writes it (lowercased). Its mark is a plain circle of its colour: a drawing that is not
/// the game's own says nothing (Alperen, 2026-12-25).
nonisolated enum Domain: String, CaseIterable, Sendable {
    case fury, calm, mind, body, chaos, order

    var tint: MarkTint {
        switch self {
        case .fury: .red
        case .calm: .green
        case .mind: .blue
        case .body: .orange
        case .chaos: .purple
        case .order: .yellow
        }
    }

    /// The domains a card's `Domain` field names, in its order.
    static func of(_ product: ProductRecord) -> [Domain] {
        (product.fields["Domain"] ?? "").split(separator: ";")
            .compactMap { Domain(rawValue: $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) }
    }
}

/// What a row shows of a card besides its name. A value in a form this does not know gives no mark; a Yu-Gi-Oh! card
/// of no known type gets a grey frame. Pure.
nonisolated enum CardMarks {
    /// `ygoType` is the YGOPRODeck `frameType` of the card's name (Yu-Gi-Oh! only).
    static func marks(_ product: ProductRecord, game: GameDefinition, ygoType: String?) -> [CardMark] {
        switch game.id {
        case "riftbound": riftbound(product, game: game)
        case "cyberpunk": cyberpunk(product, game: game)
        case "yu-gi-oh": yugioh(cardType: product.cardType, ygoType: ygoType)
        default: []
        }
    }

    /// The marks in words, for a row's label: "5 might", "energy 6", "2 order".
    static func spoken(_ marks: [CardMark], game: String) -> [String] {
        var said: [String] = [], note: String?, domains: [Domain] = []
        for mark in marks {
            switch mark {
            case .note(let text):
                note = text
            case .number(let text, let tint):
                said.append(game == "riftbound" ? "energy \(text)" : [costColours[tint], "cost \(text)"].compactMap { $0 }.joined(separator: " "))
            case .domain(let domain):
                domains.append(domain)
            case .frame(let tint):
                let frame: String? = switch tint {
                case .teal: "spell"
                case .pink: "trap"
                case .orange: "effect monster"
                case .paleYellow: "normal monster"
                default: note == nil ? nil : "monster"
                }
                said.append([note, frame].compactMap { $0 }.joined(separator: " "))
                note = nil
            }
        }
        for domain in Domain.allCases {
            let count = domains.count { $0 == domain }
            if count > 0 { said.append(count == 1 ? domain.rawValue : "\(count) \(domain.rawValue)") }
        }
        return ([note].compactMap { $0 } + said).filter { !$0.isEmpty }
    }

    private static let costColours: [MarkTint: String] = [.red: "red", .yellow: "yellow", .green: "green", .cyan: "blue"]

    static func hasCosts(game: String) -> Bool { game == "riftbound" || game == "cyberpunk" }

    /// The cost a card is played for; nil where the catalog's `0` only stands for "none".
    static func cost(_ product: ProductRecord, game: GameDefinition) -> Int? {
        let types = words(product.cardType)
        switch game.id {
        case "riftbound":
            let cost = number(field("Energy Cost", of: product))
            return cost == 0 && !types.contains(where: ["unit", "gear", "spell"].contains) ? nil : cost
        case "cyberpunk":
            let cost = number(field("Cost", of: product))
            return cost == 0 && types.contains("legend") ? nil : cost
        default:
            return nil
        }
    }

    private static func field(_ name: String, of product: ProductRecord) -> String {
        (product.fields[name] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func number(_ text: String) -> Int? {
        text.wholeMatch(of: /[0-9]+/) == nil ? nil : Int(text)
    }

    private static func words(_ text: String) -> [String] {
        text.split { $0 == " " || $0 == "/" || $0 == ";" || $0 == "_" }.map { $0.lowercased() }
    }

    /// No card asks for more; a larger number is bad data, not a row of symbols.
    private static let mostPower = 12

    private static func riftbound(_ product: ProductRecord, game: GameDefinition) -> [CardMark] {
        var marks: [CardMark] = []
        let types = words(product.cardType)
        // A two-faced unit has `0 // 1`.
        let might = field("Might", of: product)
        if types.contains("unit"), might.wholeMatch(of: /[0-9]+( \/\/ [0-9]+)?/) != nil {
            marks.append(.note("\(might) might"))
        }
        if let cost = cost(product, game: game) {
            marks.append(.number(String(cost), .neutral))
        }
        return marks + domains(product, types: types).map(CardMark.domain)
    }

    /// One symbol per power. With two domains the data does not say which pays what: each shows at least once, then they
    /// take turns.
    private static func domains(_ product: ProductRecord, types: [String]) -> [Domain] {
        let domains = Domain.of(product)
        let text = field("Power Cost", of: product)
        guard !domains.isEmpty, let power = text.isEmpty ? 0 : number(text), power <= mostPower else { return [] }
        // A Rune or a Legend costs no power: its domain is the mark.
        let shownFree = domains.count > 1 || types.contains("rune") || types.contains("legend")
        let count = max(power, shownFree ? domains.count : 0)
        return (0..<count).map { domains[$0 % domains.count] }
    }

    private static let cyberpunkTints: [String: MarkTint] = [
        "red": .red, "yellow": .yellow, "green": .green, "blue": .cyan,
    ]

    private static func cyberpunk(_ product: ProductRecord, game: GameDefinition) -> [CardMark] {
        var marks: [CardMark] = []
        let type = product.cardType.lowercased()
        // `05` is 5; `8+` and `+2` keep their plus.
        if type == "unit" || type == "legend",
           let match = field("Power", of: product).wholeMatch(of: /(\+?)([0-9]+)(\+?)/),
           let power = Int(match.2) {
            let text = "\(match.1)\(power)\(match.3)"
            if type == "unit" || text != "0" { marks.append(.note("\(text) power")) }
        }
        if let cost = cost(product, game: game) {
            let tint = cyberpunkTints[field("Color", of: product).lowercased()] ?? .neutral
            marks.append(.number(String(cost), tint))
        }
        return marks
    }

    /// The monster types with a frame of their own, in the order the word is chosen.
    private static let monsterFrames: [(word: String, note: String, tint: MarkTint)] = [
        ("fusion", "Fusion", .purple), ("synchro", "Synchro", .white), ("xyz", "Xyz", .gray),
        ("link", "Link", .blue), ("ritual", "Ritual", .periwinkle),
    ]

    private static let spellWords = ["Field", "Equip", "Continuous", "Quick-Play", "Counter", "Ritual"]

    private static let unknownFrame: [CardMark] = [.frame(.gray)]

    private static func yugioh(cardType: String, ygoType: String?) -> [CardMark] {
        let typeWords = words(cardType)
        // The YGOPRODeck frame first, as for the deck's kinds (A15); its pendulum frames are `effect_pendulum`.
        let frameWords = ygoType.map(words) ?? []
        let pendulum = typeWords.contains("pendulum") || frameWords.contains("pendulum")
        switch frameWords.first {
        case "spell": return spellOrTrap(typeWords, .teal)
        case "trap": return spellOrTrap(typeWords, .pink)
        case "token", "skill": return unknownFrame
        case "normal": return monster(["normal"], pendulum: pendulum)
        case "effect": return monster(["effect"], pendulum: pendulum)
        case let word? where monsterFrames.contains { $0.word == word }: return monster([word], pendulum: pendulum)
        default: break
        }
        if typeWords.contains("skill") || typeWords.contains("token") { return unknownFrame }
        if typeWords.contains("spell") { return spellOrTrap(typeWords, .teal) }
        if typeWords.contains("trap") { return spellOrTrap(typeWords, .pink) }
        return typeWords.contains("monster") ? monster(typeWords, pendulum: pendulum) : unknownFrame
    }

    private static func monster(_ words: [String], pendulum: Bool) -> [CardMark] {
        if let own = monsterFrames.first(where: { words.contains($0.word) }) {
            return [.note(own.note), .frame(own.tint)]
        }
        let frame = CardMark.frame(words.contains("normal") ? .paleYellow : .orange)
        return pendulum ? [.note("Pendulum"), frame] : [frame]
    }

    private static func spellOrTrap(_ typeWords: [String], _ tint: MarkTint) -> [CardMark] {
        let note = spellWords.first { typeWords.contains($0.lowercased()) }
        return (note.map { [.note($0)] } ?? []) + [.frame(tint)]
    }
}

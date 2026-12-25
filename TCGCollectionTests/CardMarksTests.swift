import Testing
@testable import TCGCollection2

struct CardMarksTests {
    private func product(_ gameID: String, _ fields: [String: String]) -> (ProductRecord, GameDefinition) {
        let game = Games.game(gameID)!
        let record = ProductRecord(productID: 1, gameID: gameID, groupID: 1, name: "Card", cardName: "Card",
                                   searchKey: "card", number: "", rarity: "", cardType: fields[game.typeField] ?? "",
                                   typeFacets: [], rulesText: "", url: "", fields: fields)
        return (record, game)
    }

    private func marks(_ gameID: String, _ fields: [String: String], ygoType: String? = nil) -> [CardMark] {
        let (record, game) = product(gameID, fields)
        return CardMarks.marks(record, game: game, ygoType: ygoType)
    }

    private func cost(_ gameID: String, _ fields: [String: String]) -> Int? {
        let (record, game) = product(gameID, fields)
        return CardMarks.cost(record, game: game)
    }

    private static let riftboundRows: [([String: String], [CardMark])] = [
        (["Card Type": "Gear", "Energy Cost": "6", "Power Cost": "2", "Might": "0", "Domain": "Order"],
         [.number("6", .neutral), .domain(.order), .domain(.order)]),
        (["Card Type": "Champion Unit", "Energy Cost": "5", "Power Cost": "1", "Might": "5", "Domain": "Mind"],
         [.note("5 might"), .number("5", .neutral), .domain(.mind)]),
        // A `0` is a real cost on what is played, and nothing on a Legend, Rune or Battlefield.
        (["Card Type": "Unit", "Energy Cost": "0", "Might": "0", "Domain": "Fury"],
         [.note("0 might"), .number("0", .neutral)]),
        (["Card Type": "Signature Spell", "Energy Cost": "0", "Power Cost": "0"], [.number("0", .neutral)]),
        (["Card Type": "Signature Gear", "Energy Cost": "0"], [.number("0", .neutral)]),
        (["Card Type": "Unit;Gear", "Energy Cost": "0"], [.number("0", .neutral)]),
        (["Card Type": "Gear;Battlefield;Token", "Energy Cost": "0"], [.number("0", .neutral)]),
        (["Card Type": "Legend", "Energy Cost": "0", "Power Cost": "0", "Might": "0", "Domain": "Calm"], [.domain(.calm)]),
        (["Card Type": "Rune", "Energy Cost": "0", "Power Cost": "0", "Domain": "Calm"], [.domain(.calm)]),
        (["Card Type": "Battlefield", "Energy Cost": "0", "Power Cost": "0", "Domain": "None"], []),
        (["Card Type": "Battlefield;Token", "Energy Cost": "0"], []),
        (["Card Type": "Rune", "Domain": "Calm"], [.domain(.calm)]),
        (["Card Type": "Legend", "Domain": "Fury;Mind"], [.domain(.fury), .domain(.mind)]),
        // One domain: as many as the power cost.
        (["Card Type": "Spell", "Energy Cost": "1", "Power Cost": "0", "Domain": "Body"], [.number("1", .neutral)]),
        (["Card Type": "Spell", "Energy Cost": "1", "Domain": "Body"], [.number("1", .neutral)]),
        (["Card Type": "Spell", "Energy Cost": "2", "Power Cost": "3", "Domain": "Chaos"],
         [.number("2", .neutral), .domain(.chaos), .domain(.chaos), .domain(.chaos)]),
        // Two domains: each at least once, going round until the power cost is reached.
        (["Card Type": "Spell", "Energy Cost": "4", "Domain": "Fury;Chaos"],
         [.number("4", .neutral), .domain(.fury), .domain(.chaos)]),
        (["Card Type": "Spell", "Energy Cost": "4", "Power Cost": "1", "Domain": "Fury;Chaos"],
         [.number("4", .neutral), .domain(.fury), .domain(.chaos)]),
        (["Card Type": "Unit", "Power Cost": "3", "Domain": "Mind;Order"],
         [.domain(.mind), .domain(.order), .domain(.mind)]),
        // Might: units only, as written.
        (["Card Type": "Unit;Token", "Might": "3"], [.note("3 might")]),
        (["Card Type": "Unit", "Might": "0 // 1"], [.note("0 // 1 might")]),
        (["Card Type": "Gear", "Might": "+1"], []),
        (["Card Type": "Gear", "Might": "4"], []),
        // Forms it does not know.
        (["Card Type": "Spell", "Energy Cost": "2", "Power Cost": "1", "Domain": "Void"], [.number("2", .neutral)]),
        (["Card Type": "Spell", "Energy Cost": "X", "Power Cost": "?", "Domain": "Fury"], []),
        (["Card Type": "Spell", "Power Cost": "99999999", "Domain": "Fury"], []),
        (["Card Type": "None"], []),
        ([:], []),
    ]

    @Test(arguments: riftboundRows)
    func riftbound(fields: [String: String], expected: [CardMark]) {
        #expect(marks("riftbound", fields) == expected)
    }

    private static let cyberpunkRows: [([String: String], [CardMark])] = [
        (["CardType": "Unit", "Cost": "04", "Power": "05", "Color": "Red"], [.note("5 power"), .number("4", .red)]),
        (["CardType": "Unit", "Cost": "6", "Power": "8+", "Color": "Yellow"], [.note("8+ power"), .number("6", .yellow)]),
        (["CardType": "Legend", "Cost": "5", "Power": "6+", "Color": "Green"], [.note("6+ power"), .number("5", .green)]),
        (["CardType": "Legend", "Cost": "0", "Power": "0", "Color": "Blue"], []),
        (["CardType": "Unit", "Cost": "0", "Power": "0", "Color": "Blue"], [.note("0 power"), .number("0", .cyan)]),
        (["CardType": "Unit", "Cost": "00", "Power": "+2"], [.note("+2 power"), .number("0", .neutral)]),
        (["CardType": "Unit", "Power": "00"], [.note("0 power")]),
        (["CardType": "Gear", "Cost": "02", "Power": "2", "Color": "Blue"], [.number("2", .cyan)]),
        (["CardType": "Program", "Cost": "0", "Power": "0", "Color": "Purple"], [.number("0", .neutral)]),
        (["CardType": "Unit", "Cost": "X", "Power": "X", "Color": "Red"], []),
        ([:], []),
    ]

    @Test(arguments: cyberpunkRows)
    func cyberpunk(fields: [String: String], expected: [CardMark]) {
        #expect(marks("cyberpunk", fields) == expected)
    }

    private static let orange: [CardMark] = [.frame(.orange)]
    private static let grey: [CardMark] = [.frame(.gray)]

    private static func worded(_ word: String, _ tint: MarkTint) -> [CardMark] { [.note(word), .frame(tint)] }

    private static let yugiohRows: [(String, String?, [CardMark])] = [
        ("Effect Monster", nil, orange),
        ("Normal Monster", nil, [.frame(.paleYellow)]),
        ("Tuner/Normal Monster", nil, [.frame(.paleYellow)]),
        ("Pendulum/Normal Monster", nil, worded("Pendulum", .paleYellow)),
        ("Tuner Monster", nil, orange),
        ("Effect Tuner monster", nil, orange),
        ("Flip/Effect Monster", nil, orange),
        ("Toon Monster", nil, orange),
        ("Union/Effect Monster", nil, orange),
        ("Spirit Monster", nil, orange),
        ("Gemini Monster", nil, orange),
        ("Monster", nil, orange),
        ("Pendulum/Effect Monster", nil, worded("Pendulum", .orange)),
        ("Fusion/Pendulum/Effect Monster", nil, worded("Fusion", .purple)),
        ("Effect Fusion Monster", nil, worded("Fusion", .purple)),
        ("Synchro/Tuner/Effect Monster", nil, worded("Synchro", .white)),
        ("Effect Xyz Monster", nil, worded("Xyz", .gray)),
        ("Xyz/Effect Monster", nil, worded("Xyz", .gray)),
        ("Link/Effect Monster", nil, worded("Link", .blue)),
        ("Effect Ritual Monster", nil, worded("Ritual", .periwinkle)),
        ("Normal Spell", nil, [.frame(.teal)]),
        ("Field Spell", nil, worded("Field", .teal)),
        ("Equip Spell", nil, worded("Equip", .teal)),
        ("Continuous Spell", nil, worded("Continuous", .teal)),
        ("Quick-Play Spell", nil, worded("Quick-Play", .teal)),
        ("Ritual Spell", nil, worded("Ritual", .teal)),
        ("Normal Trap", nil, [.frame(.pink)]),
        ("Continuous Trap", nil, worded("Continuous", .pink)),
        ("Counter Trap", nil, worded("Counter", .pink)),
        ("Skill", nil, grey),
        ("Skill Monster", nil, grey),
        ("Skill/Continuous Trap", nil, grey),
        ("Token", nil, grey),
        ("Token Monster", nil, grey),
        ("Field Center", nil, grey),
        ("", nil, grey),
        // YGOPRODeck's frame wins over the catalog's text (A15).
        ("Effect Monster", "xyz_pendulum", worded("Xyz", .gray)),
        ("Fusion/Effect Monster", "effect", orange),
        ("Pendulum/Effect Monster", "effect", worded("Pendulum", .orange)),
        ("", "effect_pendulum", worded("Pendulum", .orange)),
        ("", "normal", [.frame(.paleYellow)]),
        ("Field Spell", "spell", worded("Field", .teal)),
        ("Effect Monster", "something", orange),
        ("Effect Monster", "token", grey),
    ]

    @Test(arguments: yugiohRows)
    func yugioh(cardType: String, ygoType: String?, expected: [CardMark]) {
        #expect(marks("yu-gi-oh", ["Card Type": cardType], ygoType: ygoType) == expected)
    }

    /// What VoiceOver hears of them.
    @Test func theMarksInWords() {
        func words(_ marks: [CardMark], _ game: String) -> String { CardMarks.spoken(marks, game: game).joined(separator: ", ") }
        #expect(words([.note("5 might"), .number("6", .neutral), .domain(.order), .domain(.order)], "riftbound") == "5 might, energy 6, 2 order")
        #expect(words([.domain(.fury), .domain(.mind)], "riftbound") == "fury, mind")
        #expect(words([.number("7", .neutral), .domain(.fury), .domain(.mind), .domain(.fury)], "riftbound") == "energy 7, 2 fury, mind")
        #expect(words([.note("8+ power"), .number("6", .yellow)], "cyberpunk") == "8+ power, yellow cost 6")
        #expect(words([.number("6", .cyan)], "cyberpunk") == "blue cost 6")
        #expect(words([.number("6", .neutral)], "cyberpunk") == "cost 6")
        #expect(words([.note("Ritual"), .frame(.periwinkle)], "yu-gi-oh") == "Ritual monster")
        #expect(words([.note("Ritual"), .frame(.teal)], "yu-gi-oh") == "Ritual spell")
        #expect(words([.note("Xyz"), .frame(.gray)], "yu-gi-oh") == "Xyz monster")
        #expect(words([.note("Pendulum"), .frame(.orange)], "yu-gi-oh") == "Pendulum effect monster")
        #expect(words([.frame(.paleYellow)], "yu-gi-oh") == "normal monster")
        #expect(words([.frame(.pink)], "yu-gi-oh") == "trap")
        #expect(words([.frame(.gray)], "yu-gi-oh") == "")
    }

    @Test func magicHasNoMarks() {
        #expect(marks("magic-the-gathering", ["SubType": "Creature — Wizard", "Cost": "3", "Color": "Red"]).isEmpty)
    }

    @Test func costs() {
        #expect(cost("riftbound", ["Card Type": "Unit", "Energy Cost": "6"]) == 6)
        #expect(cost("riftbound", ["Card Type": "Spell", "Energy Cost": " 5 "]) == 5)
        #expect(cost("riftbound", ["Card Type": "Spell", "Energy Cost": "0"]) == 0)
        #expect(cost("riftbound", ["Card Type": "Legend", "Energy Cost": "0"]) == nil)
        #expect(cost("riftbound", ["Card Type": "Rune"]) == nil)
        #expect(cost("cyberpunk", ["CardType": "Unit", "Cost": "04"]) == 4)
        #expect(cost("cyberpunk", ["CardType": "Gear", "Cost": "0"]) == 0)
        #expect(cost("cyberpunk", ["CardType": "Legend", "Cost": "0"]) == nil)
        #expect(cost("cyberpunk", ["CardType": "Unit", "Cost": "X"]) == nil)
        #expect(cost("cyberpunk", ["CardType": "Unit", "Cost": "8+"]) == nil)
        #expect(cost("magic-the-gathering", ["Cost": "4"]) == nil)
        #expect(cost("yu-gi-oh", ["Cost": "4"]) == nil)
    }

    @Test func theNumberInACircleReads() {
        for tint in MarkTint.allCases {
            let ratio = Theme.contrast(Theme.rgb(hex: Theme.markHex(tint))!,
                                       Theme.rgb(hex: Theme.markInkHex(tint))!)
            #expect(ratio >= 4.5, "\(tint) \(ratio)")
        }
    }
}

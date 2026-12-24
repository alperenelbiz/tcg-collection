import Testing
@testable import TCGCollection2

@Suite struct QuickAddRulesTests {
    // MARK: What is typed

    @Test(arguments: [("235", 1, "235"), (" 235 ", 1, "235"), ("3x30", 3, "30"), ("3X30", 3, "30"), ("3 x 30", 3, "30"),
                      ("3×30", 3, "30"), ("99x30", 99, "30"), ("30f", 1, "30f"), ("2x30f", 2, "30f"), ("angel", 1, "angel"),
                      ("2x angel of", 2, "angel of"), ("3x", 3, ""), ("", 1, ""), ("x3", 1, "x3"),
                      ("7 Colored Fish", 1, "7 Colored Fish")])
    func aTypedText(_ typed: String, _ copies: Int, _ query: String) {
        let entry = QuickAddEntry(typed)
        #expect(entry.copies == copies)
        #expect(entry.query == query)
        #expect(entry.copiesAreValid)
    }

    @Test(arguments: ["0x30", "100x30", "99999999999999999999999x30"])
    func aCountOutOfRange(_ typed: String) {
        #expect(!QuickAddEntry(typed).copiesAreValid)
        #expect(QuickAddEntry(typed).query == "30")
    }

    @Test func aNumberOrAName() {
        for number in ["235", "063/167", "30f", "R02a", "BETB-EN001", "T-01"] { #expect(QuickAddEntry(number).isNumber, "\(number)") }
        for name in ["angel", "7 colored fish", ""] { #expect(!QuickAddEntry(name).isNumber, "\(name)") }
        #expect(QuickAddEntry("exodd2").mayBeName)
        #expect(!QuickAddEntry("30f").mayBeName)
    }

    @Test func theCopiesKeys() {
        #expect(QuickAddEntry.setting(copies: 2, in: "11") == "2x11")
        #expect(QuickAddEntry.setting(copies: 3, in: "2x11") == "3x11")
        #expect(QuickAddEntry.setting(copies: 3, in: "3x11") == "11")
        #expect(QuickAddEntry.setting(copies: 2, in: "") == "2x")
        #expect(QuickAddEntry.setting(copies: 2, in: "2x") == "")
    }

    // MARK: Numbers

    private func match(_ typed: String, _ card: String) throws -> CardNumber.Match? {
        try #require(CardNumber(typed)).match(try #require(CardNumber(card)))
    }

    @Test(arguments: [("63", "063/167"), ("063", "063/167"), ("063/167", "063/167"), ("1", "001"), ("0", "000"),
                      ("r02a", "R02a"), ("R2A", "R02a"), ("betb-en001", "BETB-EN001"), ("58a", "058a"), ("30f", "30f"),
                      ("001", "001 // 002")])
    func anEqualNumber(_ typed: String, _ card: String) throws {
        #expect(try match(typed, card) == .equal)
    }

    @Test(arguments: [("1", "BETB-EN001"), ("001", "BETB-EN001"), ("en001", "BETB-EN001"), ("52", "TKN5-EN052"), ("1", "T-01")])
    func aNumberWithASetCode(_ typed: String, _ card: String) throws {
        #expect(try match(typed, card) == .setCode)
    }

    @Test(arguments: [("58", "058a"), ("2", "R02a"), ("r02", "R02a")])
    func theSameDigitsWithALetter(_ typed: String, _ card: String) throws {
        #expect(try match(typed, card) == .letter)
    }

    @Test(arguments: [("3", "063/167"), ("167", "063/167"), ("58a", "058"), ("58a", "058b"), ("n001", "BETB-EN001"),
                      ("5", "TKN5-EN052"), ("6", "63"), ("betb-en001", "001"), ("30f", "30a")])
    func anotherCard(_ typed: String, _ card: String) throws {
        #expect(try match(typed, card) == nil)
    }

    @Test func fAsksForFoilAndARealFWins() throws {
        #expect(try match("30f", "030/167") == .foil)
        #expect(try match("58af", "058a") == .foil)
        #expect(try match("30f", "30f")! < match("30f", "30")!)
    }

    @Test func aNumberWithoutADigitIsNone() {
        #expect(CardNumber("") == nil)
        #expect(CardNumber("Promo") == nil)
    }

    // MARK: Finishes

    @Test func theFinishStaysAndFallsBack() {
        #expect(QuickAddFinish.added(current: "Foil", offered: ["Normal", "Foil"], wantsFoil: false) == "Foil")
        #expect(QuickAddFinish.added(current: "Foil", offered: ["Normal"], wantsFoil: false) == "Normal")
        #expect(QuickAddFinish.added(current: "Normal", offered: ["1st Edition", "Unlimited"], wantsFoil: false) == "1st Edition")
        #expect(QuickAddFinish.added(current: "Normal", offered: ["Normal", "Foil"], wantsFoil: true) == "Foil")
        #expect(QuickAddFinish.added(current: "Normal", offered: ["Holofoil", "Foil"], wantsFoil: true) == "Foil")
        #expect(QuickAddFinish.added(current: "Normal", offered: ["Normal", "Holofoil"], wantsFoil: true) == "Holofoil")
        #expect(QuickAddFinish.added(current: "Holofoil", offered: ["Foil", "Holofoil"], wantsFoil: true) == "Holofoil")
        #expect(QuickAddFinish.added(current: "Normal", offered: ["Normal"], wantsFoil: true) == nil)
    }

    @Test func theChoicesAreTheSets() {
        let order = ["1st Edition", "Foil", "Normal", "Unlimited"]
        #expect(QuickAddFinish.choices(priced: [["Normal"], ["Foil", "Normal"], []], order: order) == ["Foil", "Normal"])
        #expect(QuickAddFinish.choices(priced: [], order: order) == ["Normal"])
        #expect(QuickAddFinish.current(chosen: nil, choices: ["Foil", "Normal"]) == "Normal")
        #expect(QuickAddFinish.current(chosen: "Foil", choices: ["Foil", "Normal"]) == "Foil")
        #expect(QuickAddFinish.current(chosen: "Foil", choices: ["1st Edition", "Unlimited"]) == "1st Edition")
    }

    // MARK: Sets

    private let sets = [("Radiance", "RAD"), ("Radiance Commander", "RAC"), ("The Rad Lands", "TRL"), ("Origins", "OGN")]
        .enumerated().map { SetRecord(groupID: $0.offset, gameID: "riftbound", name: $0.element.0, abbreviation: $0.element.1, publishedOn: nil) }

    @Test func theSetField() {
        func ids(_ text: String, recent: [Int] = []) -> [Int] {
            QuickAddSets.filtered(sets, text: text, recent: recent).map(\.groupID)
        }
        #expect(ids("") == [0, 1, 2, 3])
        #expect(ids("", recent: [3, 99, 1]) == [3, 1, 0, 2])
        #expect(ids("rad") == [0, 1, 2])
        #expect(ids("rac") == [1])
        #expect(ids("comm rad") == [1])
        #expect(ids("orig") == [3])
        #expect(ids("zzz") == [])
        #expect(QuickAddSets.using(3, recent: [1, 3, 2]) == [3, 1, 2])
        #expect(QuickAddSets.using(9, recent: Array(1...8)) == [9, 1, 2, 3, 4, 5, 6, 7])
    }

    // MARK: Names

    @Test func theOrderOfNames() throws {
        let keys = ["archangel avacyn", "angel", "angel of mercy", "angelic wall", "fallen angel", "of the angels", "mercy angel of", "zebra"].sorted()
        #expect(try QuickAddNames.best("angel", in: keys, limit: 10)
                == ["angel", "angel of mercy", "angelic wall", "fallen angel", "mercy angel of", "of the angels", "archangel avacyn"])
        #expect(try QuickAddNames.best("mer ang", in: keys, limit: 10) == ["angel of mercy", "mercy angel of"])
        #expect(try QuickAddNames.best("", in: keys, limit: 10) == [])
    }

    /// 1,000 names that only hold the text stand before the one that starts with it.
    @Test func theLimitComesAfterTheRanking() throws {
        let keys = (0..<1_000).map { "a card \(1_000 + $0) with xangel" } + ["zz", "angel last"]
        #expect(try QuickAddNames.best("angel", in: keys.sorted(), limit: 5).first == "angel last")
    }
}

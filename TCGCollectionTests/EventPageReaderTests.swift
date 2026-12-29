import Foundation
import Testing
@testable import TCGCollection2

struct EventPageReaderTests {
    /// Two fixtures are cut from pages of the site, the third is written after one of an event that had begun; their numbers,
    /// stores and addresses, the organiser's texts and the players are made up.
    static let plain = "event-100000000000000001.html", described = "event-200000000000000002.html",
               begun = "event-300000000000000003.html"

    private func html(_ name: String = plain) throws -> String {
        try String(contentsOf: fixturesDirectory().appending(path: name), encoding: .utf8)
    }

    /// The fixture with one text replaced; the text must be there.
    private func page(_ name: String = plain, _ changes: (String, String)...) throws -> EventPage? {
        var text = try html(name)
        for (old, new) in changes {
            try #require(text.contains(old), "\(old) is not in the fixture")
            text = text.replacing(old, with: new)
        }
        return EventPageReader.page(Data(text.utf8))
    }

    private func instant(_ text: String) throws -> Date { try Date(text, strategy: .iso8601) }

    private func expectedPlain() throws -> EventPage {
        EventPage(name: "Nexus Night", store: "Demo Cards", address: "Musterstraße 16C, 12345 Beispielstadt, Germany",
                  type: "Nexus Nights", format: "Constructed, 1v1, Swiss", fee: "€7",
                  date: try instant("2026-12-28T17:00:00Z"), bestOf: 1, plannedRounds: 3)
    }

    @Test func aPageWithoutText() throws {
        #expect(try page() == expectedPlain())
    }

    @Test func aPageWithTheOrganisersText() throws {
        #expect(try page(Self.described) == EventPage(
            name: "Monday Nexus Night", store: "X.Y. Spielesammler GmbH",
            address: "Lange Beispielstraße 267, 54321 Musterstadt am Bach-Innenstadt II, Germany",
            type: "Nexus Nights", format: "Constructed, 1v1, Swiss", fee: "€6",
            date: try instant("2026-12-28T16:00:00Z"), bestOf: 3, plannedRounds: 3))
    }

    // MARK: An event that has begun

    private func expectedBegun() throws -> EventPage {
        EventPage(name: "Friday Nexus Night", store: "Demo Cards", address: "Musterstraße 16C, 12345 Beispielstadt, Germany",
                  type: "Nexus Nights", format: "Constructed, 1v1, Swiss", fee: "$7.80",
                  date: try instant("2026-12-25T16:15:00Z"), bestOf: 3, plannedRounds: 3)
    }

    /// Its page shows the rounds in the place of the details; the script has them.
    @Test func anEventThatHasBegun() throws {
        #expect(try page(Self.begun) == expectedBegun())
    }

    @Test func aPartOfTheConfigThatIsMissingOrUnknownIsEmpty() throws {
        func read(_ old: String, _ new: String, _ change: (inout EventPage) -> Void) throws {
            var expected = try expectedBegun()
            change(&expected)
            #expect(try page(Self.begun, (old, new)) == expected, "\(new)")
        }
        try read(#"\"matchFormat\":\"BO3\""#, #"\"matchFormat\":\"BO5\""#) { $0.bestOf = nil }
        try read(#"\"matchFormat\":\"BO3\""#, #"\"matchFormat\":3"#) { $0.bestOf = nil }
        try read(#"\"roundCount\":3,\"structure"#, #"\"roundCount\":null,\"structure"#) { $0.plannedRounds = nil }
        try read(#"\"roundCount\":3,\"structure"#, #"\"roundCount\":900,\"structure"#) { $0.plannedRounds = nil }
        try read(#"\"structure\":\"SWISS\""#, #"\"structure\":\"SWISS_TOP_CUT\""#) { $0.format = "Constructed, 1v1, Swiss Top Cut" }
        try read(#"\"playerFormat\":\"ONE_V_ONE\","#, "") { $0.format = "Constructed, Swiss" }
        try read(#"\"NEXUS_NIGHT\""#, #"\"<b>x\""#) { $0.type = nil }
        try read(#"\"formattedAddress\""#, #"\"other\""#) { $0.address = nil }
        try read(#"\"entryFee\":{\"__typename\":\"CompeteEntryFee\",\"currency\":\"USD\",\"minorUnits\":780},\"tour"#,
                 #"\"entryFee\":null,\"tour"#) { $0.fee = nil }
    }

    /// The organiser's long text stands as a raw line before the event's data, and may look like it.
    @Test func aConfigInTheOrganisersTextDoesNotWin() throws {
        let fake = #"\"date\":\"2030-01-01T10:00:00Z\",\"config\":{\"matchFormat\":\"BO1\"},\"pricing\":\"PAID\",\"entryFee\":null}"#
        #expect(try page(Self.begun, (#"\n2:[["#, #"\n3:T99,"# + fake + #"\n2:[["#)) == expectedBegun())
        let undated = try page(Self.begun, (#"\n2:[["#, #"\n3:T99,"# + fake + #"\n2:[["#),
                               (#"\"date\":\"2026-12-25T16:15:00Z\","#, ""))
        #expect(undated?.date == nil)
        #expect(undated?.bestOf == 3)
    }

    // MARK: One field missing leaves that field alone empty

    @Test func withoutTheDate() throws {
        var expected = try expectedPlain()
        expected.date = nil
        let date = #"\"date\":\"2026-12-28T17:00:00Z\",\"pricing\""#
        #expect(try page(Self.plain, (date, #"\"pricing\""#)) == expected)
        for value in ["null", #"\"$undefined\""#, #"\"soon\""#, #"\"2026-02-30T17:00:00Z\""#, #"\"2026-12-28\""#] {
            #expect(try page(Self.plain, (date, #"\"date\":"# + value + #",\"pricing\""#)) == expected, "\(value)")
        }
    }

    @Test func aDateWithMilliseconds() throws {
        #expect(try page(Self.plain, (#"17:00:00Z\",\"pricing\""#, #"17:00:00.000Z\",\"pricing\""#)) == expectedPlain())
    }

    @Test func withoutTheFee() throws {
        var expected = try expectedPlain()
        expected.fee = nil
        let fee = #"\"entryFee\":{\"__typename\":\"CompeteEntryFee\",\"currency\":\"EUR\",\"minorUnits\":700}"#
        let shown = #"<span aria-hidden="true">•</span><span>€7</span>"#
        #expect(try page(Self.plain, (fee + ",", ""), (shown, "")) == expected)
        #expect(try page(Self.plain, (fee, #"\"entryFee\":null"#), (shown, "")) == expected)
        #expect(try page(Self.plain, (fee, #"\"entryFee\":\"free\""#), (shown, "")) == expected)
    }

    @Test func withoutTheAddress() throws {
        var expected = try expectedPlain()
        expected.address = nil
        let address = "Musterstraße 16C, 12345 Beispielstadt, Germany"
        let script = #","# + #"\"address\":\""# + address + #"\""#
        #expect(try page(Self.plain, (script, "")) == expected)
        #expect(try page(Self.plain, (script, ""), (">" + address + "</a>", "></a>")) == expected)
        for value in ["null", #"\"\""#, #"\"$undefined\""#, "7"] {
            #expect(try page(Self.plain, (script, #",\"address\":"# + value)) == expected, "\(value)")
        }
    }

    @Test func withoutBestOf() throws {
        var expected = try expectedPlain()
        expected.bestOf = nil
        #expect(try page(Self.plain, (#"<span>Best of 1</span><span aria-hidden="true">•</span>"#, "")) == expected)
        #expect(try page(Self.plain, ("Best of 1", "Best of 5")) == expected)
    }

    @Test func withoutTheRounds() throws {
        var expected = try expectedPlain()
        expected.plannedRounds = nil
        #expect(try page(Self.plain, (#"<span>3 Rounds</span><span aria-hidden="true">•</span>"#, "")) == expected)
        #expect(try page(Self.plain, ("3 Rounds", "0 Rounds")) == expected)
        // The form's bound.
        #expect(try page(Self.plain, ("3 Rounds", "\(EventDraft.mostRounds + 1) Rounds")) == expected)
        #expect(try page(Self.plain, ("3 Rounds", "\(EventDraft.mostRounds) Rounds"))?.plannedRounds == EventDraft.mostRounds)
        expected.plannedRounds = 1
        #expect(try page(Self.plain, ("3 Rounds", "1 Round")) == expected)
        // React puts a comment between two texts of one element.
        #expect(try page(Self.plain, ("3 Rounds", "1<!-- --> Round")) == expected)
    }

    @Test func withoutTheFormat() throws {
        var expected = try expectedPlain()
        expected.format = nil
        let row = #"<span>Constructed</span><span aria-hidden="true">•</span><span>1v1</span><span aria-hidden="true">•</span><span>Swiss</span>"#
        #expect(try page(Self.plain, (row, "")) == expected)
        expected.format = "Constructed"
        #expect(try page(Self.plain, (row, "<span>Constructed</span>")) == expected)
    }

    @Test(arguments: ["€7", "€12.50", "7 SEK", "SEK 7", "Free"]) func aFeeAloneIsNoFormat(fee: String) throws {
        let row = #"<span>Constructed</span><span aria-hidden="true">•</span><span>1v1</span><span aria-hidden="true">•</span><span>Swiss</span>"#
        let games = #"<span>Best of 1</span><span aria-hidden="true">•</span><span>3 Rounds</span><span aria-hidden="true">•</span><span>€7</span>"#
        var expected = try expectedPlain()
        expected.format = nil
        expected.bestOf = nil
        expected.plannedRounds = nil
        // Without a bullet no row is known, so its type is not read either.
        expected.type = nil
        #expect(try page(Self.plain, (row, ""), (games, "<span>\(fee)</span>")) == expected)
        expected.type = "Nexus Nights"
        expected.format = "Constructed, 1v1"
        #expect(try page(Self.plain, (row, ""), (games, "<span>Constructed</span><span>•</span><span>1v1</span><span>•</span><span>\(fee)</span>")) == expected)
    }

    /// The address is the last link before the first line with bullets.
    @Test func otherLinksAreNotTheAddress() throws {
        let row = #"<span>€7</span>"#
        #expect(try page(Self.plain, (row, row + #"<a href="/map">Map</a><span>Best of 3</span>"#)) == expectedPlain())
        #expect(try page(Self.described, ("Jeder Spieler bekommt eine Kleinigkeit\n", #"<a href="/map">Preise</a>"# + "\n")) == page(Self.described))
    }

    private static let formatRow = #"<span>Constructed</span><span aria-hidden="true">•</span><span>1v1</span><span aria-hidden="true">•</span><span>Swiss</span>"#
    private static let gamesRow = #"<span>Best of 1</span><span aria-hidden="true">•</span><span>3 Rounds</span><span aria-hidden="true">•</span>"#

    @Test func withoutABulletNoRowIsRead() throws {
        var expected = try expectedPlain()
        (expected.type, expected.format, expected.bestOf, expected.plannedRounds) = (nil, nil, nil, nil)
        #expect(try page(Self.plain, (Self.formatRow, "<span>Constructed</span>"), (Self.gamesRow, "")) == expected)
    }

    /// The address row is gone: a link in the organiser's text does not stand for it.
    @Test func aLinkOfTheOrganiserIsNotTheAddressRow() throws {
        let row = ">Lange Beispielstraße 267, 54321 Musterstadt am Bach-Innenstadt II, Germany</a>"
        #expect(try page(Self.described, (row, "></a>"), ("Jeder Spieler bekommt eine Kleinigkeit\n", #"<a href="/map">Preise</a> und mehr"# + "\n"))
                == page(Self.described))
    }

    /// The heading that ends the block is another one: no word of the contacts (made up here) comes into a field.
    @Test(arguments: ["h3", "div", "p"]) func theContactsAreNotReadUnderAnotherHeading(tag: String) throws {
        let heading = #"<h2 class="textStyle_title/sm c_unifiedText.primary tt_uppercase m_0">Contact</h2>"#
        let contacts = "<\(tag)>Reach us</\(tag)><span>shop.example</span><a href=\"#\">shop.example</a><span>by post</span>"
        let expected = try expectedPlain()
        #expect(try page(Self.plain, (heading, contacts)) == expected)
        // Rows missing in front of them.
        var bare = expected
        (bare.type, bare.format, bare.bestOf, bare.plannedRounds) = (nil, nil, nil, nil)
        let games = Self.gamesRow + "<span>€7</span>"
        #expect(try page(Self.plain, (heading, contacts), (Self.formatRow, ""), (games, "")) == bare)
        #expect(try page(Self.plain, (heading, contacts), (Self.formatRow, "<span>Constructed</span>"), (games, "")) == bare)
        bare.type = expected.type
        bare.format = expected.format
        #expect(try page(Self.plain, (heading, contacts), (games, "")) == bare)
        // Contacts with bullets of their own.
        let bulleted = "<\(tag)>Reach us</\(tag)><span>shop.example</span><span>•</span><span>by post</span>"
        let read = try #require(try page(Self.plain, (heading, bulleted), (Self.formatRow, ""), (games, "")))
        #expect(read.type == nil || read.type == expected.type)
        #expect(read.format == nil && read.bestOf == nil && read.plannedRounds == nil)
    }

    @Test func aFieldOver300CharactersIsEmpty() throws {
        let long = String(repeating: "a", count: 301), full = String(long.dropLast())
        func read(_ text: String) throws -> EventPage? {
            try page(Self.plain, (">Demo Cards<", ">\(text)<"), (">Nexus Nights<", ">\(text)<"), (">Swiss<", ">\(text.dropLast(18))<"),
                     (#"\"address\":\"Musterstraße 16C, 12345 Beispielstadt, Germany"#, #"\"address\":\""# + text))
        }
        var expected = try expectedPlain()
        (expected.store, expected.type, expected.address) = (full, full, full)
        expected.format = "Constructed, 1v1, " + full.dropLast(18)
        #expect(try read(full) == expected)
        (expected.store, expected.type, expected.address, expected.format) = (nil, nil, nil, nil)
        #expect(try read(long) == expected)
        #expect(try page(Self.plain, (">Nexus Night</h1>", ">\(long)</h1>")) == nil)
    }

    /// The organiser's text is never taken for the type.
    @Test func withoutTheType() throws {
        let read = try #require(try page(Self.described, ("Nexus Nights", "")))
        #expect(read.type == nil)
        #expect(read.format == "Constructed, 1v1, Swiss")
    }

    @Test func withoutTheStore() throws {
        var expected = try expectedPlain()
        expected.store = nil
        #expect(try page(Self.plain, (">Demo Cards<", "><")) == expected)
        #expect(try page(Self.plain, (#"<span class="textStyle_label/sm c_unifiedText.secondary fs_12px">Demo Cards</span>"#, "")) == expected)
    }

    @Test func withoutTheScript() throws {
        let text = try html()
        let read = EventPageReader.page(Data(text.prefix(upTo: try #require(text.range(of: "<script>")).lowerBound).utf8))
        var expected = try expectedPlain()
        expected.date = nil
        expected.fee = nil
        expected.address = nil
        #expect(read == expected)
    }

    @Test func noEventOnThePage() throws {
        #expect(try page(Self.plain, ("<h1", "<h3"), ("</h1>", "</h3>")) == nil)
        #expect(try page(Self.plain, (">Nexus Night</h1>", "> </h1>")) == nil)
        #expect(EventPageReader.page(Data()) == nil)
        #expect(EventPageReader.page(Data("<html><body><h1>Page not found</h1></body></html>".utf8)) == nil)
    }

    // MARK: Escapes and fees

    @Test func escapedTextIsRead() throws {
        let read = try #require(try page(Self.plain,
            (">Demo Cards<", ">Cards &amp; Caf&#xe9; &#39;42&#39; &amp;lt;<"),
            (#"\"address\":\"Musterstraße"#, #"\"address\":\"Musterstra\u00dfe"#)))
        #expect(read.store == "Cards & Café '42' &lt;")
        #expect(read.address == "Musterstraße 16C, 12345 Beispielstadt, Germany")
        #expect(read.type == "Nexus Nights")
        let twice = try #require(try page(Self.plain, (#"\"address\":\"Musterstraße"#, #"\"address\":\"Musterstra\\u00dfe"#)))
        #expect(twice.address == "Musterstraße 16C, 12345 Beispielstadt, Germany")
    }

    @Test(arguments: [("EUR", "1250", "€12.50"), ("EUR", "1205", "€12.05"), ("EUR", "0", "€0"), ("USD", "500", "$5"),
                      ("GBP", "750", "£7.50"), ("SEK", "1250", "12.50 SEK"), ("SEK", "1200", "12 SEK"),
                      ("JPY", "1500", "1500 JPY")])
    func aFee(currency: String, units: String, text: String) throws {
        let read = try page(Self.plain, (#"\"EUR\",\"minorUnits\":700"#, #"\""# + currency + #"\",\"minorUnits\":"# + units))
        #expect(read?.fee == text)
    }

    @Test(arguments: [("EUR", "-700"), ("EUR", "7.5"), ("EUR", "1e40"), ("", "700"), ("euros please", "700")])
    func noFee(currency: String, units: String) throws {
        let read = try page(Self.plain, (#"\"EUR\",\"minorUnits\":700"#, #"\""# + currency + #"\",\"minorUnits\":"# + units))
        #expect(read?.fee == nil)
        #expect(read?.address != nil)
    }

    // MARK: What others wrote

    /// The organiser's text comes as a JSON string, or, when it is long, as a raw line of its own before the event's data.
    @Test func aDateInTheOrganisersTextDoesNotWin() throws {
        let start = #"\"description\":\"Format"#
        let fake = #"\"date\":\"2030-01-01T10:00:00Z\",\"pricing\":\"PAID\",\"entryFee\":{\"currency\":\"EUR\",\"minorUnits\":1},\"address\":\"Nowhere\"}"#
        let expected = try page(Self.described)
        let quoted = fake.replacing(#"\""#, with: #"\\\""#)
        #expect(try page(Self.described, (start, #"\"description\":\""# + quoted + " Format")) == expected)
        #expect(try page(Self.described, (start, #"\"description\":\""# + fake + " Format")) == expected)
        #expect(try page(Self.described, (#"\n2:[["#, #"\n3:T99,"# + fake + #"\n2:[["#)) == expected)
        // Also when the event has no date of its own.
        let undated = try page(Self.described, (#"\n2:[["#, #"\n3:T99,"# + fake + #"\n2:[["#),
                               (#"\"date\":\"2026-12-28T16:00:00Z\",\"pricing\""#, #"\"pricing\""#))
        #expect(undated?.date == nil)
        #expect(undated?.address == expected?.address)
    }

    @Test func theVisibleTextOfTheOrganiserIsNotRead() throws {
        let expected = try page(Self.described)
        let fake = "Best of 1\n•\n9 Rounds\n•\n€99 &lt;/p&gt;&lt;h2&gt; &quot;date&quot;"
        #expect(try page(Self.described, ("Format: 1vs1 Constructed (3 Runden)\n", fake)) == expected)
    }

    /// Nothing after the block is taken, whatever is missing in it.
    @Test func whatFollowsTheBlockIsNotRead() throws {
        let after = ">Contact</h2><span>Best of 3</span><span>•</span><span>8 Rounds</span>"
        let row = #"<span>Best of 1</span><span aria-hidden="true">•</span><span>3 Rounds</span><span aria-hidden="true">•</span><span>€7</span>"#
        var expected = try expectedPlain()
        expected.bestOf = nil
        expected.plannedRounds = nil
        #expect(try page(Self.plain, (">Contact</h2>", after), (row, "")) == expected)
        #expect(try page(Self.plain, (row, row + #"<span aria-hidden="true">•</span><span>8 Rounds</span>"#)) == expectedPlain())
    }

    /// Next.js cuts its data into several scripts wherever it likes.
    @Test func dataCutIntoTwoScripts() throws {
        let cut = #""])</script><script>self.__next_f.push([1,""#
        #expect(try page(Self.plain, ("12345 Beispielstadt, Germany\\\"", "12345 " + cut + "Beispielstadt, Germany\\\"")) == expectedPlain())
        #expect(try page(Self.plain, (#"17:00:00Z\",\"pricing"#, "17:0" + cut + #"0:00Z\",\"pricing"#)) == expectedPlain())
    }

    // MARK: Any bytes

    @Test(arguments: [described, begun]) func brokenBytesDoNotCrash(name: String) throws {
        let whole = Data(try html(name).utf8)
        for end in 0...whole.count { _ = EventPageReader.page(whole.prefix(end)) }
        // A slice's indices do not start at 0.
        #expect(EventPageReader.page(whole.dropFirst(15)) == EventPageReader.page(whole))
        var random = SplitMix(state: 6)
        for _ in 0..<2_000 {
            var bytes = whole
            for _ in 0..<(1 + random.next() % 12) {
                let at = Int(random.next() % UInt64(bytes.count))
                switch random.next() % 3 {
                case 0: bytes[at] = UInt8(truncatingIfNeeded: random.next())
                case 1: bytes.remove(at: at)
                default: bytes.insert([0x22, 0x5C, 0x3C, 0x3E, 0x7B, 0x26][Int(random.next() % 6)], at: at)
                }
            }
            _ = EventPageReader.page(bytes)
        }
    }

    @Test func aPageThatIsNotUTF8() throws {
        let bytes = try #require(try html().data(using: .windowsCP1252))
        let read = try #require(EventPageReader.page(bytes))
        #expect(read.name == "Nexus Night")
        #expect(read.date == (try instant("2026-12-28T17:00:00Z")))
    }

    @Test func aPageOverTheLimitIsNotRead() throws {
        let page = Data(try html().utf8)
        let room = EventPageReader.largestPage - page.count
        #expect(EventPageReader.page(page + Data(repeating: 0x20, count: room)) == (try expectedPlain()))
        let over = page + Data(repeating: 0x20, count: room + 1)
        let time = ContinuousClock().measure { #expect(EventPageReader.page(over) == nil) }
        #expect(time < .seconds(1))
    }

    /// 250 KB of what a careless search would go over again and again. The bound is wide: a busy Mac stays far below it.
    @Test(arguments: ["<", "<h1", "<h1>", "&", "&#", "\"", "\\", #"\""#, "{", "[", "<span>•</span>", "<!--", "Event Details</h2>",
                      "<script>self.__next_f.push([1,\"", "self.__next_f.push([1,\"\"])", #"\"pricing\":\"P\",\"entryFee\":{"#,
                      #"\"config\":{"#, #"\"config\":{},\"pricing\":\"P\","#, #"\"date\":\""#, "\u{0}", " "])
    func hardPagesAreReadInTime(piece: String) throws {
        let filler = String(repeating: piece, count: 250_000 / piece.utf8.count)
        let text = try html()
        let pages = [filler, "<h1>" + filler, text + filler,
                     text.replacing("Event Details</h2>", with: "Event Details</h2>" + filler),
                     text.replacing(#"\"description\":\""#, with: #"\"description\":\""# + filler)]
        for page in pages {
            let data = Data(page.utf8)
            let time = ContinuousClock().measure { _ = EventPageReader.page(data) }
            #expect(time < .seconds(10), "\(piece): \(time)")
        }
    }
}

/// A seeded generator: the same bytes in every run.
private struct SplitMix {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

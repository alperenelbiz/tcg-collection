import Foundation

/// What an event's public page says of the event. What it does not say is nil.
nonisolated struct EventPage: Sendable, Equatable {
    var name: String
    var store, address, type, format, fee: String?
    var date: Date?
    var bestOf, plannedRounds: Int?
}

/// Reads the page of one event on playriftbound.com, in English. Three places are read, each on its own, so one that changed
/// leaves only its fields empty:
/// - the title (`<h1>`) and the store's line right before it;
/// - the block "Event Details": the type, the address, the format's line, the line "Best of 1 • 3 Rounds • €7". Reading
///   stops at the fee: the store's contacts and the registered players come after it;
/// - the page's script data: the `date`, `entryFee` and `address` of that block.
/// Once the event has begun the page shows its rounds and has no such block; its script data then holds all of it
/// (`Config`, `tournamentLocation`).
/// The page is anything the network brought: every search goes forward once, without regular expressions.
nonisolated enum EventPageReader {
    /// The pages seen have about 230 KB; one over this is not read.
    static let largestPage = 2_000_000
    /// A longer text is not what its field is for, and counts as missing.
    static let longestField = 300

    /// nil: no event on this page.
    static func page(_ data: Data) -> EventPage? {
        guard data.count <= largestPage else { return nil }
        // Through a String: bytes that are not UTF-8 become a replacement character, which the JSON reader takes.
        let html = Array(String(decoding: data, as: UTF8.self).utf8)
        guard let title = find("<h1", in: html[...]), let titleEnd = find("</h1>", in: html[title.upperBound...]),
              let name = clean(elements(html[title.lowerBound..<titleEnd.upperBound]).map(\.text).joined(separator: " ")),
              name.count <= longestField else { return nil }
        let block = detailsBlock(html, from: titleEnd.upperBound), facts = Self.facts(scriptData(html))
        guard block != nil || facts != nil else { return nil }
        let details = Self.details(block ?? [])
        func field(_ text: String?) -> String? { text.flatMap { $0.count <= longestField ? $0 : nil } }
        return EventPage(name: name, store: field(Self.store(html[..<title.lowerBound])), address: field(facts?.address),
                         type: field(details.type ?? facts?.config?.type), format: field(details.format ?? facts?.config?.format),
                         fee: facts?.fee, date: facts?.date, bestOf: details.bestOf ?? facts?.config?.bestOf,
                         plannedRounds: details.plannedRounds ?? facts?.config?.plannedRounds)
    }

    // MARK: The visible text

    /// A text of the page and the name of the tag right before it ("" after a closing tag).
    private struct Element {
        var tag: String
        var text: String
    }

    /// The `<span>` that ends where the title begins.
    private static func store(_ before: ArraySlice<UInt8>) -> String? {
        let close = Array("</span>".utf8)
        guard before.suffix(close.count).elementsEqual(close) else { return nil }
        let inside = before.dropLast(close.count)
        guard let start = inside.lastIndex(of: UInt8(ascii: ">")) else { return nil }
        return clean(unescaped(inside[(start + 1)...]))
    }

    /// The texts from the heading "Event Details" to the next heading.
    private static func detailsBlock(_ html: [UInt8], from start: Int) -> [Element]? {
        guard let heading = find("Event Details</h2>", in: html[start...]) else { return nil }
        let ends = ["<h2", "<script"].compactMap { find($0, in: html[heading.upperBound...])?.lowerBound }
        return elements(html[heading.upperBound..<(ends.min() ?? html.count)])
    }

    private struct Details {
        var type, format: String?
        var bestOf, plannedRounds: Int?
    }

    /// The organiser's own text and the times are `<p>`, the address is a link, everything else is `<span>`. The bullets say
    /// where the rows are: without one nothing is read, since the store's contacts may stand here under another heading.
    private static func details(_ block: [Element]) -> Details {
        var details = Details()
        guard let firstBullet = block.firstIndex(where: { $0.tag == "span" && $0.text == bullet }) else { return details }
        // The format's line comes right after the address. A link with other text after it is the organiser's or a contact:
        // then the line with the first bullet is the format's, if the games' line is there too.
        let address = block[..<firstBullet].lastIndex { $0.tag != "span" }.flatMap { block[$0].tag == "a" ? $0 : nil }
        var next = address.map { $0 + 1 } ?? max(firstBullet - 1, 0)
        details.type = block[..<(address ?? next)].last { $0.tag == "span" }?.text

        /// The texts of one line, which bullets hold together.
        func line() -> [String] {
            var texts: [String] = []
            while next < block.count, block[next].tag == "span" {
                texts.append(block[next].text)
                next += 1
                guard next + 1 < block.count, block[next].text == bullet else { break }
                next += 1
            }
            return texts
        }

        var texts = line()
        let format = texts.prefix { bestOf($0) == nil && rounds($0) == nil && !isFee($0) }
        if !format.isEmpty { details.format = format.joined(separator: ", ") }
        if format.count == texts.count { texts = line() } else { texts.removeFirst(format.count) }
        guard address != nil || texts.contains(where: { bestOf($0) != nil || rounds($0) != nil }) else { return Details() }
        for text in texts {
            if let games = bestOf(text) {
                details.bestOf = [1, 3].contains(games) ? games : nil
            } else if let count = rounds(text) {
                details.plannedRounds = (1...EventDraft.mostRounds).contains(count) ? count : nil
            } else {
                break   // the fee
            }
        }
        return details
    }

    private static let bullet = "•"

    private static func bestOf(_ text: String) -> Int? {
        text.hasPrefix("Best of ") ? Int(text.dropFirst("Best of ".count)) : nil
    }

    private static func rounds(_ text: String) -> Int? {
        for word in [" Rounds", " Round"] where text.hasSuffix(word) { return Int(text.dropLast(word.count)) }
        return nil
    }

    /// "€7", "7 SEK", "Free".
    private static func isFee(_ text: String) -> Bool {
        if text == "Free" || text.unicodeScalars.contains(where: { $0.properties.generalCategory == .currencySymbol }) { return true }
        let parts = text.split(separator: " ")
        func isCode(_ part: Substring) -> Bool { part.utf8.count == 3 && part.utf8.allSatisfy { (0x41...0x5A).contains($0) } }
        func isAmount(_ part: Substring) -> Bool { part.utf8.allSatisfy { (0x30...0x39).contains($0) || $0 == 0x2E || $0 == 0x2C } }
        return parts.count == 2 && (isCode(parts[0]) && isAmount(parts[1]) || isAmount(parts[0]) && isCode(parts[1]))
    }

    /// The texts between the tags, without the blank ones. A comment does not end a text.
    private static func elements(_ html: ArraySlice<UInt8>) -> [Element] {
        var found: [Element] = [], tag = "", text: [UInt8] = [], at = html.startIndex
        func endText() {
            if let clean = Self.clean(unescaped(text[...])) { found.append(Element(tag: tag, text: clean)) }
            text = []
        }
        while let open = html[at...].firstIndex(of: UInt8(ascii: "<")) {
            text += html[at..<open]
            if html[open...].starts(with: "<!--".utf8) {
                guard let end = find("-->", in: html[(open + 4)...]) else { break }
                at = end.upperBound
                continue
            }
            endText()
            guard let close = html[open...].firstIndex(of: UInt8(ascii: ">")) else { return found }
            let name = html[(open + 1)..<close].prefix(10).prefix { $0 != UInt8(ascii: " ") }
            tag = name.first == UInt8(ascii: "/") ? "" : String(decoding: name, as: UTF8.self)
            at = close + 1
        }
        endText()
        return found
    }

    /// The HTML entities a page of React has: the five of markup and any by number.
    private static func unescaped(_ html: ArraySlice<UInt8>) -> String {
        var result: [UInt8] = [], rest = html
        while let mark = rest.firstIndex(of: UInt8(ascii: "&")) {
            result += rest[..<mark]
            rest = rest[(mark + 1)...]
            if let end = rest.prefix(10).firstIndex(of: UInt8(ascii: ";")),
               let character = entity(String(decoding: rest[..<end], as: UTF8.self)) {
                result += Array(String(character).utf8)
                rest = rest[(end + 1)...]
            } else {
                result.append(UInt8(ascii: "&"))
            }
        }
        return String(decoding: result + rest, as: UTF8.self)
    }

    private static func entity(_ name: String) -> Character? {
        switch name {
        case "amp": return "&"
        case "lt": return "<"
        case "gt": return ">"
        case "quot": return "\""
        case "apos": return "'"
        case "nbsp": return " "
        default:
            guard name.first == "#" else { return nil }
            let digits = name.dropFirst()
            let code = digits.first == "x" || digits.first == "X" ? UInt32(digits.dropFirst(), radix: 16) : UInt32(digits)
            return code.flatMap(Unicode.Scalar.init).map(Character.init)
        }
    }

    private static func clean(_ text: String) -> String? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    // MARK: The script data

    private struct Facts: Decodable {
        var date: Date?
        var fee, address: String?
        var config: Config?

        private struct Amount: Decodable {
            var currency: String
            var minorUnits: Int
        }
        private struct Location: Decodable { var formattedAddress: String }
        private enum CodingKeys: String, CodingKey { case entryFee, address, tournamentLocation }

        init() {}

        /// A member of another kind than expected is none.
        init(from decoder: Decoder) throws {
            let members = try decoder.container(keyedBy: CodingKeys.self)
            if let amount = try? members.decode(Amount.self, forKey: .entryFee) {
                fee = EventPageReader.fee(amount.minorUnits, amount.currency)
            }
            // A leading "$" is a mark of the page's data ("$undefined", a reference), not an address.
            address = ((try? members.decode(String.self, forKey: .address))
                ?? (try? members.decode(Location.self, forKey: .tournamentLocation))?.formattedAddress)
                .flatMap { $0.hasPrefix("$") ? nil : EventPageReader.clean($0) }
        }
    }

    /// How the event is played, in the site's code words: `"format":"CONSTRUCTED","matchFormat":"BO3","roundCount":3`….
    private struct Config: Decodable {
        var type, format: String?
        var bestOf, plannedRounds: Int?

        private enum CodingKeys: String, CodingKey { case tournamentType, format, playerFormat, structure, matchFormat, roundCount }

        init(from decoder: Decoder) throws {
            let members = try decoder.container(keyedBy: CodingKeys.self)
            func text(_ key: CodingKeys) -> String? { try? members.decode(String.self, forKey: key) }
            type = text(.tournamentType).flatMap(EventPageReader.words)
            let parts = [text(.format), text(.playerFormat), text(.structure)].compactMap { $0.flatMap(EventPageReader.words) }
            format = parts.isEmpty ? nil : parts.joined(separator: ", ")
            bestOf = ["BO1": 1, "BO3": 3][text(.matchFormat) ?? ""]
            plannedRounds = (try? members.decode(Int.self, forKey: .roundCount)).flatMap { (1...EventDraft.mostRounds).contains($0) ? $0 : nil }
        }
    }

    /// A code word as the site writes it before the event: "CONSTRUCTED" is "Constructed", "ONE_V_ONE" is "1v1".
    private static func words(_ code: String) -> String? {
        if let known = ["NEXUS_NIGHT": "Nexus Nights", "ONE_V_ONE": "1v1", "TWO_V_TWO": "2v2"][code] { return known }
        guard !code.isEmpty, code.utf8.allSatisfy({ (0x41...0x5A).contains($0) || (0x30...0x39).contains($0) || $0 == 0x5F }) else { return nil }
        return clean(code.split(separator: "_").map { $0.prefix(1) + $0.dropFirst().lowercased() }.joined(separator: " "))
    }

    /// Next.js writes its data as the string literals of `self.__next_f.push([1,"…"])`, cut anywhere: here in one piece.
    private static func scriptData(_ html: [UInt8]) -> [UInt8] {
        var data: [UInt8] = [], at = 0
        while let push = find(#"self.__next_f.push([1,""#, in: html[at...]) {
            var end = push.upperBound
            while end < html.count, html[end] != UInt8(ascii: "\"") { end += html[end] == UInt8(ascii: "\\") ? 2 : 1 }
            guard end < html.count else { break }
            if let text = try? JSONDecoder().decode(String.self, from: Data(html[(push.upperBound - 1)...end])) { data += text.utf8 }
            at = end + 1
        }
        return data
    }

    /// The event's `…"date":"<instant>","pricing":"PAID","entryFee":{…},"address":"…"…}`. "pricing" finds it, because each
    /// of the others may be missing. Of an event that has begun: `…"date":"<instant>","config":{…},"pricing":"PAID",
    /// "entryFee":{…},"tournamentLocation":{…}}`. The last one counts: a long text of the organiser, which may hold anything, is written
    /// as a raw line before the data that uses it (a short one is a JSON string, whose quotes have a backslash).
    private static func facts(_ data: [UInt8]) -> Facts? {
        let key = #""pricing":""#
        var found: (at: Int, date: Date?, config: Config?)?, at = 0
        while let match = find(key, in: data[at...]) {
            at = match.upperBound
            let config = Self.config(before: match.lowerBound, in: data)
            let date = Self.date(before: config?.start ?? match.lowerBound, in: data)
            let value = data[at...].prefix(longestValue)
            let follows = value.firstIndex(of: UInt8(ascii: "\"")).map { data[($0 + 1)...] }
            let isEvent = follows.map { $0.starts(with: #","entryFee":"#.utf8) || $0.starts(with: #","address":"#.utf8) } ?? false
            if date != nil || isEvent { found = (match.lowerBound, date, config?.value) }
        }
        guard let found else { return nil }
        let read = objectEnd(data, from: found.at)
            .flatMap { try? JSONDecoder().decode(Facts.self, from: Data("{".utf8) + data[found.at...$0]) }
        var facts = read ?? Facts()
        facts.date = found.date
        facts.config = found.config
        return facts
    }

    /// The `"config":{…},` that ends at `end`, and where it starts.
    private static func config(before end: Int, in data: [UInt8]) -> (start: Int, value: Config?)? {
        guard data[..<end].suffix(2).elementsEqual("},".utf8) else { return nil }
        let key = #""config":{"#
        var start: Int?, near = data[..<end].suffix(longestConfig)
        while let match = find(key, in: near) {
            start = match.lowerBound
            near = near[match.upperBound...]
        }
        guard let start, objectEnd(data, from: start + key.utf8.count) == end - 2 else { return nil }
        return (start, try? JSONDecoder().decode(Config.self, from: Data(data[(start + key.utf8.count - 1)..<(end - 1)])))
    }

    /// About four times one seen.
    private static let longestConfig = 2_000

    /// Longer than any instant and any kind of price.
    private static let longestValue = 40

    /// The value of the `"date":"…",` that ends at `end`.
    private static func date(before end: Int, in data: [UInt8]) -> Date? {
        guard data[..<end].suffix(2).elementsEqual("\",".utf8) else { return nil }
        let before = data[..<(end - 2)]
        guard let quote = before.suffix(longestValue).lastIndex(of: UInt8(ascii: "\"")),
              before[..<quote].suffix(7).elementsEqual("\"date\":".utf8) else { return nil }
        let text = String(decoding: before[(quote + 1)...], as: UTF8.self).replacing(".000Z", with: "Z")
        // The parser takes other forms too (an offset, a day that does not exist): only the page's form is a date.
        guard let date = try? Date(text, strategy: .iso8601), date.formatted(.iso8601) == text else { return nil }
        return date
    }

    /// The index of the brace that closes the object `start` lies in; nil when it is not near.
    private static func objectEnd(_ data: [UInt8], from start: Int) -> Int? {
        var depth = 1, inString = false, at = start
        let limit = min(data.count, start + 10_000)
        while at < limit {
            switch data[at] {
            case UInt8(ascii: "\\") where inString: at += 1
            case UInt8(ascii: "\""): inString.toggle()
            case UInt8(ascii: "{") where !inString: depth += 1
            case UInt8(ascii: "}") where !inString:
                depth -= 1
                if depth == 0 { return at }
            default: break
            }
            at += 1
        }
        return nil
    }

    /// "€7", "€12.50", "12.50 SEK": as the page shows a fee, with the code for a currency without a sign here.
    private static func fee(_ minorUnits: Int, _ currency: String) -> String? {
        guard minorUnits >= 0, currency.utf8.count == 3, currency.utf8.allSatisfy({ (0x41...0x5A).contains($0) })
        else { return nil }
        // Currencies without cents (ISO 4217).
        if ["JPY", "KRW", "VND", "CLP", "ISK"].contains(currency) { return "\(minorUnits) \(currency)" }
        let (whole, cents) = minorUnits.quotientAndRemainder(dividingBy: 100)
        let amount = cents == 0 ? "\(whole)" : "\(whole)." + (cents < 10 ? "0" : "") + "\(cents)"
        let sign = ["EUR": "€", "USD": "$", "GBP": "£"][currency]
        return sign.map { $0 + amount } ?? "\(amount) \(currency)"
    }

    // MARK: Searching

    /// The first place of `text` in `bytes`.
    private static func find(_ text: String, in bytes: ArraySlice<UInt8>) -> Range<Int>? {
        let wanted = Array(text.utf8)
        return bytes.withUnsafeBytes { all in
            guard let base = all.baseAddress, let place = memmem(base, all.count, wanted, wanted.count) else { return nil }
            let start = bytes.startIndex + (UnsafeRawPointer(place) - base)
            return start..<(start + wanted.count)
        }
    }
}

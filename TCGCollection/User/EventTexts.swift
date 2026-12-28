import Foundation

/// The words and numbers the events' screens show. Pure. English, a day of 24 hours.
nonisolated enum EventTexts {
    /// "Jan 9"; with its year once that is over.
    static func day(_ date: Date, today: String, in zone: TimeZone) -> String {
        text(date, EventRules.day(date, in: zone).prefix(4) < today.prefix(4) ? "MMM d, yyyy" : "MMM d", in: zone)
    }

    static func fullDay(_ date: Date, in zone: TimeZone) -> String { text(date, "MMM d, yyyy", in: zone) }
    static func time(_ date: Date, in zone: TimeZone) -> String { text(date, "HH:mm", in: zone) }
    /// "Saturday 15:00".
    static func weekday(_ date: Date, in zone: TimeZone) -> String { text(date, "EEEE HH:mm", in: zone) }
    /// "Dec", and "DEC" over the iPhone's number.
    static func monthName(_ date: Date, in zone: TimeZone) -> String { text(date, "MMM", in: zone) }
    static func month(_ date: Date, in zone: TimeZone) -> String { monthName(date, in: zone).uppercased() }
    static func dayNumber(_ date: Date, in zone: TimeZone) -> String { text(date, "d", in: zone) }

    private static func text(_ date: Date, _ format: String, in zone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = zone
        formatter.dateFormat = format
        return formatter.string(from: date)
    }

    /// "Constructed, 1v1, Swiss": the last part, when it is "Swiss", says how the rounds are paired; the rest is the format.
    static func format(_ text: String?) -> (rest: String?, pairing: String?) {
        guard let text else { return (nil, nil) }
        let parts = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let last = parts.last, last.lowercased() == "swiss" else { return (text, nil) }
        return (EventDraft.text(parts.dropLast().joined(separator: ", ")), last)
    }

    /// "Swiss, best of 1".
    static func roundsKind(format: String?, bestOf: Int?) -> String? {
        switch (Self.format(format).pairing, bestOf) {
        case (let pairing?, let bestOf?): "\(pairing), best of \(bestOf)"
        case (let pairing?, nil): pairing
        case (nil, let bestOf?): "Best of \(bestOf)"
        case (nil, nil): nil
        }
    }

    /// "2 of 3".
    static func rounds(_ count: Int, of planned: Int?) -> String { planned.map { "\(count) of \($0)" } ?? "\(count)" }

    static func wantsRound(_ count: Int, of planned: Int?) -> Bool { planned.map { count < $0 } ?? true }

    static func cards(_ count: Int) -> String { count == 1 ? "1 card" : "\(count) cards" }

    static func unreadable(_ count: Int) -> String? {
        switch count {
        case ..<1: nil
        case 1: "1 event cannot be read."
        default: "\(count) events cannot be read."
        }
    }

    /// Whom a round was against; no name when that was not entered.
    static func opponent(_ round: EventRound, legends: [Legend]) -> (name: String?, domains: [Domain]) {
        if round.result == .bye { return ("Bye", []) }
        guard let opponent = round.opponent else { return (nil, []) }
        let legend = opponent.cardKey.map { key in legends.first { $0.id == key } } ?? Legends.match(opponent.name, in: legends)
        guard let legend else { return (EventDraft.text(opponent.name), []) }
        return (Legends.shortName(legend, among: legends), legend.domains)
    }

    static func turn(_ round: EventRound) -> String? { round.wentFirst.map { $0 ? "went first" : "went second" } }

    static func result(_ round: EventRound) -> String {
        switch round.result {
        case .won, .bye: "Won"
        case .lost: "Lost"
        case .draw: "Draw"
        }
    }
}

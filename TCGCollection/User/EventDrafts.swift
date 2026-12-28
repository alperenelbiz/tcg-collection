import Foundation

/// The form of an event: what is typed, before anything of it is saved.
nonisolated struct EventDraft: Sendable, Equatable {
    /// `kept`: the copy the event has already stays as it is.
    enum DeckChoice: Sendable, Hashable { case kept, none, deck(String) }

    /// The text of the link field.
    var link = ""
    var linkID: String?
    /// One sentence under the link field: why the link gave nothing.
    var note: String?
    var name = ""
    /// Nil: not chosen. Then there is nothing to add.
    var date: Date?
    var store = ""
    var address = ""
    var type = ""
    var format = ""
    var fee = ""
    var bestOf: Int?
    var plannedRounds: Int?
    var deck = DeckChoice.none

    static let mostRounds = 20

    init() {}

    init(_ event: GameEvent) {
        linkID = event.linkID
        name = event.name
        date = event.date
        store = event.store ?? ""
        address = event.address ?? ""
        type = event.type ?? ""
        format = event.format ?? ""
        fee = event.fee ?? ""
        bestOf = event.bestOf
        plannedRounds = event.plannedRounds
        deck = event.deck == nil ? .none : .kept
    }

    /// A new event with a copy of `deck`; nil without a name or a date.
    func event(id: String, deck: Deck?) -> GameEvent? {
        guard let date else { return nil }
        return changing(GameEvent(id: id, name: "", date: Self.minute(date), rounds: []), deck: deck)
    }

    /// `event` with what was changed in the form since it was `opened`; the rest stays as it is now, also what another
    /// device wrote meanwhile. `deck`: the one chosen, as it is now; nil when it is gone, and the event keeps its own. Nil
    /// without a name or a date.
    func changing(_ event: GameEvent, from opened: EventDraft = .init(), deck chosen: Deck?) -> GameEvent? {
        guard let name = Self.text(name), let date else { return nil }
        var event = event
        if self.name != opened.name { event.name = name }
        // The form does not show seconds.
        if date != opened.date { event.date = Self.minute(date) }
        if store != opened.store { event.store = Self.text(store) }
        if address != opened.address { event.address = Self.text(address) }
        if type != opened.type { event.type = Self.text(type) }
        if format != opened.format { event.format = Self.text(format) }
        if fee != opened.fee { event.fee = Self.text(fee) }
        if linkID != opened.linkID { event.linkID = linkID }
        if bestOf != opened.bestOf { event.bestOf = bestOf }
        if plannedRounds != opened.plannedRounds {
            event.plannedRounds = plannedRounds.flatMap { (1...Self.mostRounds).contains($0) ? $0 : nil }
        }
        if deck != opened.deck {
            switch deck {
            case .kept: break
            case .none: event.deck = nil
            case .deck: if let chosen { event.deck = EventDeck(chosen) }
            }
        }
        return event
    }

    /// Without the space around it; nil when nothing is left.
    static func text(_ text: String) -> String? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    private static func minute(_ date: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
    }

    /// What a number field holds after `typed`: its digits as a number from 1 to `most`; the `old` one for a larger number.
    static func number(_ typed: String, most: Int, else old: Int?) -> Int? {
        let digits = typed.filter { ("0"..."9").contains($0) }
        guard !digits.isEmpty else { return nil }
        guard let number = Int(digits), number <= most else { return old }
        return number == 0 ? nil : number
    }

    /// The next full hour, but still today: late in the evening the last one.
    static func nextHour(_ now: Date, in zone: TimeZone) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let hour = calendar.dateInterval(of: .hour, for: now)?.start ?? now
        let next = hour.addingTimeInterval(3600)
        return calendar.isDate(next, inSameDayAs: now) ? next : hour
    }
}

/// The place sheet's two numbers.
nonisolated struct PlaceDraft: Sendable, Equatable {
    var place: Int?
    var players: Int?

    static let most = 99_999

    var isValid: Bool {
        guard let place, let players else { return true }
        return place <= players
    }
}

/// An event's notes as typed, over the notes they were typed into (`base`).
nonisolated struct NotesDraft: Codable, Sendable, Equatable {
    var base: String
    var text: String

    /// The notes to save over `stored`: the text; under notes that changed meanwhile, after a blank line. Nil when there is
    /// nothing to save.
    func notes(over stored: String) -> String? {
        if text == stored || text == base { return nil }
        if stored == base || stored.isEmpty { return text }
        return text.isEmpty ? nil : stored + "\n\n" + text
    }
}

/// What was typed for an event and not saved yet, kept on this device until it is.
nonisolated struct EventDrafts {
    private let defaults: UserDefaults

    init(_ defaults: UserDefaults) { self.defaults = defaults }

    subscript(notes event: String) -> NotesDraft? {
        get { defaults.data(forKey: Self.notesKey(event)).flatMap { try? JSONDecoder().decode(NotesDraft.self, from: $0) } }
        nonmutating set { defaults.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.notesKey(event)) }
    }

    private static func notesKey(_ event: String) -> String { "eventNotes-\(event)" }
}

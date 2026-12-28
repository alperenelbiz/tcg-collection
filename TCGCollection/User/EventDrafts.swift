import Foundation

/// The form of an event: what is typed, before anything of it is saved.
nonisolated struct EventDraft: Sendable, Equatable {
    /// `kept`: the copy the event has already stays as it is.
    enum DeckChoice: Sendable, Hashable { case kept, none, deck(String) }

    /// The text of the link field.
    var link = ""
    var linkID: String?
    /// One sentence under the link field: why the link gave nothing, or that its event is there already.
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

    init(_ page: EventPage, link: String, linkID: String) {
        self.link = link
        self.linkID = linkID
        name = page.name
        date = page.date
        store = page.store ?? ""
        address = page.address ?? ""
        type = page.type ?? ""
        format = page.format ?? ""
        fee = page.fee ?? ""
        bestOf = page.bestOf
        plannedRounds = page.plannedRounds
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

    /// Takes the fields of `page`, also the empty ones, but for those that differ from `base`: these he changed.
    mutating func fill(from page: EventDraft, base: inout EventDraft) {
        func take<Value: Equatable>(_ field: WritableKeyPath<EventDraft, Value>) {
            guard self[keyPath: field] == base[keyPath: field] else { return }
            self[keyPath: field] = page[keyPath: field]
            base[keyPath: field] = page[keyPath: field]
        }
        take(\.name)
        take(\.date)
        take(\.store)
        take(\.address)
        take(\.type)
        take(\.format)
        take(\.fee)
        take(\.bestOf)
        take(\.plannedRounds)
    }

    /// `event` with what he changed here since `base`.
    func laid(on event: EventDraft, from base: EventDraft) -> EventDraft {
        var draft = event
        func take<Value: Equatable>(_ field: WritableKeyPath<EventDraft, Value>) {
            if self[keyPath: field] != base[keyPath: field] { draft[keyPath: field] = self[keyPath: field] }
        }
        take(\.name)
        take(\.date)
        take(\.store)
        take(\.address)
        take(\.format)
        take(\.fee)
        take(\.bestOf)
        take(\.plannedRounds)
        take(\.deck)
        return draft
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

/// The games of a round, the user's first.
nonisolated struct RoundScore: Codable, Sendable, Hashable {
    var won: Int
    var lost: Int

    var text: String { "\(won)–\(lost)" }
}

/// The sheet of a round: what is typed, before anything of it is saved. Kept on the device as JSON, in `KeptRound`: a new
/// field of either must be optional, or decoded with a default, else no draft that waits there can be read any more.
nonisolated struct RoundDraft: Codable, Sendable, Equatable {
    /// The text of the field.
    var opponent = ""
    /// The legend the text means.
    var cardKey: String?
    var result: RoundResult? {
        didSet {
            // A bye keeps them, in case "Bye" was a slip; they are not saved with it.
            guard result != .bye else { return }
            beforeBye = nil
            if let games, !Self.games(for: result, bestOf: 3).contains(games) { self.games = nil }
        }
    }
    /// What "Bye" took the place of, for its second press.
    private var beforeBye: RoundResult?
    var games: RoundScore?
    var wentFirst: Bool?
    var note = ""

    init() {}

    init(_ opponent: Opponent) { choose(opponent) }

    init(_ round: EventRound) {
        result = round.result
        if let met = round.opponent { choose(met) }
        if let won = round.gamesWon, let lost = round.gamesLost { games = RoundScore(won: won, lost: lost) }
        wentFirst = round.wentFirst
        note = round.note ?? ""
    }

    /// The scores a result can have; none for a best of 1.
    static func games(for result: RoundResult?, bestOf: Int?) -> [RoundScore] {
        guard bestOf == 3 else { return [] }
        return switch result {
        case .won: [.init(won: 2, lost: 0), .init(won: 2, lost: 1), .init(won: 1, lost: 0)]
        case .lost: [.init(won: 0, lost: 2), .init(won: 1, lost: 2), .init(won: 0, lost: 1)]
        case .draw: [.init(won: 1, lost: 1)]
        case .bye, nil: []
        }
    }

    /// "Bye", on and off.
    mutating func toggleBye() {
        if result == .bye {
            result = beforeBye
        } else {
            beforeBye = result
            result = .bye
        }
    }

    // MARK: The opponent

    /// The field also writes its own text back: that changes nothing.
    mutating func type(_ text: String, legends: [Legend]) {
        guard text != opponent else { return }
        opponent = text
        cardKey = Legends.match(text, in: legends)?.id
    }

    mutating func choose(_ met: Opponent) {
        cardKey = met.cardKey
        // A card saved without a name shows its key.
        opponent = EventDraft.text(met.name) ?? met.cardKey ?? ""
    }

    /// The legends to show under the field: those that begin with the text first.
    static func found(_ text: String, in legends: [Legend], most: Int = 6) -> [Legend] {
        let key = CardName.searchKey(text)
        guard !key.isEmpty else { return [] }
        let found = Legends.found(text, in: legends).map { (legend: $0, begins: CardName.searchKey($0.name).hasPrefix(key)) }
        return Array((found.filter(\.begins) + found.filter { !$0.begins }).map(\.legend).prefix(most))
    }

    /// The one Return takes: its name begins with the text. It is the first of `found`.
    static func taken(_ text: String, in legends: [Legend]) -> Legend? {
        found(text, in: legends, most: 1).first { CardName.searchKey($0.name).hasPrefix(CardName.searchKey(text)) }
    }

    private func met(_ legends: [Legend]) -> Opponent? {
        // Without a card the text may have been typed before the legends were read.
        if cardKey == nil, let legend = Legends.match(opponent, in: legends) { return Opponent(cardKey: legend.id, name: legend.name) }
        guard let name = EventDraft.text(opponent) else { return nil }
        return Opponent(cardKey: cardKey, name: cardKey.flatMap { key in legends.first { $0.id == key }?.name } ?? name)
    }

    // MARK: The round

    /// A new round; nil without a result.
    func round(id: String, legends: [Legend] = []) -> EventRound? {
        result.flatMap { changing(EventRound(id: id, result: $0), from: RoundDraft(), legends: legends) }
    }

    /// `round` with what was changed in the sheet since it was `opened`; the rest stays as it is now. The result and the games
    /// are changed as one. Nil without a result.
    func changing(_ round: EventRound, from opened: RoundDraft, legends: [Legend] = []) -> EventRound? {
        guard let result else { return nil }
        var round = round
        let isOther = opponent != opened.opponent || cardKey != opened.cardKey, hasOtherTurn = wentFirst != opened.wentFirst
        let isScored = result != opened.result || games != opened.games
        // A round that became a bye elsewhere has no place for an opponent chosen here.
        if isScored || round.result == .bye && (isOther || hasOtherTurn) { round.result = result }
        if isOther { round.opponent = met(legends) }
        if games != opened.games { (round.gamesWon, round.gamesLost) = (games?.won, games?.lost) }
        if isScored {
            let fits = Self.games(for: result, bestOf: 3).contains { $0.won == round.gamesWon && $0.lost == round.gamesLost }
            if !fits { (round.gamesWon, round.gamesLost) = (nil, nil) }
        }
        if hasOtherTurn { round.wentFirst = wentFirst }
        if note != opened.note { round.note = EventDraft.text(note) }
        if round.result == .bye { (round.opponent, round.gamesWon, round.gamesLost, round.wentFirst) = (nil, nil, nil, nil) }
        return round
    }

    /// What was changed since `opened`, laid on another state of the round: `changing` for the sheet, as it was typed.
    func laid(on now: RoundDraft, from opened: RoundDraft) -> RoundDraft {
        var draft = now
        let isOther = opponent != opened.opponent || cardKey != opened.cardKey, hasOtherTurn = wentFirst != opened.wentFirst
        if isOther { (draft.opponent, draft.cardKey) = (opponent, cardKey) }
        if hasOtherTurn { draft.wentFirst = wentFirst }
        if note != opened.note { draft.note = note }
        if games != opened.games { draft.games = games }
        // Last: it drops games that do not fit.
        if result != opened.result || games != opened.games || now.result == .bye && (isOther || hasOtherTurn) {
            draft.result = result
            draft.beforeBye = beforeBye
        }
        return draft
    }

    /// The opponent as it is saved, if it was changed: a later look needs no legends to know it again.
    mutating func settleOpponent(from opened: RoundDraft, legends: [Legend]) {
        guard opponent != opened.opponent || cardKey != opened.cardKey, let met = met(legends) else { return }
        choose(met)
    }
}

/// Which round's sheet; `round` nil: a new one.
nonisolated struct RoundKey: Sendable, Hashable {
    let event: String
    let round: String?
}

/// A round's sheet as it lies on the device.
nonisolated struct KeptRound: Codable, Sendable, Equatable {
    /// Of the round; a new one gets it before it is saved, so that no second save adds it again.
    let id: String
    /// What the file has of it, empty for a new round: only what differs from it is written.
    var opened: RoundDraft
    var draft: RoundDraft
    /// What "Save round" wrote last, while the file is not known to have it. This may be its only copy on the device.
    var saved: RoundDraft?

    /// What saving gives over the event's round of now; nil without a result.
    func round(over now: EventRound?, legends: [Legend]) -> EventRound? {
        now.map { draft.changing($0, from: base(for: $0, legends: legends), legends: legends) } ?? draft.round(id: id, legends: legends)
    }

    /// Whether the event of now already has it all.
    func isIn(_ rounds: [EventRound], legends: [Legend]) -> Bool {
        guard let now = rounds.first(where: { $0.id == id }) else { return false }
        return round(over: now, legends: legends) == now
    }

    /// Whether what was saved is still in the event: a refused write takes it out of memory, and so does an undo.
    func hasSaved(in now: EventRound, legends: [Legend]) -> Bool {
        saved.map { $0.changing(now, from: opened, legends: legends) == now } ?? false
    }

    private func base(for now: EventRound, legends: [Legend]) -> RoundDraft {
        hasSaved(in: now, legends: legends) ? saved ?? opened : opened
    }

    /// For the sheet to open with: what was typed, over the round as it is now. Only a round whose file is up to date
    /// (`isWritten`) is the new `opened`: else the changes the file lacks would no longer be known as changes.
    func opening(on now: EventRound?, isWritten: Bool, legends: [Legend]) -> KeptRound {
        var kept = self
        guard let now else {
            kept.saved = nil
            return kept
        }
        let current = RoundDraft(now)
        kept.draft = draft.laid(on: current, from: base(for: now, legends: legends))
        if isWritten { kept.opened = current }
        if isWritten || !hasSaved(in: now, legends: legends) { kept.saved = nil }
        return kept
    }

    /// The file has what was saved: what was typed since is an edit of that.
    var written: KeptRound { KeptRound(id: id, opened: saved ?? opened, draft: draft) }
}

/// What was typed for an event and not saved yet, kept on this device until it is.
nonisolated struct EventDrafts {
    private let defaults: UserDefaults

    init(_ defaults: UserDefaults) { self.defaults = defaults }

    subscript(notes event: String) -> NotesDraft? {
        get { read("eventNotes-\(event)") }
        nonmutating set { write(newValue, "eventNotes-\(event)") }
    }

    /// The rounds of an event, new and stored ones, one entry each.
    subscript(rounds event: String) -> [KeptRound] {
        get { read("eventRounds-\(event)") ?? [] }
        nonmutating set { write(newValue.isEmpty ? nil : newValue, "eventRounds-\(event)") }
    }

    private func read<Value: Decodable>(_ key: String) -> Value? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    private func write<Value: Encodable>(_ value: Value?, _ key: String) {
        defaults.set(value.flatMap { try? JSONEncoder().encode($0) }, forKey: key)
    }
}

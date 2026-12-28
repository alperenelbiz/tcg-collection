import Foundation

/// The rules of an event, pure: the caller says which day today is and in which time zone.
nonisolated enum EventRules {
    /// `yyyy-MM-dd` of `date` in `zone`, in the Gregorian calendar. Two of them compare as their days do.
    static func day(_ date: Date, in zone: TimeZone) -> String {
        // Not a `DateFormatter`: making one is slow, and `sorted` asks for every event.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// It has a round, or its day is over.
    static func isPlayed(_ event: GameEvent, today: String, in zone: TimeZone) -> Bool {
        !event.rounds.isEmpty || day(event.date, in: zone) < today
    }

    /// Whether a change of the event's deck is written into its copy: only while there is no round and no place and its
    /// day is not over.
    static func followsDeck(_ event: GameEvent, today: String, in zone: TimeZone) -> Bool {
        event.place == nil && !isPlayed(event, today: today, in: zone)
    }

    // MARK: The deck's copy

    /// `after` with every deck that differs from `before` written into the copies of the events that follow it. A deck
    /// that is gone changes no copy.
    static func following(_ after: GameUserFile, from before: GameUserFile, today: String, in zone: TimeZone)
        -> GameUserFile {
        let earlier = Dictionary(before.decks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var changed: [String: EventDeck] = [:]
        for deck in after.decks {
            guard let old = earlier[deck.id], old != deck else { continue }
            let copy = EventDeck(deck)
            // Not for a deck only set active: that is no part of the copy.
            if copy != EventDeck(old) { changed[deck.id] = copy }
        }
        var file = after
        for (i, event) in after.events.enumerated() {
            guard let id = event.deck?.id, let copy = changed[id], followsDeck(event, today: today, in: zone) else { continue }
            file.events[i].deck = copy
        }
        return file
    }

    /// `before` and `after`, the files around an edit, with the deck as it is in `before` in every copy it has left behind: a
    /// build without events changes a deck and not its copies, and the first round would keep the old one. Not where the edit
    /// chose the event's deck itself. In both files: an undo of the edit does not bring the old copy back.
    static func withDecksOfNow(before: GameUserFile, after: GameUserFile, today: String, in zone: TimeZone)
        -> (before: GameUserFile, after: GameUserFile) {
        var files = (before: before, after: after)
        for (i, event) in before.events.enumerated() {
            guard let copy = event.deck, followsDeck(event, today: today, in: zone),
                  let live = before.decks.first(where: { $0.id == copy.id }).map({ EventDeck($0) }), live != copy else { continue }
            let place = after.events.firstIndex { $0.id == event.id }
            if let place, after.events[place].deck != copy { continue }
            files.before.events[i].deck = live
            if let place { files.after.events[place].deck = live }
        }
        return files
    }

    /// `after`, an edit of `before` that is upcoming again (a later date, its place or its last round gone): it follows its
    /// deck again, so it gets that deck as it is now, `live`. Not when the edit chose the deck itself, or the deck is gone.
    static func followingAgain(_ after: GameEvent, from before: GameEvent, live: Deck?, today: String, in zone: TimeZone)
        -> GameEvent {
        guard let live, live.id == after.deck?.id, after.deck == before.deck,
              !followsDeck(before, today: today, in: zone), followsDeck(after, today: today, in: zone) else { return after }
        var event = after
        event.deck = EventDeck(live)
        return event
    }

    /// `step`, a file an undo or a redo puts back over `current`, without what it would do to a deck already played: when
    /// the two differ in their decks, each event that no longer follows its deck keeps its copy of now. With equal decks
    /// the step may be "Change deck…" on an event, which it takes back.
    static func keepingPlayedDecks(_ step: GameUserFile, of current: GameUserFile, today: String, in zone: TimeZone)
        -> GameUserFile {
        guard step.decks != current.decks else { return step }
        var file = step
        for event in current.events {
            guard let i = file.events.firstIndex(where: { $0.id == event.id }), file.events[i].deck != event.deck,
                  !followsDeck(event, today: today, in: zone) else { continue }
            file.events[i].deck = event.deck
        }
        return file
    }

    // MARK: Lists

    /// Upcoming soonest first, played newest first; events of one time by their ids.
    static func sorted(_ events: [GameEvent], today: String, in zone: TimeZone)
        -> (upcoming: [GameEvent], played: [GameEvent]) {
        var upcoming: [GameEvent] = [], played: [GameEvent] = []
        for event in events {
            if isPlayed(event, today: today, in: zone) { played.append(event) } else { upcoming.append(event) }
        }
        return (upcoming.sorted { ($0.date, $0.id) < ($1.date, $1.id) },
                played.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date > $1.date })
    }

    /// The round takes the place of the one with its id, else it is the last one.
    static func setting(_ event: GameEvent, round: EventRound) -> GameEvent {
        var event = event
        if let i = event.rounds.firstIndex(where: { $0.id == round.id }) {
            event.rounds[i] = round
        } else {
            event.rounds.append(round)
        }
        return event
    }

    static func removing(_ event: GameEvent, round id: String) -> GameEvent {
        var event = event
        event.rounds.removeAll { $0.id == id }
        return event
    }
}

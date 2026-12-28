import Foundation

/// The sheet of the events that is open, with the game it was opened for: it writes to that game or not at all.
enum EventSheet: Identifiable {
    /// `event` nil: a new one.
    case form(EventDraft, event: String?, game: String)
    /// `round` nil: a new one.
    case round(event: String, round: String?, game: String)
    case place(event: String, game: String)
    case deck(event: String, game: String)
    /// The Mac's; the iPhone's stands in the profile.
    case editMe(game: String)

    var id: String {
        switch self {
        case .form(_, let event, _): "form|\(event ?? "")"
        case .round(let event, let round, _): "round|\(event)|\(round ?? "")"
        case .place(let event, _): "place|\(event)"
        case .deck(let event, _): "deck|\(event)"
        case .editMe: "editMe"
        }
    }
}

/// The pages the events' stack opens.
nonisolated struct EventRoute: Hashable, Sendable { let id: String }
/// The deck as it was played in an event.
nonisolated struct EventDeckRoute: Hashable, Sendable { let event: String }
nonisolated struct MatchupRoute: Hashable, Sendable { let id: String; let deck: String? }

extension AppModel {
    /// Whether an event's sheet or page may write to `game`: as a deck's (`decksWritable`), and the game has events.
    func eventsWritable(game: String) -> Bool {
        GameSections.showsEvents(profile(of: game), game: game) && decksWritable(game: game)
    }

    /// Opens the event's page on the events' list, whatever page was open there.
    func openEvent(_ id: String) {
        guard GameSections.showsEvents(profile(of: gameID), game: gameID) else { return }
        pendingEvent = id
        showRoot(of: .events)
    }

    /// The form of a new event. Without a link it starts at the next full hour; with one the date is the page's to say.
    func newEvent(_ draft: EventDraft = .init()) {
        var draft = draft
        if draft.date == nil, EventDraft.text(draft.link) == nil { draft.date = EventDraft.nextHour(now(), in: library.timeZone) }
        openEventSheet(.form(draft, event: nil, game: gameID))
    }

    func openEventSheet(_ sheet: EventSheet) {
        let game = gameID
        guard eventsWritable(game: game) else { return }
        afterCardSheet { self.eventSheet = sheet }
    }

    // MARK: Writing

    /// "Add event": the event with its deck as it is now, and its page. False when nothing was written.
    func addEvent(_ draft: EventDraft, game: String) -> Bool {
        guard eventsWritable(game: game), let event = draft.event(id: "", deck: chosenDeck(draft.deck, game: game)),
              let id = library.addEvent(event, game: game) else { return false }
        if draft.link == eventLink { eventLink = "" }
        if game == gameID { openEvent(id) }
        return true
    }

    /// The form's "Save". False when nothing could be written: the event is gone, or the game cannot change.
    func saveEvent(_ draft: EventDraft, id: String, game: String) -> Bool {
        guard eventsWritable(game: game) else { return false }
        let deck = chosenDeck(draft.deck, game: game)
        return library.changeEvent(game: game, id: id) { draft.changing($0, deck: deck) ?? $0 }
    }

    /// "Change deck…": a copy of the deck as it is now takes the place of the event's, also in a played event. Nil: no deck.
    func setEventDeck(_ deck: String?, of id: String, game: String) {
        guard eventsWritable(game: game) else { return }
        let copy = deck.flatMap { library.deck(game: game, id: $0) }.map { EventDeck($0) }
        // Deleted while the sheet was open: the event keeps what it has.
        guard deck == nil || copy != nil else { return }
        library.changeEvent(game: game, id: id) { event in
            var event = event
            event.deck = copy
            return event
        }
    }

    func setPlace(_ place: PlaceDraft, of id: String, game: String) {
        guard eventsWritable(game: game), place.isValid else { return }
        library.changeEvent(game: game, id: id) { event in
            var event = event
            event.place = place.place
            event.players = place.players
            return event
        }
    }

    /// Its typed notes are saved first, so an undo brings them back too.
    func deleteEvent(_ id: String, game: String) {
        guard eventsWritable(game: game) else { return }
        saveNotes(of: id, game: game)
        library.removeEvent(game: game, id: id)
    }

    private func chosenDeck(_ choice: EventDraft.DeckChoice, game: String) -> Deck? {
        if case .deck(let id) = choice { library.deck(game: game, id: id) } else { nil }
    }

    // MARK: Notes

    /// The notes to show in the field: the saved ones, or what was typed and never saved.
    func shownNotes(of id: String, game: String) -> String {
        let stored = library.event(game: game, id: id)?.notes ?? ""
        return eventDrafts[notes: id]?.notes(over: stored) ?? stored
    }

    /// A keystroke in the notes: kept on this device until `saveNotes`.
    func typed(_ text: String, notesOf id: String, game: String) {
        let base = eventDrafts[notes: id]?.base ?? library.event(game: game, id: id)?.notes ?? ""
        eventDrafts[notes: id] = NotesDraft(base: base, text: text)
    }

    /// Writes what was typed into the event. While that cannot be, it stays kept.
    func saveNotes(of id: String, game: String) {
        guard let draft = eventDrafts[notes: id], eventsWritable(game: game),
              let event = library.event(game: game, id: id) else { return }
        if let notes = draft.notes(over: event.notes ?? "") {
            let saved = library.changeEvent(game: game, id: id) { event in
                var event = event
                event.notes = EventDraft.text(notes) == nil ? nil : notes
                return event
            }
            guard saved else { return }
        }
        eventDrafts[notes: id] = nil
    }

    // MARK: Legends

    /// Reads the catalog's legends once per `catalogVersion`. A failed read keeps the last ones, and the next call tries again.
    func readLegends() async {
        let version = catalogVersion
        guard legendsVersion != version, let game = Games.game("riftbound"),
              let read = try? await Legends.read(game: game, store: reader), !Task.isCancelled, version >= legendsVersion ?? 0 else { return }
        legendsVersion = version
        if read != legends { legends = read }
    }
}

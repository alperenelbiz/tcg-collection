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

    /// The round's and the profile's own sheet have no view yet: they must not be opened.
    var hasView: Bool {
        switch self {
        case .form, .place, .deck: true
        case .round, .editMe: false
        }
    }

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
        guard sheet.hasView, eventsWritable(game: game) else { return }
        afterCardSheet { self.eventSheet = sheet }
    }

    // MARK: Writing

    /// "Add event": the event with its deck as it is now, and its page. False when nothing was written. `opened`: the draft
    /// the form began with; its link, when it came from the list's field, is done with.
    func addEvent(_ draft: EventDraft, from opened: EventDraft = .init(), game: String) -> Bool {
        guard eventsWritable(game: game), let event = draft.event(id: "", deck: chosenDeck(draft.deck, game: game)),
              let id = library.addEvent(event, game: game) else { return false }
        if [draft.link, opened.link].contains(eventLink) { eventLink = "" }
        if game == gameID { openEvent(id) }
        return true
    }

    /// The form's "Save": only what was changed since the form was `opened`. False when nothing could be written: the event is gone, or the game cannot change.
    func saveEvent(_ draft: EventDraft, from opened: EventDraft, id: String, game: String) -> Bool {
        guard eventsWritable(game: game) else { return false }
        let deck = chosenDeck(draft.deck, game: game)
        return library.changeEvent(game: game, id: id) { draft.changing($0, from: opened, deck: deck) ?? $0 }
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
        guard let draft = eventDrafts[notes: id] else { return }
        Task {
            await library.flush()
            guard library.isSaved(game: game), library.event(game: game, id: id) == nil, eventDrafts[notes: id] == draft else { return }
            forgetNotes(of: id)
        }
    }

    private func chosenDeck(_ choice: EventDraft.DeckChoice, game: String) -> Deck? {
        if case .deck(let id) = choice { library.deck(game: game, id: id) } else { nil }
    }

    // MARK: Notes

    /// The notes to show in the field: the saved ones, or what was typed and never saved.
    func shownNotes(of id: String, game: String) -> String { unsavedNotes(of: id, game: game) ?? storedNotes(of: id, game: game) }

    /// The text for the field to show from now on. A draft with nothing to save is then done with: what is typed next is
    /// typed into this text.
    func takeNotes(of id: String, game: String) -> String {
        if let unsaved = unsavedNotes(of: id, game: game) { return unsaved }
        let stored = storedNotes(of: id, game: game)
        // One with the stored text may not be in the file yet.
        if let draft = eventDrafts[notes: id], library.event(game: game, id: id) != nil, draft.text != stored { forgetNotes(of: id) }
        return stored
    }

    /// What `saveNotes` would write; nil when the event has everything that was typed.
    func unsavedNotes(of id: String, game: String) -> String? {
        eventDrafts[notes: id]?.notes(over: storedNotes(of: id, game: game))
    }

    private func storedNotes(of id: String, game: String) -> String { library.event(game: game, id: id)?.notes ?? "" }

    /// A keystroke in the notes: kept on this device until they are in the file (`saveNotes`).
    func typed(_ text: String, notesOf id: String, game: String) {
        let stored = storedNotes(of: id, game: game)
        // Only a draft that is saved and not dropped yet has the stored notes under it. One typed back to its base has
        // not: another device's notes may have come since.
        let base = eventDrafts[notes: id].flatMap { $0.text == stored ? nil : $0.base } ?? stored
        notesInWork.insert(id)
        eventDrafts[notes: id] = NotesDraft(base: base, text: text)
    }

    /// Puts what was typed into the event. The draft stays until the file has it: a refused write takes the notes out of
    /// memory again. The task ends once that is known (for the tests).
    @discardableResult
    func saveNotes(of id: String, game: String) -> Task<Void, Never>? {
        guard var draft = eventDrafts[notes: id], eventsWritable(game: game), library.event(game: game, id: id) != nil else { return nil }
        notesInWork.insert(id)
        let stored = storedNotes(of: id, game: game)
        if let notes = draft.notes(over: stored) {
            // As it is saved, so that a second save adds nothing.
            draft = NotesDraft(base: stored, text: EventDraft.text(notes) == nil ? "" : notes)
            eventDrafts[notes: id] = draft
            library.changeEvent(game: game, id: id) { event in
                var event = event
                event.notes = draft.text.isEmpty ? nil : draft.text
                return event
            }
        }
        return Task {
            await library.flush()
            guard library.isSaved(game: game), library.event(game: game, id: id) != nil, eventDrafts[notes: id] == draft,
                  draft.text == storedNotes(of: id, game: game) else { return }
            forgetNotes(of: id)
        }
    }

    private func forgetNotes(of id: String) {
        eventDrafts[notes: id] = nil
        notesInWork.remove(id)
    }

    /// Notes of the game on screen are typed and not in their event yet.
    var hasUnsavedNotes: Bool {
        notesInWork.contains { library.event(game: gameID, id: $0) != nil && unsavedNotes(of: $0, game: gameID) != nil }
    }

    /// Runs an undo or a redo with the notes being typed saved first, as the change they are. A draft whose text it took
    /// back goes with it, else the field would bring the text back.
    func withNotesSaved(_ step: () -> Void) {
        let game = gameID
        for id in notesInWork { saveNotes(of: id, game: game) }
        let saved = notesInWork.filter { library.event(game: game, id: $0) != nil && unsavedNotes(of: $0, game: game) == nil }
        step()
        for id in saved where unsavedNotes(of: id, game: game) != nil { forgetNotes(of: id) }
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

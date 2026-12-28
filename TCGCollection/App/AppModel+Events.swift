import Foundation

/// The sheet of the events that is open, with the game it was opened for: it writes to that game or not at all.
enum EventSheet: Identifiable {
    /// `event` nil: a new one.
    /// `opened`: what an edit began with, when the draft differs from it already.
    case form(EventDraft, event: String?, game: String, opened: EventDraft? = nil)
    /// `round` nil: a new one.
    case round(event: String, round: String?, game: String)
    case place(event: String, game: String)
    case deck(event: String, game: String)
    /// The Mac's; the iPhone's stands in the profile.
    case editMe(game: String)

    /// The profile's own sheet has no view yet: it must not be opened.
    var hasView: Bool {
        switch self {
        case .form, .round, .place, .deck: true
        case .editMe: false
        }
    }

    var id: String {
        switch self {
        case .form(_, let event, _, _): "form|\(event ?? "")"
        case .round(let event, let round, _): "round|\(event)|\(round ?? "")"
        case .place(let event, _): "place|\(event)"
        case .deck(let event, _): "deck|\(event)"
        case .editMe: "editMe"
        }
    }
}

/// What an event's link gave: the page as a draft, the id of the event that is there already, or the sentence that says why
/// nothing came.
nonisolated enum LinkResult: Sendable { case filled(EventDraft), existing(String), failed(String) }

/// The event whose page the events' list opens next, and the Mac's window that asked for it: no other opens it.
nonisolated struct PendingEvent: Equatable, Sendable {
    let id: String
    let window: UUID?

    func opens(in window: UUID?) -> Bool { self.window == nil || self.window == window }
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

    /// Opens the event's page on the events' list, whatever page was open there. `window`: the Mac's that asks (`windowID`).
    func openEvent(_ id: String, in window: UUID?) {
        guard GameSections.showsEvents(profile(of: gameID), game: gameID) else { return }
        pendingEvent = PendingEvent(id: id, window: window)
        showRoot(of: .events)
    }

    /// The form of a new event. Without a link it starts at the next full hour; with one the date is the page's to say.
    func newEvent(_ draft: EventDraft = .init()) {
        var draft = draft
        if draft.date == nil, EventDraft.text(draft.link) == nil { draft.date = EventDraft.nextHour(now(), in: library.timeZone) }
        openEventSheet(.form(draft, event: nil, game: gameID))
    }

    /// While one is open another window opens none: what is typed in the open one would be gone. Its window comes to the front.
    func openEventSheet(_ sheet: EventSheet) {
        let game = gameID
        guard sheet.hasView, eventsWritable(game: game) else { return }
        afterCardSheet {
            guard self.eventSheet == nil else { return self.askForEventWindow() }
            self.takeEventWindow()
            self.eventSheet = sheet
        }
    }

    // MARK: Its link

    /// One request for the page of the event `text` links to; none for an event that is there, or when `text` is no event's
    /// link. The page is read and forgotten.
    func readEventLink(_ text: String, game: String) async -> LinkResult {
        let notRead = LinkResult.failed("The page could not be read. You can fill in the event by hand.")
        guard eventsWritable(game: game) else { return notRead }
        guard let id = EventLink.id(in: text) else { return .failed("This is not a playriftbound.com event link.") }
        if let there = event(ofLink: id, game: game) { return .existing(there) }
        let (status, page) = await Self.eventPage(id, fetcher: eventFetcher)
        guard !Task.isCancelled else { return notRead }
        StepLog.note(.eventPage(status: status))
        // Another device may have added it meanwhile.
        if let there = event(ofLink: id, game: game) { return .existing(there) }
        if status == 404 { return .failed("This event was not found.") }
        return page.map { .filled(EventDraft($0, link: text, linkID: id)) } ?? notRead
    }

    @concurrent nonisolated private static func eventPage(_ id: String, fetcher: any DataFetching) async -> (status: Int?, page: EventPage?) {
        guard let (data, status) = try? await fetcher.data(from: EventLink.url(id)) else { return (nil, nil) }
        return (status, status == 200 ? EventPageReader.page(data) : nil)
    }

    /// The event with this number in its link.
    func event(ofLink id: String, game: String) -> String? {
        library.events(game: game).first { $0.linkID == id }?.id
    }

    /// The form's link is an event that is there: its page opens. What he typed in the form (`typed` over `base`) lies over
    /// the event in its own form, not saved yet, and the form says so. A deck does not take the place of one that was
    /// played: only "Change deck…" does. `opened`: as for `addEvent`.
    func openExistingEvent(_ id: String, typed: EventDraft, over base: EventDraft, from opened: EventDraft, game: String) {
        guard game == gameID, let event = library.event(game: game, id: id) else { return }
        if [typed.link, opened.link].contains(eventLink) { eventLink = "" }
        openEvent(id, in: eventWindow)
        var typed = typed
        // Nor is the deck the event follows already a change.
        if !EventRules.followsDeck(event, today: library.today, in: library.timeZone) || typed.deck == event.deck.map({ .deck($0.id) }) {
            typed.deck = base.deck
        }
        let now = EventDraft(event)
        var draft = typed.laid(on: now, from: base)
        guard draft != now else { eventSheet = nil; return }
        draft.note = "This event is already in your list. What you typed is not saved yet."
        eventSheet = .form(draft, event: id, game: game, opened: now)
    }

    // MARK: Writing

    /// "Add event": the event with its deck as it is now, and its page. False when nothing was written. `opened`: the draft
    /// the form began with; its link, when it came from the list's field, is done with.
    func addEvent(_ draft: EventDraft, from opened: EventDraft = .init(), game: String) -> Bool {
        guard eventsWritable(game: game), let event = draft.event(id: "", deck: chosenDeck(draft.deck, game: game)),
              let id = library.addEvent(event, game: game) else { return false }
        if [draft.link, opened.link].contains(eventLink) { eventLink = "" }
        if game == gameID { openEvent(id, in: eventWindow) }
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

    // MARK: Rounds

    /// What the sheet of a round begins with: what was typed there, over the round as it is now, or nothing. A new round's
    /// sheet also has, one after the other, what was typed for rounds the event has no more: no row opens those.
    func openRound(_ key: RoundKey, game: String) -> KeptRound {
        let rounds = library.event(game: game, id: key.event)?.rounds ?? [], kept = eventDrafts[rounds: key.event]
        let now = rounds.first { $0.id == key.round }
        let entry = key.round.map { id in kept.first { $0.id == id } }
            ?? kept.first { entry in !rounds.contains { $0.id == entry.id } }
        if let entry { return entry.opening(on: now, isWritten: library.isSaved(game: game), legends: legends) }
        let draft = now.map { RoundDraft($0) } ?? .init()
        return KeptRound(id: key.round ?? UUID().uuidString, opened: draft, draft: draft)
    }

    /// A change in the sheet: kept on this device until it is in the file (`saveRound`) or cancelled.
    func typed(_ round: KeptRound, roundOf event: String) {
        let round = asKept(round, of: event)
        keep(round, of: event, if: round.saved != nil || round.draft != round.opened)
    }

    /// Drops what was typed. What was saved and is not known to be in the file stays, as it was saved.
    func cancelRound(_ round: KeptRound, of event: String) {
        var round = asKept(round, of: event)
        if let saved = round.saved { round.draft = saved }
        keep(round, of: event, if: round.saved != nil)
    }

    /// The sheet's round, with what became known about the file since the sheet opened (`forgetSavedRounds`).
    private func asKept(_ round: KeptRound, of event: String) -> KeptRound {
        let isWaiting = eventDrafts[rounds: event].contains { $0.id == round.id && $0.saved != nil }
        return isWaiting ? round : round.written
    }

    private func keep(_ round: KeptRound, of event: String, if isKept: Bool) {
        var kept = eventDrafts[rounds: event]
        let place = kept.firstIndex { $0.id == round.id }
        switch (place, isKept) {
        case (let place?, true): kept[place] = round
        case (let place?, false): kept.remove(at: place)
        case (nil, true): kept.append(round)
        case (nil, false): return
        }
        eventDrafts[rounds: event] = kept
    }

    /// "Save round": what was changed, written onto the round as it is now; a round that is not there is the last one. What
    /// was typed stays on the device until the file has it, as notes do. Nil when nothing could be written: no result, the
    /// event is gone, or the game cannot change. The task ends once the outcome is known (for the tests).
    @discardableResult
    func saveRound(_ round: KeptRound, of event: String, game: String) -> Task<Void, Never>? {
        guard round.draft.result != nil, eventsWritable(game: game) else { return nil }
        let legends = legends
        let saved = library.changeEvent(game: game, id: event) { event in
            let now = event.rounds.first { $0.id == round.id }
            return round.round(over: now, legends: legends).map { EventRules.setting(event, round: $0) } ?? event
        }
        guard saved else { return nil }
        var kept = asKept(round, of: event)
        kept.draft.settleOpponent(from: kept.opened, legends: legends)
        kept.saved = kept.draft
        keep(kept, of: event, if: true)
        return forgetSavedRounds(of: event, game: game)
    }

    /// What was typed for it goes at once, also when the write fails: "Add round" would offer it again. False when nothing
    /// could be written, as `saveRound`.
    @discardableResult
    func deleteRound(_ round: KeptRound, of event: String, game: String) -> Bool {
        guard eventsWritable(game: game),
              library.changeEvent(game: game, id: event, { EventRules.removing($0, round: round.id) }) else { return false }
        keep(round, of: event, if: false)
        return true
    }

    /// Drops what the file has. A refused write takes a round out of memory again: then it is still typed.
    @discardableResult
    func forgetSavedRounds(of id: String, game: String) -> Task<Void, Never> {
        Task {
            await library.flush()
            guard library.isSaved(game: game), let event = library.event(game: game, id: id) else { return }
            let kept = eventDrafts[rounds: id]
            let left = kept.filter { !$0.isIn(event.rounds, legends: legends) }.map { entry in
                let now = event.rounds.first { $0.id == entry.id }
                return now.map { entry.hasSaved(in: $0, legends: legends) } == true ? entry.written : entry
            }
            if left != kept { eventDrafts[rounds: id] = left }
        }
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

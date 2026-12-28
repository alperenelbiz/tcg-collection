import Foundation

/// What an event's form holds, and the one request its link asks for. A page fills only fields he has not changed himself.
@Observable
final class EventFormModel {
    /// Nil: a new event.
    let eventID: String?
    let gameID: String
    /// The draft an edit began with: "Save" writes what differs from it.
    let opened: EventDraft
    var draft: EventDraft
    private(set) var isReading = false
    /// Saved or cancelled: the form is on its way out and does nothing more.
    private(set) var isClosed = false

    /// What the app put into the fields: one that differs is his.
    @ObservationIgnored private var base: EventDraft
    /// The event whose page is in the fields.
    private var filled: String?
    @ObservationIgnored private var reading: Task<Void, Never>?
    @ObservationIgnored private var hasBegun = false

    /// The page of the link is in the fields: it is not asked for again, and Return adds the event.
    var hasPage: Bool { filled != nil && filled == draft.linkID }

    /// He changed something: a swipe must not throw it away. In an event's form that is also what he typed in the link's
    /// form it took the place of.
    var isChanged: Bool {
        var typed = draft
        let from = eventID == nil ? base : opened
        // The app's own: the sentence, and the number, which goes with the link.
        typed.note = from.note
        typed.linkID = from.linkID
        return typed != from
    }

    init(draft: EventDraft, opened: EventDraft? = nil, eventID: String?, gameID: String) {
        self.eventID = eventID
        self.gameID = gameID
        self.draft = draft
        self.opened = opened ?? draft
        base = draft
        if eventID == nil { self.draft.linkID = EventLink.id(in: draft.link) }
    }

    /// The form is on the screen: the link it came with is read, once.
    func begin(_ model: AppModel) {
        guard !hasBegun else { return }
        hasBegun = true
        read(model)
    }

    /// A keystroke or a paste in the link's field. Only a paste is read at once: every digit of a typed number makes a
    /// link of another event.
    func setLink(_ link: String, model: AppModel) {
        let old = draft.link
        // The field also writes its own text back.
        guard link != old else { return }
        stop()
        draft.link = link
        draft.linkID = EventLink.id(in: link)
        draft.note = nil
        // What a page said does not stay beside another event's number.
        if let filled, filled != draft.linkID {
            draft.fill(from: opened, base: &base)
            self.filled = nil
        }
        if EventLink.isPaste(link, over: old) { read(model) }
    }

    /// Return in the link's field, or a paste. The task ends once the answer is in the form or dropped (for the tests).
    @discardableResult
    func read(_ model: AppModel) -> Task<Void, Never>? {
        guard eventID == nil, !isClosed, !isReading, !hasPage, EventDraft.text(draft.link) != nil else { return nil }
        draft.note = nil
        isReading = true
        let link = draft.link
        let task = Task {
            let result = await model.readEventLink(link, game: gameID)
            // The form was closed, or the link changed.
            guard !Task.isCancelled else { return }
            isReading = false
            switch result {
            case .filled(let page):
                draft.fill(from: page, base: &base)
                filled = page.linkID
            case .existing(let id): model.openExistingEvent(id, typed: draft, over: base, from: opened, game: gameID)
            case .failed(let sentence): draft.note = sentence
            }
        }
        reading = task
        return task
    }

    /// "Cancel", or it is saved. The sheet goes only after its animation: an answer that comes meanwhile is dropped.
    func close() {
        isClosed = true
        stop()
    }

    /// An answer still to come is dropped.
    func stop() {
        reading?.cancel()
        reading = nil
        isReading = false
    }

    /// A press on the empty date: its picker needs a day to begin with. That is no choice of his yet.
    func offerDate(_ date: Date) {
        guard draft.date == nil else { return }
        draft.date = date
        base.date = date
    }

    /// "Add event" or "Save". False when nothing could be written.
    func save(_ model: AppModel) -> Bool {
        guard !isClosed else { return false }
        if let eventID {
            guard model.saveEvent(draft, from: opened, id: eventID, game: gameID) else { return false }
            close()
            return true
        }
        // Typed, not read: the event may be there already.
        if let link = draft.linkID, let id = model.event(ofLink: link, game: gameID) {
            stop()
            model.openExistingEvent(id, typed: draft, over: base, from: opened, game: gameID)
            return false
        }
        guard model.addEvent(draft, from: opened, game: gameID) else { return false }
        close()
        return true
    }
}

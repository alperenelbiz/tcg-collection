import Foundation
import Testing
@testable import TCGCollection2

struct EventDraftsTests {
    @Test func aDraftOverUnchangedNotesTakesTheirPlace() {
        #expect(NotesDraft(base: "Old", text: "Old and new").notes(over: "Old") == "Old and new")
        #expect(NotesDraft(base: "", text: "New").notes(over: "") == "New")
        #expect(NotesDraft(base: "Old", text: "").notes(over: "Old") == "")
    }

    /// Another device changed the notes while these were typed: neither text is lost.
    @Test func aDraftOverChangedNotesStandsUnderThem() {
        #expect(NotesDraft(base: "Old", text: "Mine").notes(over: "Theirs") == "Theirs\n\nMine")
        #expect(NotesDraft(base: "Old", text: "Mine").notes(over: "") == "Mine")
        #expect(NotesDraft(base: "Old", text: "").notes(over: "Theirs") == nil)
    }

    @Test func aDraftLikeTheStoredNotesIsNone() {
        #expect(NotesDraft(base: "Old", text: "Old").notes(over: "Old") == nil)
        #expect(NotesDraft(base: "Old", text: "Same").notes(over: "Same") == nil)
        // Typed back to where it began, while another device wrote.
        #expect(NotesDraft(base: "Old", text: "Old").notes(over: "Theirs") == nil)
    }

    @Test func draftsAreKeptInThePreferences() throws {
        let name = "events-\(UUID().uuidString)", defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let drafts = EventDrafts(defaults)
        #expect(drafts[notes: "a"] == nil)
        drafts[notes: "a"] = NotesDraft(base: "Old", text: "New")
        #expect(EventDrafts(defaults)[notes: "a"] == NotesDraft(base: "Old", text: "New"))
        #expect(drafts[notes: "b"] == nil)
        drafts[notes: "a"] = nil
        #expect(EventDrafts(defaults)[notes: "a"] == nil)
    }
}

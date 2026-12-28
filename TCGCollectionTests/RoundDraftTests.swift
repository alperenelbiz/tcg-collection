import Foundation
import Testing
@testable import TCGCollection2

struct RoundDraftTests {
    private static func legend(_ name: String) -> Legend {
        let record = product(name: name, cardType: "Legend")
        return Legend(id: record.searchKey, name: record.cardName, domains: [], product: record)
    }

    private let jinx = legend("Jinx, Loose Cannon")
    private var legends: [Legend] { [jinx, Self.legend("Vi, Piltover Enforcer"), Self.legend("Viktor, Herald of the Arcane")] }

    private func draft(_ result: RoundResult?, _ edit: (inout RoundDraft) -> Void = { _ in }) -> RoundDraft {
        var draft = RoundDraft()
        draft.result = result
        edit(&draft)
        return draft
    }

    @Test func aRoundNeedsOnlyAResult() {
        #expect(draft(nil) { $0.opponent = "Jinx"; $0.note = "Slow" }.round(id: "r") == nil)
        #expect(draft(.won).round(id: "r") == EventRound(id: "r", result: .won))
        #expect(draft(.lost) { $0.opponent = "  "; $0.note = " \n" }.round(id: "r") == EventRound(id: "r", result: .lost))
    }

    @Test func everythingTypedIsInTheRound() {
        let round = draft(.lost) {
            $0.opponent = " Somebody "
            $0.games = RoundScore(won: 1, lost: 2)
            $0.wentFirst = false
            $0.note = " Too slow. "
        }.round(id: "r")
        #expect(round == EventRound(id: "r", result: .lost, opponent: Opponent(name: "Somebody"), gamesWon: 1, gamesLost: 2,
                                    wentFirst: false, note: "Too slow."))
        #expect(round.map(RoundDraft.init)?.round(id: "r") == round)
    }

    @Test func theGamesOfAResult() {
        func games(_ result: RoundResult?, _ bestOf: Int? = 3) -> [String] {
            RoundDraft.games(for: result, bestOf: bestOf).map(\.text)
        }
        #expect(games(.won) == ["2–0", "2–1", "1–0"])
        #expect(games(.lost) == ["0–2", "1–2", "0–1"])
        #expect(games(.draw) == ["1–1"])
        for result in [RoundResult.won, .lost, .draw] { #expect(games(result, 1).isEmpty && games(result, nil).isEmpty) }
        #expect(games(.bye).isEmpty && games(nil).isEmpty)
    }

    @Test func anotherResultDropsGamesThatDoNotFit() {
        var draft = draft(.won) { $0.games = RoundScore(won: 2, lost: 1) }
        draft.result = .won
        #expect(draft.games == RoundScore(won: 2, lost: 1))
        draft.result = .lost
        #expect(draft.games == nil)
    }

    /// Of what was typed only the note is saved with a bye; the draft still has the rest.
    @Test func aByeIsSavedWithItsNoteOnly() {
        var draft = draft(.won) { $0.opponent = "Jinx"; $0.games = RoundScore(won: 2, lost: 0); $0.wentFirst = true; $0.note = "Lunch" }
        draft.result = .bye
        #expect(draft.round(id: "r") == EventRound(id: "r", result: .bye, note: "Lunch"))
        draft.result = .won
        #expect(draft.round(id: "r")?.opponent == Opponent(name: "Jinx") && draft.games == RoundScore(won: 2, lost: 0))
    }

    @Test func byePressedTwiceChangesNothing() {
        let won = draft(.won) { $0.opponent = "Jinx"; $0.games = RoundScore(won: 2, lost: 1) }
        var draft = won
        draft.toggleBye()
        #expect(draft.result == .bye && draft.round(id: "r") == EventRound(id: "r", result: .bye))
        draft.toggleBye()
        #expect(draft == won)
        // Another result chosen from there is a choice like any other.
        draft.toggleBye()
        draft.result = .lost
        #expect(draft.games == nil)
        draft.toggleBye()
        draft.toggleBye()
        #expect(draft.result == .lost)
    }

    // MARK: The opponent

    @Test func aTypedLegendGetsItsCard() {
        var draft = draft(.won)
        draft.type("jinx", legends: legends)
        #expect(draft.opponent == "jinx" && draft.cardKey == jinx.id)
        #expect(draft.round(id: "r", legends: legends)?.opponent == Opponent(cardKey: jinx.id, name: "Jinx, Loose Cannon"))
        draft.type("Jinx the second", legends: legends)
        #expect(draft.round(id: "r", legends: legends)?.opponent == Opponent(name: "Jinx the second"))
        draft.choose(Opponent(cardKey: jinx.id, name: jinx.name))
        #expect(draft.opponent == "Jinx, Loose Cannon" && draft.cardKey == jinx.id)
        draft.type("", legends: legends)
        #expect(draft.cardKey == nil && draft.round(id: "r", legends: legends)?.opponent == nil)
    }

    /// The field writes its own text back when it is left; a card that is not in the catalog stays.
    @Test func theSameTextAgainChangesNothing() {
        var draft = draft(.won)
        draft.choose(Opponent(cardKey: "gone", name: "Gone"))
        draft.type("Gone", legends: legends)
        #expect(draft.cardKey == "gone")
    }

    /// Typed before the catalog's legends were read.
    @Test func aLegendIsFoundWhenSaving() {
        var draft = draft(.won)
        draft.type("Jinx", legends: [])
        #expect(draft.cardKey == nil)
        #expect(draft.round(id: "r", legends: legends)?.opponent?.cardKey == jinx.id)
    }

    @Test func theFoundLegendsBeginWithTheText() {
        #expect(RoundDraft.found("vi", in: legends + [Self.legend("Ahri, Vixen")]).map(\.name)
            == ["Vi, Piltover Enforcer", "Viktor, Herald of the Arcane", "Ahri, Vixen"])
        #expect(RoundDraft.found(" ", in: legends).isEmpty)
        let many = (0..<9).map { Self.legend("Vi \($0)") }
        #expect(RoundDraft.found("vi", in: many).count == 6)
    }

    @Test func returnTakesOnlyALegendThatBeginsWithTheText() {
        #expect(RoundDraft.taken("JIN", in: legends) == jinx && RoundDraft.taken("jinx, loose", in: legends) == jinx)
        #expect(RoundDraft.taken("cannon", in: legends) == nil && RoundDraft.taken(" ", in: legends) == nil)
        // It is the first one shown.
        #expect(RoundDraft.taken("vi", in: legends) == RoundDraft.found("vi", in: legends).first)
    }

    // MARK: Editing

    private let stored = EventRound(id: "r", result: .won, opponent: Opponent(cardKey: "k", name: "K"), gamesWon: 2, gamesLost: 0,
                                    wentFirst: true, note: "Old")

    @Test func onlyWhatWasChangedIsWritten() {
        let opened = RoundDraft(stored)
        var draft = opened, now = stored
        draft.note = "New"
        (now.wentFirst, now.gamesLost, now.opponent) = (false, 1, Opponent(name: "Other"))
        var expected = now
        expected.note = "New"
        #expect(draft.changing(now, from: opened) == expected)
        #expect(opened.changing(now, from: opened) == now)
    }

    /// The result and the games are one: another device's half of them does not stay beside the other half.
    @Test func aResultAndItsGamesStayTogether() {
        let opened = RoundDraft(stored)
        var draft = opened, now = stored
        draft.result = .lost
        #expect(draft.changing(now, from: opened)?.gamesWon == nil)
        now.gamesLost = 1
        #expect(draft.changing(now, from: opened).map { [$0.gamesWon, $0.gamesLost] } == [nil, nil])
        (now.result, now.gamesWon, now.gamesLost) = (.lost, 1, 2)
        draft = opened
        draft.games = RoundScore(won: 2, lost: 1)
        let round = draft.changing(now, from: opened)
        #expect(round?.result == .won && round?.gamesWon == 2 && round?.gamesLost == 1)
        // Now a bye there: an opponent typed here is not lost.
        draft = opened
        draft.opponent = "Mine"
        #expect(draft.changing(EventRound(id: "r", result: .bye), from: opened)?.opponent?.name == "Mine")
    }

    /// Another build's score is not touched by an edit of something else.
    @Test func unknownScoresStay() {
        let odd = EventRound(id: "r", result: .won, gamesWon: 3)
        let opened = RoundDraft(odd)
        var draft = opened
        draft.wentFirst = true
        #expect(draft.changing(odd, from: opened)?.gamesWon == 3)
    }

    // MARK: Kept on the device

    @Test func draftsAreKeptInThePreferences() throws {
        let name = "rounds-\(UUID().uuidString)", defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let kept = KeptRound(id: "r", opened: .init(), draft: draft(.lost) {
            $0.choose(Opponent(cardKey: jinx.id, name: jinx.name))
            $0.games = RoundScore(won: 1, lost: 2)
            $0.wentFirst = false
            $0.note = "Slow"
        })
        EventDrafts(defaults)[rounds: "a"] = [kept]
        #expect(EventDrafts(defaults)[rounds: "a"] == [kept])
        #expect(EventDrafts(defaults)[rounds: "b"].isEmpty)
        EventDrafts(defaults)[rounds: "a"] = []
        #expect(EventDrafts(defaults)[rounds: "a"].isEmpty)
    }
}

/// The round's sheet in the model: what is typed there and what is written.
@MainActor struct RoundSheetModelTests {
    private static let rift = "riftbound"
    private let root = FileManager.default.temporaryDirectory.appending(path: "tcg-rounds-\(UUID().uuidString)")
    private var file: URL { AppPaths.userTestRoot(root).appending(path: "riftbound.json") }

    private func write(_ rounds: String = #"[{"id":"r1","result":"won"},{"id":"r2","result":"lost","note":"Old"}]"#) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"version":1,"collection":[],"events":[{"id":"a","name":"A","date":"2026-12-28T17:00:00Z","rounds":\#(rounds)},{"id":"b","name":"B","date":"2026-12-28T17:00:00Z","rounds":[]}]}"#.utf8).write(to: file)
    }

    private func model() async -> AppModel {
        let model = AppModel(options: .init(arguments: ["app", "-store", root.path, "-offline", "YES", "-game", Self.rift]),
                             catalogClient: NoNetwork(), archiveClient: NoNetwork(), fetcher: NoNetwork())
        // The tests run without an app, so there is no window to look at.
        model.dialogIsOpen = { false }
        await model.library.load()
        return model
    }

    private func rounds(_ model: AppModel, _ event: String = "a") -> [EventRound] {
        model.library.event(game: Self.rift, id: event)?.rounds ?? []
    }

    private func open(_ model: AppModel, _ round: String? = nil, event: String = "a") -> KeptRound {
        model.openRound(RoundKey(event: event, round: round), game: Self.rift)
    }

    /// Opens the sheet and types into it, as its fields do.
    private func type(_ model: AppModel, _ round: String? = nil, _ edit: (inout RoundDraft) -> Void) -> KeptRound {
        var kept = open(model, round)
        edit(&kept.draft)
        model.typed(kept, roundOf: "a")
        return kept
    }

    @Test func aRoundsSheetOpens() async throws {
        try write()
        let model = await model()
        model.openEventSheet(.round(event: "a", round: nil, game: Self.rift))
        #expect(model.eventSheet != nil)
    }

    /// Swiped away or the app ended: the same sheet has it again, no other one does.
    @Test func whatWasTypedIsThereAgain() async throws {
        try write()
        let first = await model()
        let kept = type(first) { $0.opponent = "Jinx"; $0.note = "Slow" }
        let later = await model()
        #expect(open(later) == kept)
        #expect(open(later, event: "b").draft == RoundDraft())
        #expect(open(later, "r2").draft.note == "Old")
        _ = type(later, "r2") { $0.note = "New" }
        #expect(open(later, "r2").draft.note == "New" && open(later) == kept && open(later, "r1").draft.note == "")
        later.cancelRound(kept, of: "a")
        #expect(open(later).draft == RoundDraft() && open(later, "r2").draft.note == "New")
    }

    @Test func aDraftTypedBackIsNone() async throws {
        try write()
        let model = await model()
        _ = type(model) { $0.note = "S" }
        _ = type(model) { $0.note = "" }
        _ = type(model, "r2") { $0.note = "New" }
        _ = type(model, "r2") { $0.note = "Old" }
        #expect(model.eventDrafts[rounds: "a"].isEmpty)
    }

    @Test func savingAddsTheRoundOnce() async throws {
        try write()
        let model = await model()
        let kept = type(model) { $0.result = .won }
        let saved = try #require(model.saveRound(kept, of: "a", game: Self.rift))
        #expect(rounds(model).count == 3 && rounds(model).last?.result == .won)
        #expect(!model.eventDrafts[rounds: "a"].isEmpty, "dropped before the file has it")
        // The next one is empty at once.
        #expect(open(model).draft == RoundDraft() && open(model).id != kept.id)
        _ = model.saveRound(kept, of: "a", game: Self.rift)
        #expect(rounds(model).count == 3)
        await saved.value
        #expect(model.eventDrafts[rounds: "a"].isEmpty)
        model.undo()
        #expect(rounds(model).count == 2)
    }

    @Test func aRoundWithoutAResultIsNotSaved() async throws {
        try write()
        let model = await model()
        #expect(model.saveRound(type(model) { $0.note = "Slow" }, of: "a", game: Self.rift) == nil)
        #expect(rounds(model).count == 2)
    }

    /// The write is refused and takes the round out of memory: it is in the sheet again, beside one typed meanwhile.
    @Test func aRoundOutlivesARefusedWrite() async throws {
        try write()
        let model = await model(), good = try Data(contentsOf: file)
        let kept = type(model) { $0.result = .won; $0.note = "First" }
        try Data(#"{"version":99}"#.utf8).write(to: file)
        let saved = model.saveRound(kept, of: "a", game: Self.rift)
        let next = type(model) { $0.note = "Second" }
        await saved?.value
        #expect(!model.library.canChange(game: Self.rift))
        try good.write(to: file)
        await model.library.fileChanged(file)?.value
        #expect(rounds(model).count == 2 && open(model) == kept)
        await model.saveRound(kept, of: "a", game: Self.rift)?.value
        #expect(rounds(model).last?.note == "First" && open(model) == next)
    }

    @Test func anEditKeepsWhatAnotherDeviceWrote() async throws {
        try write()
        let model = await model()
        let kept = type(model, "r2") { $0.note = "New" }
        try write(#"[{"id":"r1","result":"won"},{"id":"r2","result":"draw","note":"Old"}]"#)
        await model.library.fileChanged(file)?.value
        await model.saveRound(kept, of: "a", game: Self.rift)?.value
        #expect(rounds(model)[1] == EventRound(id: "r2", result: .draw, note: "New"))
        #expect(model.eventDrafts[rounds: "a"].isEmpty)
        // Edited back at once: the sheet begins with what was saved.
        let again = type(model, "r2") { $0.note = "Old" }
        _ = model.saveRound(again, of: "a", game: Self.rift)
        let back = type(model, "r2") { $0.note = "New" }
        _ = model.saveRound(back, of: "a", game: Self.rift)
        #expect(rounds(model)[1].note == "New")
    }

    @Test func aRoundDeletedElsewhereIsAddedAgain() async throws {
        try write()
        let model = await model()
        let kept = type(model, "r1") { $0.note = "Mine" }
        try write(#"[{"id":"r2","result":"lost","note":"Old"}]"#)
        await model.library.fileChanged(file)?.value
        #expect(model.saveRound(kept, of: "a", game: Self.rift) != nil)
        #expect(rounds(model).map(\.id) == ["r2", "r1"] && rounds(model)[1] == EventRound(id: "r1", result: .won, note: "Mine"))
    }

    @Test func aRoundOfAnEventThatIsGoneStaysTyped() async throws {
        try write()
        let model = await model()
        let kept = type(model) { $0.result = .won }
        model.library.removeEvent(game: Self.rift, id: "a")
        #expect(model.saveRound(kept, of: "a", game: Self.rift) == nil)
        #expect(open(model) == kept)
    }

    @Test func deletingARoundDropsWhatWasTyped() async throws {
        try write()
        let model = await model()
        let kept = type(model, "r1") { $0.note = "Mine" }
        #expect(model.deleteRound(kept, of: "a", game: Self.rift))
        #expect(rounds(model).map(\.id) == ["r2"])
        #expect(model.eventDrafts[rounds: "a"].isEmpty)
        model.undo()
        #expect(rounds(model).map(\.id) == ["r1", "r2"])
    }

    // MARK: Saved, and not in the file

    /// Every write fails while `body` runs; the file stays as it was.
    private func withoutWrites(_ body: () async throws -> Void) async throws {
        let folder = file.deletingLastPathComponent().path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder) }
        try await body()
    }

    private func save(_ model: AppModel, _ kept: KeptRound) async {
        await model.saveRound(kept, of: "a", game: Self.rift)?.value
        #expect(!model.library.isSaved(game: Self.rift), "the write did not fail")
    }

    @Test(arguments: [true, false]) func aLookAtAnUnwrittenRoundKeepsIt(cancels: Bool) async throws {
        try write()
        try await withoutWrites {
            let model = await model()
            let kept = type(model) { $0.result = .won; $0.note = "First" }
            await save(model, kept)
            if cancels {
                model.cancelRound(open(model, kept.id), of: "a")
            } else {
                _ = type(model, kept.id) { $0.note = "First!" }
                _ = type(model, kept.id) { $0.note = "First" }
            }
            let later = await self.model()
            #expect(rounds(later).count == 2)
            #expect(open(later).id == kept.id && open(later).draft == kept.draft)
        }
    }

    @Test func aCorrectionOfAnUnwrittenRoundKeepsTheRound() async throws {
        try write()
        try await withoutWrites {
            let model = await model()
            let kept = type(model) { $0.result = .won; $0.note = "First" }
            await save(model, kept)
            _ = type(model, kept.id) { $0.result = .lost; $0.note = "" }
            #expect(open(model, kept.id).draft.note == "")
            let later = await self.model()
            #expect(open(later).id == kept.id && open(later).draft.result == .lost && open(later).draft.note == "")
        }
    }

    /// The note that is taken out again is taken out of the round too, in memory and in the file.
    @Test func aCorrectionOfAnUnwrittenRoundIsSaved() async throws {
        try write()
        let model = await model()
        let kept = type(model) { $0.result = .won; $0.note = "First" }
        try await withoutWrites { await save(model, kept) }
        let corrected = type(model, kept.id) { $0.note = "" }
        await model.saveRound(corrected, of: "a", game: Self.rift)?.value
        #expect(rounds(model).last == EventRound(id: kept.id, result: .won))
        #expect(model.library.isSaved(game: Self.rift) && model.eventDrafts[rounds: "a"].isEmpty)
    }

    /// "Add round" would offer it again.
    @Test func aRoundDeletedWithoutAWriteIsNotOffered() async throws {
        try write()
        try await withoutWrites {
            let model = await model()
            let edit = type(model, "r1") { $0.note = "Mine" }
            model.deleteRound(edit, of: "a", game: Self.rift)
            #expect(open(model).id != edit.id && open(model).draft == RoundDraft())
            let kept = type(model) { $0.result = .won; $0.note = "First" }
            await save(model, kept)
            model.deleteRound(open(model, kept.id), of: "a", game: Self.rift)
            await model.library.flush()
            #expect(rounds(model).map(\.id) == ["r2"] && !model.library.isSaved(game: Self.rift))
            #expect(open(model).id != kept.id && open(model).draft == RoundDraft())
        }
    }

    @Test func aNoteOnAnUnwrittenEditKeepsTheEdit() async throws {
        try write()
        try await withoutWrites {
            let model = await model()
            await save(model, type(model, "r1") { $0.result = .lost })
            _ = type(model, "r1") { $0.note = "Slow" }
            let later = await self.model()
            #expect(rounds(later)[0].result == .won)
            let kept = open(later, "r1")
            #expect(kept.draft.result == .lost && kept.draft.note == "Slow")
            _ = later.saveRound(kept, of: "a", game: Self.rift)
            #expect(rounds(later)[0] == EventRound(id: "r1", result: .lost, note: "Slow"))
        }
    }

    /// The write comes through while the round's sheet is open again: what is typed there is an edit of the stored round.
    @Test func aWriteUnderAnOpenSheetIsNotForgotten() async throws {
        try write()
        let model = await model()
        let kept = type(model) { $0.result = .won; $0.note = "First" }
        try await withoutWrites { await save(model, kept) }
        var sheet = open(model, kept.id)
        // Another change takes the round into the file.
        await model.saveRound(type(model, "r1") { $0.note = "Also" }, of: "a", game: Self.rift)?.value
        #expect(model.library.isSaved(game: Self.rift))
        sheet.draft.note = "Second"
        model.typed(sheet, roundOf: "a")
        #expect(open(model, kept.id).draft.note == "Second")
        model.cancelRound(sheet, of: "a")
        #expect(model.eventDrafts[rounds: "a"].isEmpty)
    }

    // MARK: Another device

    @Test func addRoundOffersAnEditOfARoundThatIsGone() async throws {
        try write()
        let model = await model()
        let new = type(model) { $0.note = "New" }
        let edit = type(model, "r1") { $0.note = "Mine" }
        try write(#"[{"id":"r2","result":"lost","note":"Old"}]"#)
        await model.library.fileChanged(file)?.value
        #expect(open(model).id == new.id)
        model.cancelRound(open(model), of: "a")
        #expect(open(model).id == edit.id && open(model).draft == edit.draft)
        await model.saveRound(open(model), of: "a", game: Self.rift)?.value
        #expect(rounds(model).last == EventRound(id: "r1", result: .won, note: "Mine"))
        #expect(open(model).draft == RoundDraft())
    }

    @Test func aKeptEditIsShownOnTheRoundOfNow() async throws {
        try write()
        let model = await model()
        _ = type(model, "r1") { $0.note = "Mine" }
        try write(#"[{"id":"r1","result":"lost","gamesWon":1,"gamesLost":2},{"id":"r2","result":"lost","note":"Old"}]"#)
        await model.library.fileChanged(file)?.value
        let kept = open(model, "r1")
        #expect(kept.draft.result == .lost && kept.draft.games == RoundScore(won: 1, lost: 2) && kept.draft.note == "Mine")
        // "Won" again is now a change of his.
        var won = kept
        won.draft.result = .won
        await model.saveRound(won, of: "a", game: Self.rift)?.value
        #expect(rounds(model)[0] == EventRound(id: "r1", result: .won, note: "Mine"))
    }
}

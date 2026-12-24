import Foundation
import Testing
@testable import TCGCollection2

/// Undo in the app's model (efficiency step 1): the message after a change, and what the menu's commands act on.
@MainActor @Suite(.timeLimit(.minutes(1))) struct AppModelUndoTests {
    private static let rift = "riftbound"
    private static let anger = PrintingKey(productID: 7, finish: "Normal")

    /// A started model without network on a folder of its own, with Riftbound on screen; `message` is how long the
    /// message stays.
    private func model(message: Duration = .seconds(60)) async -> AppModel {
        let root = FileManager.default.temporaryDirectory.appending(path: "tcg-undo-\(UUID().uuidString)")
        let model = AppModel(options: .init(arguments: ["app", "-store", root.path, "-offline", "YES", "-game", Self.rift]),
                             catalogClient: NoNetwork(), archiveClient: NoNetwork(), fetcher: NoNetwork())
        model.messageTime = { message }
        await model.start()
        return model
    }

    private func addAnger(_ model: AppModel, to count: Int = 1, game: String = rift) {
        model.library.setCount(count, game: game, key: Self.anger, name: "Anger")
    }

    private func count(_ model: AppModel, game: String = rift) -> Int {
        model.library.rows(game: game).first { $0.key == Self.anger }?.count ?? 0
    }

    private func waitUntilGone(_ model: AppModel) async throws {
        while model.changeMessage != nil { try await Task.sleep(for: .milliseconds(5)) }
    }

    // MARK: The message

    /// An open context menu lost its submenu when the message left under it (DecksFlowTests, 2026-12-24).
    @Test func theMessageWaitsForAnOpenMenu() async throws {
        let model = await model(message: .milliseconds(100))
        model.menuIsOpen = true
        addAnger(model)
        try await Task.sleep(for: .milliseconds(500))
        #expect(model.changeMessage != nil)
        model.menuIsOpen = false
        try await waitUntilGone(model)
    }

    @Test func theMessageShowsAChangeAndLeaves() async throws {
        let model = await model(message: .milliseconds(200))
        #expect(model.changeMessage == nil)
        addAnger(model)
        #expect(model.changeMessage?.text == "Added Anger" && model.changeMessage?.canUndo == true)
        try await waitUntilGone(model)
        #expect(model.library.lastChange != nil && model.library.undoName(game: Self.rift) != nil)   // only the message left
    }

    /// The second change comes when most of the first one's time is over: its message outlives the first one's end.
    @Test func aSecondChangeStartsTheTimeAgain() async throws {
        let model = await model(message: .milliseconds(600))
        let clock = ContinuousClock()
        addAnger(model)
        try await Task.sleep(for: .milliseconds(400))
        model.library.setWanted(1, game: Self.rift, cardKey: "calm", name: "Calm")
        let second = clock.now
        #expect(model.changeMessage?.text == "Added Calm to Wanted")
        try await waitUntilGone(model)
        #expect(clock.now - second >= .milliseconds(590))
    }

    /// What the iPhone's gesture must not undo behind: a root sheet, the 90-day dialog, a view's own dialog.
    @Test func aDialogCoversUndo() async {
        let model = await model()
        #expect(!model.coversUndo)
        let dialog = UUID()
        model.coveringDialogs.insert(dialog)
        #expect(model.coversUndo)
        model.coveringDialogs.remove(dialog)
        model.asksBackfill = true
        #expect(model.coversUndo)
        model.asksBackfill = false
        model.showsSharing = true
        #expect(model.coversUndo)
    }

    @Test func aGameSwitchHidesTheMessage() async {
        let model = await model()
        addAnger(model)
        #expect(model.changeMessage != nil)
        model.gameID = "yu-gi-oh"
        #expect(model.changeMessage == nil)
        model.gameID = Self.rift
        #expect(model.changeMessage == nil)                                    // it does not come back
    }

    /// An import changes its game first and then shows it.
    @Test func aChangeOfTheGameSwitchedToIsShown() async {
        let model = await model()
        addAnger(model, game: "yu-gi-oh")
        #expect(model.changeMessage == nil)
        model.gameID = "yu-gi-oh"
        #expect(model.changeMessage?.text == "Added Anger")
    }

    @Test func anOpenSheetHidesTheMessage() async {
        let model = await model()
        addAnger(model)
        model.showsNewDeck = true
        #expect(model.changeMessage == nil)
        model.showsNewDeck = false
        #expect(model.changeMessage != nil)
    }

    @Test func dismissingTheMessageKeepsTheStep() async {
        let model = await model()
        addAnger(model)
        model.dismissChangeMessage()
        #expect(model.changeMessage == nil && model.library.undoName(game: Self.rift) != nil)
    }

    @Test func theMessageStaysLongerWithVoiceOver() {
        #expect(AppModel.messageDuration(voiceOver: false) == .seconds(6))
        #expect(AppModel.messageDuration(voiceOver: true) == .seconds(20))
    }

    /// A second fast click on a `+` the message covers must not press Undo; each change starts that time again.
    @Test func theMessageTakesNoClicksRightAfterAChange() async throws {
        let model = await model()
        model.messageClickDelay = .milliseconds(400)
        addAnger(model)
        #expect(model.changeMessage != nil && !model.messageTakesClicks)
        try await Task.sleep(for: .milliseconds(250))
        let clock = ContinuousClock(), second = clock.now
        addAnger(model, to: 2)
        #expect(!model.messageTakesClicks)
        while !model.messageTakesClicks { try await Task.sleep(for: .milliseconds(5)) }
        #expect(clock.now - second >= .milliseconds(390))
        #expect(model.changeMessage?.canUndo == true)
        model.undo()                                                           // its message is a new one
        #expect(!model.messageTakesClicks)
    }

    @Test func theMessageWaitsOneSecondForClicks() async {
        #expect(await model().messageClickDelay == .seconds(1))
    }

    // MARK: The commands

    @Test func undoActsOnTheGameOnScreen() async {
        let model = await model()
        addAnger(model)
        addAnger(model, game: "yu-gi-oh")
        model.undo()
        #expect(count(model) == 0 && count(model, game: "yu-gi-oh") == 1)
        #expect(model.changeMessage?.text == "Undid: Add Anger" && model.changeMessage?.canUndo == false)
        model.redo()
        #expect(count(model) == 1 && count(model, game: "yu-gi-oh") == 1)
    }

    @Test func nothingIsUndoneUnderASheet() async {
        let model = await model()
        addAnger(model)
        model.showsNewDeck = true
        model.undo()
        #expect(count(model) == 1)
        #expect(model.undoTarget == .none)
        model.textUndo.canUndo = true                                          // a field of the sheet
        #expect(model.undoTarget == .text)
        model.showsNewDeck = false
        model.textUndo.dialogOpen = true                                       // a dialog the model does not know
        #expect(model.undoTarget == .text)
        model.textUndo.canUndo = false
        #expect(model.undoTarget == .none)
    }

    /// The message's button in a second window, under a system dialog of the first: the dialog is looked for at the call,
    /// not as the last Cmd key saw it.
    @Test func nothingIsUndoneOrRedoneUnderADialog() async {
        let model = await model()
        addAnger(model)
        model.dialogIsOpen = { true }
        #expect(!model.textUndo.dialogOpen)
        model.undo()
        #expect(count(model) == 1)
        model.dialogIsOpen = { false }
        model.undo()
        #expect(count(model) == 0)
        model.dialogIsOpen = { true }
        model.redo()
        #expect(count(model) == 0)
    }

    /// The Settings window, or no window at all: a change there is not seen, so only text is undone.
    @Test func aCardIsUndoneOnlyFromAMainWindow() async {
        let model = await model()
        addAnger(model)
        model.textUndo.mainWindowIsKey = false
        #expect(model.undoTarget == .none && model.undoTitle == "Undo")
        model.textUndo.canUndo = true
        #expect(model.undoTarget == .text)
        model.textUndo = TextUndo()
        #expect(model.undoTarget == .library)
        model.undo()
        model.textUndo.mainWindowIsKey = false
        #expect(model.redoTarget == .none && model.redoTitle == "Redo")
    }

    /// Review Focus 4: typing, a card, typing again.
    @Test func theLastOfTextAndCardIsUndoneFirst() async {
        let model = await model()
        #expect(model.undoTarget == .none && model.redoTarget == .none)
        model.textWasTyped()
        model.textUndo.canUndo = true
        #expect(model.undoTarget == .text && model.undoTitle == "Undo")
        addAnger(model)
        #expect(model.undoTarget == .library && model.undoTitle == "Undo Add Anger")
        model.textWasTyped()
        #expect(model.undoTarget == .text)
        model.library.setWanted(1, game: Self.rift, cardKey: "calm", name: "Calm")
        #expect(model.undoTarget == .library)
        model.undo()
        #expect(model.redoTarget == .library && model.redoTitle == "Redo Add Calm to Wanted")
        model.textUndo.canRedo = true
        #expect(model.redoTarget == .library)
        model.textWasTyped()
        #expect(model.redoTarget == .text && model.redoTitle == "Redo")
    }

    /// The iPhone's undo gesture under Quick Add leaves alone what was changed before it was opened.
    @Test func theGestureStopsAtQuickAdd() async {
        let model = await model()
        addAnger(model)
        #expect(model.gestureUndoName?.menu == "Add Anger")
        model.showsQuickAdd = true
        #expect(model.gestureUndoName == nil)
        model.undo()
        #expect(model.gestureRedoName == nil)
        model.showsQuickAdd = false
        #expect(model.gestureRedoName?.menu == "Add Anger")
    }

    // MARK: A deck's screens on the iPhone

    /// Undo there takes back nothing made before the deck was opened: not the deck itself, not a change on another screen.
    @Test func aDecksScreensUndoOnlyWhatWasChangedThere() async throws {
        let model = await model()
        let deck = try #require(model.library.addDeck(game: Self.rift, name: "Wind", format: "standard"))
        model.screen = .deck(deck)
        model.markDeckScreen()
        #expect(model.deckScreenUndoName == nil && model.gestureUndoName == nil, "the deck's creation")
        let card = DeckCard(cardKey: "anger", name: "Anger", section: "main", count: 0)
        model.stepDeckCard(card, by: 1, game: Self.rift, deck: deck)
        #expect(model.deckScreenUndoName?.menu == "Add Anger to Wind" && model.gestureUndoName != nil)
        model.undo()
        #expect(model.deckScreenUndoName == nil && model.gestureRedoName != nil)
        model.stepDeckCard(card, by: 1, game: Self.rift, deck: deck)

        model.screen = .collection
        model.markDeckScreen()
        addAnger(model)
        #expect(model.gestureUndoName?.menu == "Add Anger")
        model.screen = .deck(deck)
        model.markDeckScreen()
        #expect(model.deckScreenUndoName == nil && model.gestureUndoName == nil && model.gestureRedoName == nil)
        #expect(model.library.undoName(game: Self.rift) != nil)
    }

    /// The open panel says nothing of a count it shows; an undo and any other change it does.
    @Test func theOpenDeckPanelHidesOnlyTheMessageOfItsOwnCounts() async throws {
        let model = await model()
        let deck = try #require(model.library.addDeck(game: Self.rift, name: "Wind", format: "standard"))
        model.screen = .deck(deck)
        model.markDeckScreen()
        let card = DeckCard(cardKey: "anger", name: "Anger", section: "main", count: 0)
        model.stepDeckCard(card, by: 1, game: Self.rift, deck: deck)
        #expect(!model.panelShowsChange)
        model.deckPanelOpen = true
        #expect(model.panelShowsChange)
        model.stepDeckCard(card, by: 1, game: Self.rift, deck: deck)
        model.undo()
        #expect(model.changeMessage?.canUndo == false && !model.panelShowsChange)
        addAnger(model)
        #expect(!model.panelShowsChange)
    }
}

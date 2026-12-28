#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TCGCollection2

/// Every sheet as the window presents it, off the screen (`HostTesting`). `TEST_RUNNER_TCG_LOOK_DIR=<dir>` writes pictures.
@MainActor @Suite(.serialized, .oneWindow) struct SheetsHostTests: HostTesting {
    private static let kaisa = "kai sa rebel"
    /// Two active decks that want more copies of one card than are owned.
    private static let riftbound = """
        {"version":1,"collection":[{"productID":721337,"finish":"Normal","count":2,"condition":"","name":"Kai'Sa, Rebel"},
           {"productID":721334,"finish":"Foil","count":1,"condition":"","name":"Dockside Lock-Up"}],
         "decks":[{"id":"a","name":"Wind","format":"standard","active":true,"cards":
           [{"cardKey":"\(kaisa)","name":"Kai'Sa, Rebel","section":"main","count":2}]},
          {"id":"b","name":"Cheap","format":"standard","active":true,"cards":
           [{"cardKey":"\(kaisa)","name":"Kai'Sa, Rebel","section":"main","count":1}]}]}
        """
    private static let empty = #"{"version":1,"collection":[]}"#

    @Observable final class Shown { var isShown = true }

    private struct Presenter<Content: View>: View {
        @Bindable var shown: Shown
        @ViewBuilder let content: Content
        var body: some View { Theme.ground.sheet(isPresented: $shown.isShown) { content } }
    }

    private func riftboundModel() async throws -> AppModel {
        try await model("riftbound", category: 89, screen: "collection", user: Self.riftbound)
    }

    /// The sheet's window, laid out.
    private func present(_ name: String, _ model: AppModel, height: CGFloat = 800, shown: Shown = Shown(), @ViewBuilder _ sheet: () -> some View) async throws -> Host {
        // As in a window in front: the default button is white.
        let content = sheet().environment(model).environment(\.controlActiveState, .key)
        let host = Host(Presenter(shown: shown) { content }, model: model, height: height)
        #expect(await soon { host.window.attachedSheet != nil })
        try await Task.sleep(for: .milliseconds(900))
        host.lookAtSheet(name)
        return host
    }

    private struct Asking: View {
        @Bindable var shown: Shown
        let place: WindowPlace
        var body: some View {
            Theme.ground
                .background { WindowPlaceMark(place: place) }
                .confirmationDialog("Sold 2?", isPresented: $shown.isShown) { Button("Sold 1") {} }
        }
    }

    /// A dialog the app closes itself is gone in that turn of the main loop, not in a later step of AppKit's update cycle,
    /// where closing it can crash (`DialogClosing`).
    @Test func aDialogTheAppClosesIsGoneAtOnce() async throws {
        let shown = Shown(), place = WindowPlace(), model = try await riftboundModel()
        let host = Host(Asking(shown: shown, place: place), model: model)
        #expect(await soon { host.window.attachedSheet != nil })
        #expect(place.window === host.window)
        try await Task.sleep(for: .milliseconds(600))
        place.drawnNow { shown.isShown = false }
        #expect(host.window.attachedSheet == nil)
        #expect(!shown.isShown)
    }

    private static let forSale = """
        {"version":1,"collection":[{"productID":721334,"finish":"Normal","count":3,"condition":"","name":"Dockside Lock-Up"}],
         "forSale":[{"productID":721334,"finish":"Normal","count":2,"name":"Dockside Lock-Up"}],
         "decks":[{"id":"d","name":"Wind","format":"standard","active":false,"cards":[]}]}
        """

    /// Presses the "Sold" of the one card for sale.
    private func askSold(_ host: Host) async throws {
        let cell = "for-sale-cell-721334-Normal", button = "for-sale-sold-721334-Normal"
        try #require(await soon { host.frame(cell) != nil && host.frame(button) != nil }, "no cell")
        try await Task.sleep(for: .milliseconds(600))
        await host.wake()
        let place = try #require(host.frame(cell)), sold = try #require(host.frame(button))
        await host.point(place.midX, place.midY)
        await host.click(sold.midX, sold.midY)
        try #require(await soon { host.window.attachedSheet != nil }, "no dialog")
        try await Task.sleep(for: .milliseconds(600))
    }

    /// The Sold dialog whose count changed closes inside `drawNow`, not in a layout of AppKit's own, and comes back.
    @Test func theSoldDialogClosesInItsOwnTurn() async throws {
        let model = try await model("riftbound", category: 89, screen: "for-sale", user: Self.forSale)
        let state = ForSaleScreenState(gameID: "riftbound")
        let host = Host(stack(Bindable(state).path, on: .forSale) { ForSaleView(state: state) }, model: model)
        defer { host.closeSheet() }
        try await askSold(host)
        var closes: [Bool] = []
        let observer = NotificationCenter.default.addObserver(forName: NSWindow.didEndSheetNotification, object: host.window, queue: nil) { _ in
            let isDrawn = Thread.callStackSymbols.contains { $0.contains("drawNow") }
            MainActor.assumeIsolated { closes.append(isDrawn) }
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        let key = PrintingKey(productID: 721334, finish: "Normal")
        model.library.setForSale(1, game: "riftbound", key: key, name: "Dockside Lock-Up")
        #expect(await soon { !closes.isEmpty }, "it did not close")
        #expect(await soon { host.window.attachedSheet != nil }, "it did not open again")
        #expect(closes == [true])
    }

    /// A game or the Player role turned off in Settings takes the dialog of the screen it leaves with it, before the switch's
    /// own code has ended.
    @Test(arguments: [ProfileRows.Member.followed, .player]) func aDialogGoesWithItsScreen(off member: ProfileRows.Member) async throws {
        let model = try await model("riftbound", category: 89, screen: member == .player ? "deck:d" : "for-sale", user: Self.forSale)
        let state = DeckScreenState(gameID: "riftbound", deckID: "d")
        let host = member == .player ? Host(DeckOrNot(state: state), model: model) : Host(RootView(), model: model, height: 800)
        defer { host.closeSheet() }
        if member == .player {
            try await Task.sleep(for: .seconds(1))
            state.confirmsDelete = true
            try #require(await soon { host.window.attachedSheet != nil }, "no dialog")
            try await Task.sleep(for: .milliseconds(600))
        } else {
            try await askSold(host)
        }
        let rendered = GamesSettingsPane.profiles(model.library)
        GamesSettingsPane.binding(model: model, rendered: rendered).wrappedValue
            = ProfileRows.toggled(rendered, game: "riftbound", member: member)
        #expect(host.window.attachedSheet == nil)
        #expect(model.screen == .collection)
        #expect((model.gameID == "riftbound") == (member == .player))
    }

    /// The deck's page while it is the screen, as `RootView` shows it.
    private struct DeckOrNot: View {
        @Bindable var state: DeckScreenState
        @Environment(AppModel.self) private var model
        var body: some View {
            HostStack(path: $state.path, screen: .deck("d")) {
                if case .deck = model.screen { DeckView(state: state) } else { Theme.ground }
            }
        }
    }

    /// Quick Add from the menu bar, on a screen it would leave: not under a dialog, as Undo.
    @Test func quickAddWaitsForADialog() async throws {
        let model = try await model("riftbound", category: 89, screen: "sets", user: Self.riftbound)
        let shown = Shown(), place = WindowPlace(), host = Host(Asking(shown: shown, place: place), model: model)
        defer { host.closeSheet() }
        try #require(await soon { host.window.attachedSheet != nil })
        let asked = model.quickAddAsked
        model.openQuickAdd()
        #expect(model.screen == .sets && model.quickAddAsked == asked && host.window.attachedSheet != nil)
        try await Task.sleep(for: .milliseconds(600))
        place.drawnNow { shown.isShown = false }
        model.openQuickAdd()
        #expect(model.screen == .collection && model.quickAddAsked == asked + 1)
    }

    /// On the screen, whose y runs upwards.
    private func frame(_ identifier: String, _ host: Host) throws -> CGRect {
        let element = try #require(host.accessible(identifier), "no \(identifier)")
        return try #require(element.value(forKey: "accessibilityFrame") as? CGRect)
    }

    /// The colour at a point of the screen, in the sheet or, without one, the window.
    private func colour(at point: CGPoint, _ host: Host) throws -> NSColor {
        let place = (host.window.attachedSheet ?? host.window).frame, picture = try #require(host.sheetPicture())
        let scale = CGFloat(picture.pixelsWide) / place.width
        return try #require(picture.colorAt(x: Int((point.x - place.minX) * scale), y: Int((place.maxY - point.y) * scale))?
            .usingColorSpace(.sRGB))
    }

    private func isColour(_ a: NSColor, _ b: Color) -> Bool {
        guard let b = NSColor(b).usingColorSpace(.sRGB) else { return false }
        return max(abs(a.redComponent - b.redComponent), abs(a.greenComponent - b.greenComponent), abs(a.blueComponent - b.blueComponent)) < 0.03
    }

    /// A button's fill, left of its label.
    private func fill(_ button: String, _ host: Host) throws -> NSColor {
        let frame = try frame(button, host)
        return try colour(at: CGPoint(x: frame.minX + 5, y: frame.midY), host)
    }

    /// The sheet's ground just inside its left edge, and its buttons' height.
    private func check(_ host: Host, buttons: [String]) throws {
        let sheet = try #require(host.window.attachedSheet)
        let ground = try colour(at: CGPoint(x: sheet.frame.minX + 6, y: sheet.frame.midY), host)
        #expect(isColour(ground, Theme.surface), "the ground is \(ground)")
        for button in buttons {
            let frame = try frame(button, host)
            #expect(abs(frame.height - 28) < 0.6, "\(button): \(frame)")
            #expect(sheet.frame.contains(frame), "\(button) leaves the sheet")
        }
    }

    private func checkField(_ identifier: String, _ host: Host) throws {
        let frame = try frame(identifier, host)
        let fill = try colour(at: CGPoint(x: frame.maxX - 4, y: frame.midY), host)
        #expect(isColour(fill, Theme.field), "\(identifier) is \(fill)")
    }

    /// The segmented control's own action, as a click on the segment.
    private func pressSegment(_ index: Int, _ host: Host) throws {
        func find(_ view: NSView) -> NSSegmentedControl? { view as? NSSegmentedControl ?? view.subviews.lazy.compactMap(find).first }
        let control = try #require(host.window.attachedSheet?.contentView.flatMap(find), "no segmented control")
        control.selectedSegment = index
        control.sendAction(control.action, to: control.target)
    }

    /// A sheet's view in the window itself. The test's process is never the active app: a press must count although it is
    /// the one that would activate the window.
    private func inWindow(_ view: some View, _ model: AppModel) -> Host {
        Host(view.frame(maxWidth: .infinity, maxHeight: .infinity).allowsWindowActivationEvents(true), model: model)
    }

    /// The whole field takes a click; one on the text is the text's own, so a drag there still selects.
    @Test func theWholeFieldTakesAClick() async throws {
        let model = try await riftboundModel()
        let host = inWindow(NewDeckSheet(gameID: "riftbound", deckNames: []), model)
        defer { host.window.close() }
        #expect(await soon { host.accessible("new-deck-name") != nil })
        await host.wake()
        let field = try frame("new-deck-name", host)
        for x in [field.minX + 4, field.maxX - 4] {
            host.window.makeFirstResponder(nil)
            try await Task.sleep(for: .milliseconds(200))
            #expect(!(host.window.firstResponder is NSTextView))
            let place = host.place(CGPoint(x: x, y: field.midY))
            await host.click(place.x, place.y)
            #expect(await soon { host.window.firstResponder is NSTextView }, "a click at \(x) in \(field)")
        }
        host.window.makeFirstResponder(nil)
        for x in [field.minX + 14, field.midX, field.maxX - 14] {
            let hit = host.view(at: CGPoint(x: x, y: field.midY))
            #expect(hit is NSTextField, "\(String(describing: hit)) lies over the text")
        }
    }

    /// The editor's edge shows that the keys go there.
    @Test func theEditorsEdgeFollowsTheKeys() async throws {
        let model = try await riftboundModel()
        model.pasteDeck(into: nil, name: "Pasted", format: "standard", text: "1 Calm Rune\n")
        let host = inWindow(PasteDeckSheet(paste: try #require(model.pasting)), model)
        defer { host.window.close() }
        #expect(await soon { host.accessible("paste-text") != nil })
        let editor = try frame("paste-text", host)
        func edgeIsLit() throws -> Bool {
            try stride(from: CGFloat(0), through: 14, by: 0.5).contains {
                isColour(try colour(at: CGPoint(x: editor.minX - $0, y: editor.midY), host), Theme.accent)
            }
        }
        #expect(try !edgeIsLit())
        let text = try #require(host.view(at: CGPoint(x: editor.midX, y: editor.midY)) as? NSTextView)
        host.window.makeFirstResponder(text)
        try await Task.sleep(for: .milliseconds(400))
        host.lookAtSheet("paste-text-focused")
        #expect(try edgeIsLit(), "no edge around the focused editor")
    }

    @Test func newDeck() async throws {
        let model = try await model("magic-the-gathering", category: 1, screen: "collection", user: Self.empty)
        let host = try await present("new-deck", model) { NewDeckSheet(gameID: "magic-the-gathering", deckNames: []) }
        defer { host.closeSheet() }
        try check(host, buttons: ["new-deck-cancel", "new-deck-create", "new-deck-paste"])
        try checkField("new-deck-name", host)
        #expect(isColour(try fill("new-deck-create", host), Theme.text))
        #expect(isColour(try fill("new-deck-cancel", host), Theme.raised))
    }

    @Test(arguments: [true, false]) func newDeckKeys(creates: Bool) async throws {
        let model = try await riftboundModel(), shown = Shown()
        let host = try await present("new-deck-keys", model, shown: shown) { NewDeckSheet(gameID: "riftbound", deckNames: []) }
        defer { host.closeSheet() }
        if creates { await host.pressInSheet("\r", code: 36) } else { await host.pressInSheet("\u{1b}", code: 53) }
        #expect(await soon { !shown.isShown }, "the sheet stays")
        #expect(model.library.decks(game: "riftbound").count == (creates ? 3 : 2))
    }

    @Test(arguments: [true, false]) func pasteKeys(creates: Bool) async throws {
        let model = try await riftboundModel()
        model.pasteDeck(into: nil, name: "Pasted", format: "standard", text: "3 Dockside Lock-Up\n")
        let paste = try #require(model.pasting)
        let shown = Shown(), host = try await present("paste-keys", model, shown: shown) { PasteDeckSheet(paste: paste) }
        defer { host.closeSheet() }
        #expect(await soon { paste.canRead })
        paste.startRead()
        #expect(await soon { paste.canApply })
        try await Task.sleep(for: .milliseconds(300))
        if creates { await host.pressInSheet("\r", code: 36) } else { await host.pressInSheet("\u{1b}", code: 53) }
        // Escape in a field ends the presentation, which in the app is `pasting` itself.
        #expect(await soon { model.pasting == nil || !shown.isShown }, "the sheet stays")
        #expect(model.library.decks(game: "riftbound").contains { $0.name == "Pasted" } == creates)
    }

    @Test func escapeClosesASheetOfOneButton() async throws {
        let model = try await riftboundModel(), shown = Shown()
        let export = try await present("export-keys", model, shown: shown) { DeckExportSheet(deckName: "Wind", text: "1 Calm Rune") }
        await export.pressInSheet("\u{1b}", code: 53)
        #expect(await soon { !shown.isShown }, "Export stays")
        export.closeSheet()
        let file = tempRoot().appending(path: "other.txt")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fixture("not-an-export.txt").write(to: file)
        await model.importCSV(from: file)
        let importing = try #require(model.importing)
        let host = try await present("import-close", model) { ImportSheet(importModel: importing) }
        defer { host.closeSheet() }
        #expect(await soon { host.accessible("import-close") != nil })
        await host.pressInSheet("\u{1b}", code: 53)
        #expect(await soon { model.importing == nil }, "Import stays")
    }

    @Test func rename() async throws {
        let model = try await riftboundModel()
        let host = try await present("rename", model) { RenameDeckSheet(gameID: "riftbound", deckID: "a", name: "Wind") }
        defer { host.closeSheet() }
        try check(host, buttons: ["deck-rename-cancel", "deck-rename-save"])
        try checkField("deck-rename-field", host)
    }

    @Test func export() async throws {
        let model = try await riftboundModel()
        let deck = try #require(model.library.deck(game: "riftbound", id: "a"))
        let text = DeckExport.text(deck, format: try #require(Games.game("riftbound")?.formats.first))
        let host = try await present("export", model) { DeckExportSheet(deckName: "Wind", text: text) }
        defer { host.closeSheet() }
        try check(host, buttons: ["deck-export-copy", "deck-export-done"])
        #expect(host.accessible("deck-export-format") == nil, "an image without one")
    }

    /// Text first; "Image" shows the deck's picture with Copy and Save….
    @Test func exportADeckAsAnImage() async throws {
        let model = try await riftboundModel()
        let deck = try #require(model.library.deck(game: "riftbound", id: "a")), game = try #require(Games.game("riftbound"))
        let state = DeckScreenState(gameID: "riftbound", deckID: "a")
        await state.join.run(DeckJoin.deckKey(game: "riftbound", model: model), cardKeys: Set(deck.cards.map(\.cardKey)), model: model)
        let content = try #require(state.content(deck, game: game, model: model))
        let image = try #require(DeckImage(deck, content: content, game: game, ygo: nil))
        #expect(image.cards == deck.cards.reduce(0) { $0 + $1.count })
        #expect(image.headings.flatMap(\.lines).count == deck.cards.count)
        let host = try await present("export-deck-text", model) { DeckExportSheet(deckName: "Wind", text: "x", image: ImageJob(image)) }
        defer { host.closeSheet() }
        #expect(host.accessible("deck-export-text") != nil)
        let format = try frame("deck-export-format", host)
        #expect(format.width > 0)
        try pressSegment(1, host)
        #expect(await soon { host.accessible("image-export-preview") != nil })
        try await Task.sleep(for: .milliseconds(500))
        host.lookAtSheet("export-deck-image")
        try check(host, buttons: ["image-export-copy", "image-export-save", "deck-export-done"])
        #expect(host.accessible("deck-export-copy") == nil)
    }

    @Test func exportPickedCards() async throws {
        let model = try await riftboundModel()
        let cards = CardsImage(title: "For Sale", cards: [.init(name: "Calm Rune", detail: "R02a", count: 3, price: ShownPrice(amount: 2, isLow: false), picture: nil),
                                                          .init(name: "Dockside Lock-Up", detail: "136/167", count: 1, price: nil, picture: nil)])
        let export = ImageExport(ImageJob(cards, list: .forSale, gameID: "riftbound", date: .now, timeZone: .gmt))
        let host = try await present("export-cards", model) { ImageExportSheet(export: export) {} }
        defer { host.closeSheet() }
        #expect(await soon { host.accessible("image-export-preview") != nil })
        host.lookAtSheet("export-cards")
        try check(host, buttons: ["image-export-close", "image-export-copy", "image-export-save"])
        #expect(host.pressAccessible("image-export-prices"))
        #expect(await soon { export.png(prices: false) != nil }, "Prices draws no other picture")
    }

    @Test func paste() async throws {
        let model = try await riftboundModel()
        model.pasteDeck(into: nil, name: "Pasted", format: "standard",
                        text: "Main Deck:\n3 Dockside Lock-Up\n2 Kai'Sa, Rebl\n1 Calm Rune\n0 Calm Rune\nnot a card line\n")
        let paste = try #require(model.pasting)
        let host = try await present("paste-text", model) { PasteDeckSheet(paste: paste) }
        defer { host.closeSheet() }
        try check(host, buttons: ["paste-cancel", "paste-read"])
        try checkField("paste-name", host)
        paste.startRead()
        #expect(await soon { paste.step == .table })
        try await Task.sleep(for: .milliseconds(500))
        host.lookAtSheet("paste-table")
        try check(host, buttons: ["paste-cancel", "paste-back", "paste-apply"])
        // Off, for a line is not recognised: as a button beside it that is off.
        let off = try fill("paste-apply", host)
        #expect(isColour(off, Theme.raised), "\(off)")
    }

    @Test func importing() async throws {
        let model = try await riftboundModel()
        let file = tempRoot().appending(path: "export.csv")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fixture("collection-mixed.csv").write(to: file)
        await model.importCSV(from: file)
        let importing = try #require(model.importing)
        let host = try await present("import", model) { ImportSheet(importModel: importing) }
        defer { host.closeSheet() }
        try check(host, buttons: ["import-cancel", "import-apply"])
    }

    @Test func sharing() async throws {
        let model = try await riftboundModel()
        let decks = model.library.decks(game: "riftbound")
        let needs = DeckNeeds.needs(decks: decks, sharing: [:], owned: { _ in 2 }, isBasic: { _ in false })
        let host = try await present("sharing", model) { SharingSheet(gameID: "riftbound", needs: Array(needs.values)) }
        defer { host.closeSheet() }
        try check(host, buttons: ["sharing-cancel", "sharing-done", "sharing-share-all", "sharing-buy-all"])
    }

    @Test func folder() async throws {
        let model = try await riftboundModel()
        let host = try await present("folder", model) { UserFolderSheet() }
        defer { host.closeSheet() }
        try check(host, buttons: ["user-folder-choose"])
    }

    @Test func firstRun() async throws {
        let model = try await riftboundModel()
        let host = try await present("first-run", model) { OnboardingSheet() }
        defer { host.closeSheet() }
        try check(host, buttons: ["onboarding-continue"])
    }

    @Test func settings() async throws {
        let model = try await riftboundModel()
        let host = Host(GamesSettingsPane(), model: model, height: 300)
        defer { host.window.close() }
        try await Task.sleep(for: .milliseconds(700))
        host.look("settings")
        #expect(try frame("settings-games", host).width == Theme.settingsWidth)
    }

    /// (Sets has no button on its empty screen.)
    @Test(arguments: [("collection", ["collection-empty-quick-add", "collection-empty-import"]), ("wanted", ["wanted-search-catalog"]),
                      ("for-sale", ["for-sale-open-collection"]), ("deck:e", ["deck-empty-add-cards", "deck-empty-paste"])])
    func emptyScreen(screen: String, buttons: [String]) async throws {
        let user = #"{"version":1,"collection":[],"decks":[{"id":"e","name":"Empty","format":"standard","active":false,"cards":[]}]}"#
        let model = try await model("riftbound", category: 89, screen: screen, user: user)
        let host = Host(RootView().environment(\.controlActiveState, .key), model: model, height: 450)
        defer { host.window.close() }
        #expect(await soon { host.accessible(buttons[0]) != nil })
        try await Task.sleep(for: .milliseconds(500))
        host.look("empty-\(screen.prefix(4))")
        for (index, button) in buttons.enumerated() {
            #expect(abs(try frame(button, host).height - 28) < 0.6, "\(button)")
            let fill = try fill(button, host)
            #expect(isColour(fill, index == 0 ? Theme.text : Theme.raised), "\(button): \(fill)")
        }
        if screen == "collection" {
            let link = try frame("collection-search-catalog", host)
            #expect(isColour(try colour(at: CGPoint(x: link.minX - 3, y: link.midY), host), Theme.ground), "the link has a fill")
        }
    }
}

extension Host {
    /// From the window's top left, for `click`.
    func place(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x - window.frame.minX, y: window.frame.maxY - point.y) }

    /// What a press at a point of the screen hits.
    func view(at point: CGPoint) -> NSView? {
        window.contentView?.superview?.hitTest(window.convertPoint(fromScreen: point))
    }

    func pressInSheet(_ characters: String, code: UInt16) async {
        guard let sheet = window.attachedSheet else { return }
        sheet.makeKey()
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            guard window.attachedSheet === sheet, let event = NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: sheet.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters,
                isARepeat: false, keyCode: code) else { return }
            Self.post(event)
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    /// A window closed under its sheet keeps it: every later test would find a dialog open (`AppModel.dialogIsOpen`).
    func closeSheet() {
        if let sheet = window.attachedSheet { window.endSheet(sheet); sheet.orderOut(nil) }
        window.close()
    }

    func sheetPicture() -> NSBitmapImageRep? {
        guard let view = (window.attachedSheet ?? window).contentView?.superview, let picture = view.bitmapImageRepForCachingDisplay(in: view.bounds)
        else { return nil }
        view.cacheDisplay(in: view.bounds, to: picture)
        return picture
    }

    func lookAtSheet(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["TCG_LOOK_DIR"], let picture = sheetPicture() else { return }
        try? picture.representation(using: .png, properties: [:])?.write(to: URL(filePath: dir).appending(path: "\(name).png"))
    }
}
#endif

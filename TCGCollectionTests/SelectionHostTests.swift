#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TCGCollection2

/// Selection in the real list views, in a window off the screen: the clicks and keys are events of the app itself, so no
/// pointer moves. What a person sees and hears of it is the UI tests'.
@MainActor @Suite(.serialized) struct SelectionHostTests {
    /// Swiftwind Panther Warrior's two printings.
    private static let superRare = 719834, starlight = 719835
    private static let panther = "swiftwind panther warrior"

    // MARK: The window

    @MainActor final class Host {
        let window: NSWindow
        private static var launched = false

        private func pump() {
            guard !NSApp.isRunning else { return }
            while let event = NSApp.nextEvent(matching: .any, until: .distantPast, inMode: .default, dequeue: true) { NSApp.sendEvent(event) }
        }

        init(_ view: some View, model: AppModel, height: CGFloat = 600) {
            // Run by `xctest` itself, without the app: nothing takes the events from the queue (`pump`).
            if !NSApplication.shared.isRunning, !Self.launched {
                Self.launched = true
                NSApp.setActivationPolicy(.accessory)
                NSApp.finishLaunching()
            }
            let hosting = NSHostingController(rootView: view.environment(model))
            hosting.sceneBridgingOptions = .all                  // a page's title is the window's
            window = NSWindow(contentViewController: hosting)
            window.isReleasedWhenClosed = false
            window.setFrame(CGRect(x: -3000, y: -3000, width: 900, height: height), display: true)
            window.orderBack(nil)
            window.makeKey()
        }

        /// Through the app's own queue. Without a running app (the test bundle run by `xctest` itself) nobody takes the events
        /// out of it but this.
        static func post(_ event: NSEvent) {
            let app = NSApplication.shared
            app.postEvent(event, atStart: false)
            guard !app.isRunning else { return }
            while let next = app.nextEvent(matching: .any, until: .distantPast, inMode: .default, dequeue: true) {
                // Not to its window: the app gives it to the local monitors first (`CardPanelEvents`).
                app.sendEvent(next)
            }
        }

        /// `x`, `y` from the window's top left.
        func click(_ x: CGFloat, _ y: CGFloat, times: Int = 1, modifiers: NSEvent.ModifierFlags = []) async {
            for count in 1...times {
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    let event = NSEvent.mouseEvent(with: type, location: CGPoint(x: x, y: window.frame.height - y), modifierFlags: modifiers,
                                                   timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                                   context: nil, eventNumber: 0, clickCount: count, pressure: 1)!
                    Self.post(event)
                    try? await Task.sleep(for: .milliseconds(30))
                }
            }
            pump()
            try? await Task.sleep(for: .milliseconds(400))
        }

        func press(_ characters: String, code: UInt16, modifiers: NSEvent.ModifierFlags = []) async {
            let arrow = code >= 123 && code <= 126
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                let event = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: arrow ? modifiers.union([.numericPad, .function]) : modifiers,
                                             timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                             context: nil, characters: characters, charactersIgnoringModifiers: characters,
                                             isARepeat: false, keyCode: code)!
                Self.post(event)
                try? await Task.sleep(for: .milliseconds(30))
            }
            pump()
            try? await Task.sleep(for: .milliseconds(400))
        }

        func minus() async { await press("-", code: 27) }
        func plus() async { await press("+", code: 69) }
        func right() async { await press(String(UnicodeScalar(NSRightArrowFunctionKey)!), code: 124) }
        func down() async { await press(String(UnicodeScalar(NSDownArrowFunctionKey)!), code: 125) }
        func left() async { await press(String(UnicodeScalar(NSLeftArrowFunctionKey)!), code: 123) }
        func up() async { await press(String(UnicodeScalar(NSUpArrowFunctionKey)!), code: 126) }
    }

    /// True as soon as `condition` holds, for 6 s at most.
    func soon(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<60 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return condition()
    }

    /// The model on the fixtures of one game, synced; `user` is its game file.
    func model(_ game: String, category: Int, screen: String, user: String, products: Data? = nil) async throws -> AppModel {
        let root = tempRoot()
        let folder = AppPaths.userTestRoot(root)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(user.utf8).write(to: folder.appending(path: "\(game).json"))
        let model = AppModel(options: LaunchOptions(arguments: ["app", "-store", root.path, "-game", game, "-screen", screen,
                                                                "-inspector", "NO"]),
                             catalogClient: FakeCatalog(groups: try fixture("groups-\(category).json"),
                                                        products: try products ?? fixture("products-\(category).json"), category: category),
                             archiveClient: FakeArchive(files: [:]), fetcher: FakeFetcher(body: try fixture("cardinfo-sample.json")))
        await model.start()
        return model
    }

    /// A list in its stack, as `RootView` puts it there: beside a sidebar (hidden here). Without the split view a pushed page
    /// inherits the stack's environment, and the page tests below pass with the fault they are for.
    struct Stack<List: View>: View {
        @Binding var path: NavigationPath
        let screen: Screen
        @ViewBuilder let list: List
        @Environment(AppModel.self) private var model

        var body: some View {
            // Read here: a page the test pushes makes this body run again.
            let _ = path.count
            NavigationSplitView(columnVisibility: .constant(.detailOnly)) {
                Color.clear
            } detail: {
                ListStack(path: $path.kept(on: screen, in: model)) { list }
            }
        }
    }

    func stack(_ path: Binding<NavigationPath>, on screen: Screen, @ViewBuilder _ list: () -> some View) -> some View {
        Stack(path: path, screen: screen, list: list)
    }

    // MARK: 1. The selection is what the cell shows

    @Test func aFilterThatShowsAnotherPrintingIsFollowed() async throws {
        let model = try await model("yu-gi-oh", category: 2, screen: "all-cards", user: #"{"version":1,"collection":[]}"#)
        let state = CatalogScreenState(gameID: "yu-gi-oh", search: "")
        let host = Host(CatalogStack(gameID: "yu-gi-oh", state: state, confirmRebuild: .constant(false)), model: model)
        defer { host.window.close() }
        state.filter.rarity = "Super Rare"
        #expect(await soon { state.cards?.contains { $0.cover.productID == Self.superRare } == true })
        let card = try #require(state.cards?.first { $0.id == Self.panther })
        state.selected = CardSelection(id: card.id, product: card.cover, cardKey: card.id, name: card.name, finish: nil,
                                       offersPrintings: true)
        state.filter.rarity = "Starlight Rare"
        #expect(await soon { state.cards?.contains { $0.cover.productID == Self.starlight } == true })
        #expect(await soon { state.selected?.productID == Self.starlight }, "the ring is on a card the panel does not show")
        #expect(state.selected?.page == .card(CardTarget(gameID: "yu-gi-oh", cardKey: Self.panther, startProductID: Self.starlight)))
        // The cell is gone: the card stays selected.
        state.filter.rarity = "Ultra Rare"
        #expect(await soon { state.cards?.contains { $0.id == Self.panther } == false })
        try await Task.sleep(for: .milliseconds(300))
        #expect(state.selected?.productID == Self.starlight)
    }

    @Test func aPrintingPickedInThePanelStays() async throws {
        let model = try await model("yu-gi-oh", category: 2, screen: "all-cards", user: #"{"version":1,"collection":[]}"#)
        let state = CatalogScreenState(gameID: "yu-gi-oh", search: "")
        let host = Host(CatalogStack(gameID: "yu-gi-oh", state: state, confirmRebuild: .constant(false)), model: model)
        defer { host.window.close() }
        #expect(await soon { state.cards?.contains { $0.id == Self.panther } == true })
        let card = try #require(state.cards?.first { $0.id == Self.panther })
        let printings = try await model.reader.printings(game: "yu-gi-oh", cardKey: Self.panther)
        let other = try #require(printings.first { $0.productID != card.cover.productID })
        state.selected = CardSelection(id: card.id, product: card.cover, cardKey: card.id, name: card.name, finish: nil,
                                       offersPrintings: true).showing(other)
        state.filter.rarity = card.cover.rarity
        #expect(await soon { state.cards?.first { $0.id == Self.panther }?.printings == 1 })
        try await Task.sleep(for: .milliseconds(300))
        #expect(state.selected?.productID == other.productID)
    }

    /// The first click of a double-click must not put the cell's own printing back.
    @Test func aDoubleClickOpensThePickedPrinting() async throws {
        let model = try await model("yu-gi-oh", category: 2, screen: "all-cards", user: #"{"version":1,"collection":[]}"#)
        let state = CatalogScreenState(gameID: "yu-gi-oh", search: "swiftwind")
        let host = Host(CatalogStack(gameID: "yu-gi-oh", state: state, confirmRebuild: .constant(false)), model: model)
        defer { host.window.close() }
        #expect(await soon { state.cards?.count == 1 })
        let card = try #require(state.cards?.first)
        let printings = try await model.reader.printings(game: "yu-gi-oh", cardKey: Self.panther)
        let other = try #require(printings.first { $0.productID != card.cover.productID })
        try await Task.sleep(for: .milliseconds(500))
        await host.click(100, 160)
        #expect(state.selected?.productID == card.cover.productID, "the click hit no card")
        state.selected = state.selected?.showing(other)
        await host.click(100, 160, times: 2)
        #expect(state.selected?.productID == other.productID)
        #expect(await soon { state.path.count == 1 })
        var expected = NavigationPath()
        expected.append(CardTarget(gameID: "yu-gi-oh", cardKey: Self.panther, startProductID: other.productID))
        #expect(state.path == expected, "another printing's page")
    }

    @Test func aNewPinIsFollowed() async throws {
        let model = try await model("yu-gi-oh", category: 2, screen: "wanted", user: """
            {"version":1,"collection":[],"wanted":[{"cardKey":"\(Self.panther)","name":"Swiftwind Panther Warrior","count":1,
             "pinProductID":\(Self.superRare),"pinFinish":"Normal"}]}
            """)
        let state = WantedScreenState(gameID: "yu-gi-oh")
        let host = Host(stack(Bindable(state).path, on: .wanted) { WantedView(state: state) }, model: model)
        defer { host.window.close() }
        #expect(await soon { state.join.read != nil })
        let product = try #require(try await model.reader.product(Self.superRare))
        state.selected = CardSelection(id: Self.panther, product: product, cardKey: Self.panther, name: product.cardName,
                                       finish: "Normal", offersPrintings: true)
        model.library.setPin(PrintingKey(productID: Self.starlight, finish: "Normal"), game: "yu-gi-oh", cardKey: Self.panther)
        #expect(await soon { state.selected?.productID == Self.starlight })
    }

    @Test func aDeckLinesNewPrintingIsFollowed() async throws {
        let model = try await model("yu-gi-oh", category: 2, screen: "deck:d", user: """
            {"version":1,"collection":[],"decks":[{"id":"d","name":"Deck","format":"standard","active":false,"cards":
             [{"cardKey":"\(Self.panther)","name":"Swiftwind Panther Warrior","section":"main","count":1,"productID":\(Self.superRare)}]}]}
            """)
        let state = DeckScreenState(gameID: "yu-gi-oh", deckID: "d")
        let host = Host(stack(Bindable(state).path, on: .deck("d")) { DeckView(state: state) }, model: model)
        defer { host.window.close() }
        #expect(await soon { state.join.read != nil })
        let line = DeckCardKey(cardKey: Self.panther, section: "main")
        let product = try #require(try await model.reader.product(Self.superRare))
        state.selected = CardSelection(id: "\(Self.panther)|main", product: product, cardKey: Self.panther,
                                       name: product.cardName, finish: nil, offersPrintings: false)
        model.library.setDeckPrinting(Self.starlight, game: "yu-gi-oh", deck: "d", key: line)
        #expect(await soon { state.selected?.productID == Self.starlight })
    }

    // MARK: 3. The place in the list

    private static let fourRows = """
        {"version":1,"collection":[
         {"productID":722282,"finish":"Normal","count":3,"condition":"","name":"Calm Rune (R02a)"},
         {"productID":721334,"finish":"Foil","count":1,"condition":"","name":"Dockside Lock-Up"},
         {"productID":721334,"finish":"Normal","count":2,"condition":"","name":"Dockside Lock-Up"},
         {"productID":721337,"finish":"Normal","count":1,"condition":"","name":"Kai'Sa, Rebel"}]}
        """

    /// Click, `-` to 0, an arrow: the next card, not the first one of the list.
    @Test func afterACardIsGoneTheArrowsGoOnFromItsPlace() async throws {
        let model = try await model("riftbound", category: 89, screen: "collection", user: Self.fourRows)
        let state = CollectionScreenState(gameID: "riftbound")
        let host = Host(stack(Bindable(state).path, on: .collection) { CollectionView(state: state) }, model: model)
        defer { host.window.close() }
        #expect(await soon { state.join.entries?.count == 4 })
        try await Task.sleep(for: .milliseconds(500))
        // By name, five columns: the second cell.
        await host.click(280, 160)
        try #require(state.selected?.id == "721334|Foil", "the click selected \(state.selected?.id ?? "nothing")")
        await host.minus()
        #expect(await soon { model.library.rows(game: "riftbound").count == 3 })
        await host.right()
        #expect(state.selected?.id == "721334|Normal")
        await host.plus()
        #expect(model.library.count(game: "riftbound", key: PrintingKey(productID: 721334, finish: "Normal")) == 3)
        #expect(model.library.count(game: "riftbound", key: PrintingKey(productID: 722282, finish: "Normal")) == 3,
                "+ changed another card")
    }

    /// On a set's page with Missing, `+` takes the card out of the list.
    @Test func afterACardIsNoLongerMissingTheArrowsGoOnFromItsPlace() async throws {
        let model = try await model("riftbound", category: 89, screen: "sets", user: #"{"version":1,"collection":[]}"#)
        await model.waitForSetIndexes()
        let sets = SetsScreenState(gameID: "riftbound")
        let host = Host(stack(Bindable(sets).path, on: .sets) { SetsView(state: sets) }, model: model)
        defer { host.window.close() }
        #expect(await soon { sets.rows?.isEmpty == false })
        let set = try #require(sets.rows?.max { $0.numbers.total < $1.numbers.total })
        sets.path.append(SetPageTarget(groupID: set.id))
        let page = sets.page(set.id)
        page.filter = .missing
        #expect(await soon { (page.products?.count ?? 0) >= 3 })
        try await Task.sleep(for: .milliseconds(700))
        // By number: Kai'Sa, Dockside Lock-Up, Calm Rune.
        await host.click(280, 200)
        try #require(page.selected?.productID == 721334, "the click selected \(page.selected?.id ?? "nothing")")
        await host.plus()
        #expect(await soon { model.library.rows(game: "riftbound").map(\.productID) == [721334] })
        await host.right()
        #expect(page.selected?.productID == 722282)
    }

    // MARK: 8. A page from a page

    @Test func aSetsPageOpensACardsPage() async throws {
        let model = try await model("riftbound", category: 89, screen: "sets", user: Self.fourRows)
        await model.waitForSetIndexes()
        let state = SetsScreenState(gameID: "riftbound")
        let host = Host(stack(Bindable(state).path, on: .sets) { SetsView(state: state) }, model: model)
        defer { host.window.close() }
        #expect(await soon { state.rows?.isEmpty == false })
        let set = try #require(state.rows?.first { $0.numbers.owned > 0 } ?? state.rows?.first)
        state.path.append(SetPageTarget(groupID: set.id))
        #expect(await soon { state.page(set.id).products?.isEmpty == false })
        try await Task.sleep(for: .milliseconds(700))
        await host.click(100, 200, times: 2)
        #expect(state.page(set.id).selected != nil, "the click hit no card")
        #expect(await soon { state.path.count == 2 }, "a double-click on a set's page opened nothing")
    }

    @Test func addCardsOpensACardsPage() async throws {
        let model = try await model("riftbound", category: 89, screen: "deck:d", user: """
            {"version":1,"collection":[],"decks":[{"id":"d","name":"Deck","format":"standard","active":false,"cards":[]}]}
            """)
        let state = DeckScreenState(gameID: "riftbound", deckID: "d")
        let host = Host(stack(Bindable(state).path, on: .deck("d")) { DeckView(state: state) }, model: model)
        defer { host.window.close() }
        #expect(await soon { state.search.cards?.isEmpty == false })
        try await Task.sleep(for: .milliseconds(700))
        // The search pane's first picture, under the deck's header.
        await host.click(80, 280, times: 2)
        #expect(state.selected?.offersPrintings == true, "the click hit no card")
        #expect(await soon { state.path.count == 1 }, "a double-click in the card search opened nothing")
    }

    // MARK: The whole window: the focus and the toolbar

    func window(_ model: AppModel) -> Host { Host(RootView(), model: model, height: 450) }

    /// The sidebar's list, a table for AppKit.
    func sidebar(_ host: Host) -> NSTableView? {
        func table(in view: NSView) -> NSTableView? {
            (view as? NSTableView) ?? view.subviews.lazy.compactMap { table(in: $0) }.first
        }
        return host.window.contentView.flatMap { table(in: $0) }
    }

    /// With a gallery that could have the keys, the app's window gave them to the search field at launch, and at 900 pt the
    /// Catalog menu, "Clear" and the panel's button were in the overflow. (Here the gallery itself had them.)
    @Test func atLaunchTheSidebarHasTheKeys() async throws {
        let model = try await model("riftbound", category: 89, screen: "all-cards", user: Self.fourRows)
        let host = window(model)
        defer { host.window.close() }
        #expect(await soon { sidebar(host) != nil })
        try await Task.sleep(for: .seconds(1))
        #expect(host.window.firstResponder === sidebar(host), "\(String(describing: host.window.firstResponder))")
    }

    /// A gallery that had the keys leaves with its screen; the arrow keys are then the sidebar's.
    @Test func theArrowsMoveTheSidebarAfterACardWasUsed() async throws {
        let model = try await model("riftbound", category: 89, screen: "all-cards", user: Self.fourRows)
        let host = window(model)
        defer { host.window.close() }
        try await Task.sleep(for: .seconds(2))
        await host.click(320, 200)
        await host.click(120, 132)
        try #require(model.screen == .collection, "the click hit no row")
        await host.down()
        #expect(model.screen == .wanted, "the arrow key was lost")
    }

    /// A screen changed by code leaves the keys where they are: someone may be typing.
    @Test func aSwitchByCodeDoesNotGiveTheSidebarTheKeys() async throws {
        let model = try await model("riftbound", category: 89, screen: "collection", user: Self.fourRows)
        let host = window(model)
        defer { host.window.close() }
        try await Task.sleep(for: .seconds(2))
        await host.click(320, 200)
        try #require(host.window.firstResponder !== sidebar(host), "the click hit no card")
        model.screen = .wanted
        try await Task.sleep(for: .milliseconds(800))
        #expect(host.window.firstResponder !== sidebar(host))
    }

    /// The system's own fill lies over a row's background once the selection has moved, but never over the row's content.
    @Test func theSelectedRowsFillIsInItsContent() async throws {
        let model = try await model("riftbound", category: 89, screen: "all-cards", user: Self.fourRows)
        let host = window(model)
        defer { host.window.close() }
        try await Task.sleep(for: .seconds(2))
        await host.click(120, 132)
        try #require(model.screen == .collection, "the click hit no row")
        let table = try #require(sidebar(host))
        let content = try #require(table.view(atColumn: 0, row: table.selectedRow, makeIfNecessary: false))
        let picture = try #require(content.bitmapImageRepForCachingDisplay(in: content.bounds))
        content.cacheDisplay(in: content.bounds, to: picture)
        // Right of the title, in the row's middle.
        let color = try #require(picture.colorAt(x: picture.pixelsWide * 9 / 10, y: picture.pixelsHigh / 2)?.usingColorSpace(.sRGB))
        let fill = try #require(NSColor(Theme.raised).usingColorSpace(.sRGB))
        #expect(abs(color.redComponent - fill.redComponent) < 0.05 && abs(color.greenComponent - fill.greenComponent) < 0.05
                && abs(color.blueComponent - fill.blueComponent) < 0.05 && color.alphaComponent == 1, "\(color)")
    }
}
#endif

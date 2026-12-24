#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TCGCollection2

/// Opening and closing the card panel, in the real lists in a window off the screen (`SelectionHostTests`): the clicks and
/// keys go through the app, as a person's do.
extension SelectionHostTests {
    /// By name: Calm Rune, Dockside Lock-Up Foil and Normal, Kai'Sa. A deck with the three cards.
    private static let user = """
        {"version":1,"collection":[
         {"productID":722282,"finish":"Normal","count":3,"condition":"","name":"Calm Rune (R02a)"},
         {"productID":721334,"finish":"Foil","count":1,"condition":"","name":"Dockside Lock-Up"},
         {"productID":721334,"finish":"Normal","count":2,"condition":"","name":"Dockside Lock-Up"},
         {"productID":721337,"finish":"Normal","count":1,"condition":"","name":"Kai'Sa, Rebel"}],
         "decks":[{"id":"d","name":"Wind","format":"standard","active":false,"cards":[
          {"cardKey":"kai sa rebel","name":"Kai'Sa, Rebel","section":"main","count":2},
          {"cardKey":"dockside lock up","name":"Dockside Lock-Up","section":"main","count":1},
          {"cardKey":"dockside lock up","name":"Dockside Lock-Up","section":"sideboard","count":2},
          {"cardKey":"calm rune","name":"Calm Rune","section":"runes","count":1}]}]}
        """

    private func collection(_ mode: CollectionViewMode = .gallery, panel: Bool) async throws
        -> (model: AppModel, state: CollectionScreenState, host: Host) {
        let model = try await model("riftbound", category: 89, screen: "collection", user: Self.user)
        model.collectionViewMode = mode
        model.inspectorOpen = panel
        let state = CollectionScreenState(gameID: "riftbound")
        let host = Host(stack(Bindable(state).path, on: .collection) { CollectionView(state: state) }, model: model)
        try #require(await soon { state.join.entries?.count == 4 })
        try await Task.sleep(for: .milliseconds(700))
        // The very first click of a process without its app is lost.
        await host.click(5, 590)
        return (model, state, host)
    }

    private func deck(panel: Bool, search: Bool = false) async throws -> (model: AppModel, state: DeckScreenState, host: Host) {
        let model = try await model("riftbound", category: 89, screen: "deck:d", user: Self.user)
        model.inspectorOpen = panel
        model.deckViewMode = .list
        if !search { model.deckSearch.hide() }
        let state = DeckScreenState(gameID: "riftbound", deckID: "d")
        let host = Host(stack(Bindable(state).path, on: .deck("d")) { DeckView(state: state) }, model: model)
        try #require(await soon { (!search || state.search.cards?.isEmpty == false) && state.join.read != nil })
        try await Task.sleep(for: .milliseconds(700))
        await host.click(5, 590)
        return (model, state, host)
    }

    private func escape(_ host: Host) async { await host.press("\u{1B}", code: 53) }

    private func table(_ host: Host) -> NSTableView? {
        func find(in view: NSView) -> NSTableView? {
            if let table = view as? NSTableView, table.numberOfColumns == 7 { return table }
            return view.subviews.lazy.compactMap { find(in: $0) }.first
        }
        return host.window.contentView.flatMap { find(in: $0) }
    }

    /// The middle of a table's row, `x` from the window's left edge.
    private func rowY(_ row: Int, _ host: Host) throws -> CGFloat {
        let table = try #require(table(host))
        return host.window.frame.height - table.convert(table.rect(ofRow: row), to: nil).midY
    }

    private func page(_ cardKey: String, _ id: Int) -> NavigationPath {
        var path = NavigationPath()
        path.append(CardTarget(gameID: "riftbound", cardKey: cardKey, startProductID: id))
        return path
    }

    // MARK: Opening

    @Test func aPressOpensThePanelAndTheKeysDoNot() async throws {
        let (model, state, host) = try await collection(panel: false)
        defer { host.window.close() }
        await host.click(100, 160)
        try #require(state.selected?.id == "722282|Normal", "the click selected \(state.selected?.id ?? "nothing")")
        #expect(model.inspectorOpen)
        model.closePanel()
        try await Task.sleep(for: .milliseconds(500))
        #expect(state.selected?.id == "722282|Normal", "the selection went with the panel")
        await host.right()
        #expect(state.selected?.id == "721334|Foil", "the arrow moved nothing")
        #expect(!model.inspectorOpen, "a key opened it")
        await host.minus()
        model.undo()
        state.text = "calm"
        try await Task.sleep(for: .milliseconds(500))
        state.text = ""
        try await Task.sleep(for: .milliseconds(500))
        #expect(!model.inspectorOpen, "an undo or a filter opened it")
        // The selected card again, which changes no selection.
        await host.right(); await host.left()
        await host.click(280, 160)
        #expect(model.inspectorOpen)
    }

    @Test func aPressInTheTableOpensThePanel() async throws {
        let (model, state, host) = try await collection(.rows, panel: false)
        defer { host.window.close() }
        let first = try rowY(0, host), second = try rowY(1, host)
        await host.click(100, first)
        try #require(state.selected?.id == "722282|Normal", "the click selected \(state.selected?.id ?? "nothing")")
        #expect(model.inspectorOpen)
        model.closePanel()
        try await Task.sleep(for: .milliseconds(500))
        await host.down()
        #expect(state.selected?.id == "721334|Foil")
        #expect(!model.inspectorOpen, "a key opened it")
        await host.click(100, second)
        #expect(state.selected?.id == "721334|Foil")
        #expect(model.inspectorOpen, "a press on the selected row")
        model.closePanel()
        try await Task.sleep(for: .milliseconds(500))
        // Under the last row.
        await host.click(100, 500)
        #expect(!model.inspectorOpen, "a press on no card opened it")
        await host.click(100, first)
        #expect(model.inspectorOpen)
    }

    // MARK: Closing

    @Test func escapeClosesThePanel() async throws {
        let (model, state, host) = try await collection(panel: true)
        defer { host.window.close() }
        await host.click(100, 160)
        try #require(state.selected != nil)
        await escape(host)
        #expect(!model.inspectorOpen)
        #expect(state.selected?.id == "722282|Normal")
        // The keys stay in the list.
        await host.right()
        #expect(state.selected?.id == "721334|Foil")
        #expect(!model.inspectorOpen)
    }

    @Test func escapeClosesThePanelBesideTheTable() async throws {
        let (model, state, host) = try await collection(.rows, panel: true)
        defer { host.window.close() }
        await host.click(100, try rowY(0, host))
        try #require(state.selected != nil)
        await escape(host)
        #expect(!model.inspectorOpen)
        await host.down()
        #expect(state.selected?.id == "721334|Foil")
    }

    /// From the sidebar, which has the keys at launch; not under a card's page, where no panel is seen.
    @Test func escapeInTheWholeWindow() async throws {
        let model = try await model("riftbound", category: 89, screen: "collection", user: Self.user)
        model.inspectorOpen = true
        let host = window(model)
        defer { host.window.close() }
        try await Task.sleep(for: .seconds(2))
        #expect(host.window.firstResponder === sidebar(host))
        await escape(host)
        #expect(!model.inspectorOpen)
        model.inspectorOpen = true
        await host.click(320, 200, times: 2)
        try #require(await soon { !model.pagesShown.isEmpty }, "no page")
        await escape(host)
        #expect(model.inspectorOpen, "closed unseen")
    }

    @Test func escapeInQuickAddClearsTheTextFirst() async throws {
        let (model, _, host) = try await collection(panel: false)
        defer { host.window.close() }
        model.openQuickAdd()
        #expect(await soon { (host.window.firstResponder as? NSTextView)?.isEditable == true }, "the field has not the keys")
        await host.tap("6", code: 22)
        try #require(model.quickAdd.text == "6")
        await escape(host)
        #expect(model.quickAdd.text.isEmpty)
        #expect(model.inspectorOpen && model.inspectorTab == .quickAdd, "the first Escape closed it")
        await escape(host)
        #expect(!model.inspectorOpen)
    }

    /// Quick Add's search for a set is closed by its own Escape, with and without a text.
    @Test func escapeInTheSetSearchKeepsThePanel() async throws {
        let (model, _, host) = try await deck(panel: false)
        defer { host.window.close() }
        model.openQuickAdd()
        #expect(await soon { (host.window.firstResponder as? NSTextView)?.isEditable == true })
        #expect(await soon { model.quickAdd.off == nil })
        // The panel is still sliding in.
        try await Task.sleep(for: .seconds(1))
        let before = EscapeStop.all(in: host.window).count
        await host.click(host.window.frame.width - 200, Self.setButtonY)
        host.look("set-search")
        try #require(await soon { EscapeStop.all(in: host.window).count > before }, "no set search")
        await escape(host)
        #expect(model.inspectorOpen)
        await escape(host)
        #expect(!model.inspectorOpen)
    }
    private static let setButtonY: CGFloat = 102

    /// The search over the deck first, then the panel.
    @Test func escapeClosesTheSearchOverTheDeckFirst() async throws {
        let model = try await model("riftbound", category: 89, screen: "deck:d", user: Self.user)
        model.inspectorOpen = true
        let host = window(model)
        defer { host.window.close() }
        try await Task.sleep(for: .seconds(2))
        model.deckSearch.show()
        #expect(await soon { host.window.firstResponder is NSTextView }, "the field has not the keys")
        await host.tap("c", code: 8)
        await escape(host)
        #expect(model.deckSearch.isShown && model.inspectorOpen)
        await escape(host)
        #expect(!model.deckSearch.isShown && model.inspectorOpen)
        await escape(host)
        #expect(!model.inspectorOpen)
    }

    /// Also at the window's top edge, where the app's own windows have no title bar over a deck.
    @Test(arguments: [false, true]) func theCrossClosesThePanel(underTheTitleBar: Bool) async throws {
        let (model, state, host) = try await deck(panel: true)
        defer { host.window.close() }
        if underTheTitleBar {
            host.window.styleMask.insert(.fullSizeContentView)
            host.window.titlebarAppearsTransparent = true
            try await Task.sleep(for: .milliseconds(500))
        }
        let selected = state.selected
        host.look("panel-empty-\(underTheTitleBar)")
        let y: CGFloat = underTheTitleBar ? 27 : 59
        // Quick Add's tab, Card's, the X.
        await host.click(host.window.frame.width - 304 + 16 + 95, y)
        #expect(model.inspectorTab == .quickAdd)
        await host.click(host.window.frame.width - 304 + 16 + 25, y)
        #expect(model.inspectorTab == .card)
        await host.click(host.window.frame.width - 16 - 13, y)
        #expect(!model.inspectorOpen)
        #expect(state.selected == selected)
        #expect(host.window.frame.width == 900)
    }

    // MARK: A double-click with the panel closed

    /// The second click of a double-click goes where the first was: the list has moved by then.
    @Test func aDoubleClickInTheGalleryOpensTheFirstCard() async throws {
        let (model, state, host) = try await collection(panel: false)
        defer { host.window.close() }
        // Five columns become three: at the last cell of the row there is then the panel.
        await host.click(630, 160, times: 2)
        try #require(state.selected != nil, "the click hit no card")
        #expect(state.selected?.id == "721337|Normal", "\(state.selected?.id ?? "")")
        #expect(model.inspectorOpen)
        #expect(await soon { state.path == page("kai sa rebel", 721337) }, "\(state.path.count) pages")
        // The next one is an ordinary double-click.
        state.path = NavigationPath()
        try await Task.sleep(for: .seconds(1))
        await host.click(100, 160, times: 2)
        #expect(await soon { state.path == page("calm rune", 722282) })
    }

    @Test func aSlowDoubleClickInTheGallery() async throws {
        let (_, state, host) = try await collection(panel: false)
        defer { host.window.close() }
        await host.click(630, 160)                              // the panel is open after it
        try #require(state.selected?.id == "721337|Normal")
        await host.secondClick(630, 160)
        #expect(state.selected?.id == "721337|Normal", "the second click selected another card")
        #expect(await soon { state.path == page("kai sa rebel", 721337) }, "\(state.path.count) pages")
        #expect(state.path.count == 1)
    }

    /// With several cards picked a double-click with Command opens nothing.
    @Test func aDoubleClickWithCommandOpensNoPage() async throws {
        let (model, state, host) = try await collection(panel: false)
        defer { host.window.close() }
        await host.click(100, 160)
        model.closePanel()
        try await Task.sleep(for: .milliseconds(500))
        await host.click(280, 160, times: 2, modifiers: .command)
        #expect(state.picks.ids.count == 2)
        #expect(model.inspectorOpen)
        try await Task.sleep(for: .milliseconds(300))
        #expect(state.path.isEmpty)
    }

    @Test func aDoubleClickInTheTableOpensTheFirstCard() async throws {
        let (model, state, host) = try await collection(.rows, panel: false)
        defer { host.window.close() }
        let y = try rowY(1, host)
        // Under the panel after the first click.
        await host.click(800, y)
        try #require(state.selected?.id == "721334|Foil", "\(state.selected?.id ?? "nothing")")
        #expect(model.inspectorOpen)
        await host.secondClick(800, y)
        #expect(await soon { state.path == page("dockside lock up", 721334) }, "\(state.path.count) pages")
        #expect(state.path.count == 1)
        state.path = NavigationPath()
        try await Task.sleep(for: .seconds(1))
        model.closePanel()
        try await Task.sleep(for: .milliseconds(500))
        // Fast, on the selected row.
        await host.click(800, y, times: 2)
        #expect(await soon { state.path == page("dockside lock up", 721334) }, "\(state.path.count) pages")
        #expect(state.path.count == 1)
    }

    /// A row of the deck's list moves to another column.
    @Test(arguments: [false, true]) func aDoubleClickInTheDeckListOpensTheFirstCard(slow: Bool) async throws {
        let (model, state, host) = try await deck(panel: false)
        defer { host.window.close() }
        host.look("deck-rows")
        // The first row found from the right: its column goes when the panel comes.
        var y: CGFloat = 190
        while state.selected == nil, y < 560 {
            await host.click(800, y)
            y += 13
        }
        let first = try #require(state.selected, "no row there")
        y -= 13
        model.closePanel()
        state.selected = nil
        try await Task.sleep(for: .milliseconds(700))
        if slow {
            await host.click(800, y)
            #expect(state.selected == first)
            #expect(model.inspectorOpen)
            await host.secondClick(800, y)
        } else {
            await host.click(800, y, times: 2)
        }
        #expect(state.selected == first)
        #expect(await soon { state.path == page(first.cardKey, first.productID ?? 0) }, "\(state.path.count) pages")
        #expect(state.path.count == 1)
    }

    // MARK: A search result

    /// The panel takes the search's room beside the deck: it stays in sight, over the deck.
    @Test func aPressOnAResultKeepsTheSearch() async throws {
        let model = try await model("riftbound", category: 89, screen: "deck:d", user: Self.user)
        let host = window(model)
        defer { host.window.close() }
        try await Task.sleep(for: .seconds(2))
        model.deckSearch.show()
        try await Task.sleep(for: .milliseconds(700))
        await host.click(290, 300)
        #expect(await soon { model.inspectorOpen }, "the click hit no card")
        try await Task.sleep(for: .milliseconds(700))
        #expect(model.deckSearch.isShown, "the search went")
        host.look("result-pressed")
        await escape(host); await escape(host)
        #expect(!model.inspectorOpen)
        #expect(host.window.frame.width == 900)
    }

    // MARK: The window's width

    @Test(arguments: ["collection", "wanted", "for-sale", "all-cards", "deck:d"]) func aSmallWindowKeepsItsWidth(screen: String) async throws {
        let model = try await model("riftbound", category: 89, screen: screen, user: Self.user)
        let host = window(model)
        defer { host.window.close() }
        try await Task.sleep(for: .seconds(1))
        model.inspectorOpen = true
        try await Task.sleep(for: .seconds(1))
        host.look("small-\(screen.prefix(4))")
        #expect(host.window.frame.size == CGSize(width: 900, height: 450))
    }

    // MARK: In this deck

    @Test func theCopiesInTheDeck() async throws {
        let (model, state, host) = try await deck(panel: true, search: true)
        defer { host.window.close() }
        func counts() -> [Int] { model.library.deck(game: "riftbound", id: "d")?.cards.filter { $0.cardKey == "dockside lock up" }.map(\.count) ?? [] }
        let result = try #require(state.search.cards?.first { $0.id == "dockside lock up" }?.selection)
        state.selected = result
        #expect(state.copies(model.library) == 3, "a result: over all sections")
        let row = CardSelection(id: "dockside lock up|sideboard", product: try #require(result.product), cardKey: "dockside lock up",
                                name: "Dockside Lock-Up", finish: nil, offersPrintings: false)
        state.selected = row
        #expect(state.copies(model.library) == 2, "a row: its section's")
        state.changeSelected(by: 1, model: model)
        #expect(counts() == [1, 3])
        // The Collection's selection is no card of this deck.
        state.selected = nil
        #expect(state.copies(model.library) == nil)
    }
}

extension SelectionHostTests.Host {
    /// The second click of a double-click whose first came with `click`, some 400 ms before.
    func secondClick(_ x: CGFloat, _ y: CGFloat) async {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            Self.post(NSEvent.mouseEvent(with: type, location: CGPoint(x: x, y: window.frame.height - y), modifierFlags: [],
                                         timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                         context: nil, eventNumber: 0, clickCount: 2, pressure: 1)!)
            try? await Task.sleep(for: .milliseconds(30))
        }
        try? await Task.sleep(for: .milliseconds(400))
    }
}
#endif

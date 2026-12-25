#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TCGCollection2

/// Opening and closing the card panel, in the real lists in a window off the screen (`HostTesting`): the clicks and
/// keys go through the app, as a person's do.
@MainActor @Suite(.serialized, .oneWindow) struct CardPanelHostTests: HostTesting {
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
        await host.wake()
        return (model, state, host)
    }

    private func deck(panel: Bool, search: Bool = false) async throws -> (model: AppModel, state: DeckScreenState, host: Host) {
        let model = try await model("riftbound", category: 89, screen: "deck:d", user: Self.user)
        model.inspectorOpen = panel
        model.deckViewMode = .list
        let state = DeckScreenState(gameID: "riftbound", deckID: "d")
        let host = Host(stack(Bindable(state).path, on: .deck("d")) { DeckView(state: state) }, model: model)
        try #require(await soon { state.join.read != nil })
        if search {
            model.deckSearch.show()
            try #require(await soon { state.search.cards?.isEmpty == false })
        }
        try await Task.sleep(for: .milliseconds(700))
        await host.wake()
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
        await host.click(100, 240)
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
        await host.click(280, 240)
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
        await host.click(100, 240)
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
        #expect(await soon { (host.window.firstResponder as? NSTextView)?.string.isEmpty == true })
        await host.tap("r", code: 15)
        #expect((host.window.firstResponder as? NSTextView)?.string == "r")
        await escape(host)
        #expect((host.window.firstResponder as? NSTextView)?.string.isEmpty == true)
        #expect(EscapeStop.all(in: host.window).count > before, "the first Escape closed the search")
        await escape(host)
        #expect(EscapeStop.all(in: host.window).count == before && model.inspectorOpen)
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
        try await Task.sleep(for: .milliseconds(500))
        #expect(!model.deckSearch.isShown, "the search came back beside the deck")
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
        await host.click(630, 240, times: 2)
        try #require(state.selected != nil, "the click hit no card")
        #expect(state.selected?.id == "721337|Normal", "\(state.selected?.id ?? "")")
        #expect(model.inspectorOpen)
        #expect(await soon { state.path == page("kai sa rebel", 721337) }, "\(state.path.count) pages")
        // The next one is an ordinary double-click.
        state.path = NavigationPath()
        try await Task.sleep(for: .seconds(1))
        await host.click(100, 240, times: 2)
        #expect(await soon { state.path == page("calm rune", 722282) })
    }

    /// The card that opened the panel is of this screen only: a deck would else take it for a result of its search.
    @Test func anotherScreenForgetsWhatOpenedThePanel() async throws {
        let (model, state, host) = try await collection(panel: false)
        defer { host.window.close() }
        await host.click(100, 240)
        try #require(state.selected != nil && model.panelOpener?.id == state.selected?.id)
        model.screen = .allCards
        #expect(model.panelOpener == nil)
        #expect(model.inspectorOpen)
    }

    @Test func aSlowDoubleClickInTheGallery() async throws {
        let (_, state, host) = try await collection(panel: false)
        defer { host.window.close() }
        await host.click(630, 240)                              // the panel is open after it
        try #require(state.selected?.id == "721337|Normal")
        await host.secondClick(630, 240)
        #expect(state.selected?.id == "721337|Normal", "the second click selected another card")
        #expect(await soon { state.path == page("kai sa rebel", 721337) }, "\(state.path.count) pages")
        #expect(state.path.count == 1)
    }

    /// A third click falls where the second was, and there the opened page has a "+" by now: nothing more happens.
    /// The panel opened by the first click, or open before it.
    @Test(arguments: CollectionViewMode.allCases, [false, true]) func aTripleClickOpensOnePage(_ mode: CollectionViewMode, panel: Bool) async throws {
        let (model, state, host) = try await collection(mode, panel: panel)
        defer { host.window.close() }
        // So wide that the "+" comes over the list, not over the panel.
        if panel { host.window.setFrame(CGRect(x: -3000, y: -3000, width: 1200, height: 600), display: true) }
        // A row or a picture under that "+", not the table's heading.
        for finish in 1...6 {
            model.library.addCopies(1, game: "riftbound", key: PrintingKey(productID: 721337, finish: "Finish \(finish)"), name: "Kai'Sa, Rebel")
        }
        try #require(await soon { state.join.entries?.count == 10 && (mode == .gallery || table(host)?.numberOfRows == 10) })
        state.path = page("kai sa rebel", 721337)
        try await Task.sleep(for: .seconds(1))
        let plus = try #require(host.frame("count-plus-Finish 3"))
        state.path = NavigationPath()
        try await Task.sleep(for: .seconds(1))
        await host.click(plus.midX, plus.midY, times: 2)
        let sum = { model.library.rows(game: "riftbound").reduce(0) { $0 + $1.count } + model.library.forSale(game: "riftbound").reduce(0) { $0 + $1.count } }
        let before = sum()
        try #require(await soon { state.path.count == 1 }, "\(state.path.count) pages, + at \(plus)")
        await host.laterClick(plus.midX, plus.midY, count: 3)
        #expect(state.path.count == 1)
        #expect(sum() == before, "the page's + took the click")
        // The next click is an ordinary one.
        await host.click(plus.midX, plus.midY)
        #expect(sum() == before + 1)
    }

    enum Cells: CaseIterable { case collection, deckList, deckGallery }

    /// What VoiceOver reads of a cell is made with the cell: it must follow the selection and the count.
    @Test(arguments: Cells.allCases) func aCellFollowsItsSelectionAndItsCount(_ cells: Cells) async throws {
        let host: Host, first: String, second: String
        if cells == .collection {
            (_, _, host) = try await collection(panel: true)
            (first, second) = ("collection-cell-721334-Normal", "collection-cell-721337-Normal")
        } else {
            let shown = try await deck(panel: true)
            if cells == .deckGallery { shown.model.deckViewMode = .gallery }
            host = shown.host
            (first, second) = ("deck-cell-dockside lock up-main", "deck-cell-kai sa rebel-main")
        }
        defer { host.window.close() }
        host.window.setFrame(CGRect(x: -3000, y: -3000, width: 1300, height: 800), display: true)
        try await Task.sleep(for: .milliseconds(700))
        func click(_ cell: String) async throws {
            let frame = try #require(host.frame(cell), "no \(cell)")
            await host.click(frame.minX + 20, frame.minY + min(frame.height / 2, 10))
        }
        #expect(host.isSelected(first) == false && host.isSelected(second) == false)
        try await click(first)
        #expect(host.isSelected(first) == true && host.isSelected(second) == false)
        try await click(second)
        #expect(host.isSelected(first) == false && host.isSelected(second) == true)
        let count = cells == .collection ? 1 : 2
        #expect(host.label(second)?.contains("×\(count)") == true, "\(host.label(second) ?? "none")")
        await host.plus()
        #expect(host.label(second)?.contains("×\(count + 1)") == true, "\(host.label(second) ?? "none")")
        #expect(host.isSelected(second) == true)
    }

    /// With Command or Shift a double-click does the same whether the panel was open or not, and opens no page.
    @Test(arguments: CollectionViewMode.allCases, [NSEvent.ModifierFlags.command, .shift])
    func aDoubleClickWithAModifier(_ mode: CollectionViewMode, _ modifiers: NSEvent.ModifierFlags) async throws {
        var ends: [String] = []
        for open in [true, false] {
            let (model, state, host) = try await collection(mode, panel: true)
            defer { host.window.close() }
            await host.click(100, mode == .rows ? try rowY(0, host) : 240)
            try #require(state.selected != nil)
            if !open { model.closePanel() }
            try await Task.sleep(for: .milliseconds(600))
            await host.click(280, mode == .rows ? try rowY(1, host) : 240, times: 2, modifiers: modifiers)
            try await Task.sleep(for: .milliseconds(400))
            #expect(state.path.isEmpty)
            #expect(model.inspectorOpen)
            let picks = state.picks.ids.map { "\($0.productID)\($0.finish)" }.sorted()
            ends.append("\(state.selected?.id ?? "nothing") \(picks)")
        }
        #expect(ends[0] == ends[1])
    }

    @Test func aControlClickInTheTableDoesNotOpenThePanel() async throws {
        let (model, state, host) = try await collection(.rows, panel: false)
        defer { host.window.close() }
        let y = try rowY(1, host)
        await host.click(100, y)
        model.closePanel()
        try await Task.sleep(for: .milliseconds(500))
        try #require(state.selected != nil)
        // The table would open its menu, which waits for a person: the press is only shown to the watchers.
        let event = NSEvent.mouseEvent(with: .leftMouseDown, location: CGPoint(x: 100, y: host.window.frame.height - y), modifierFlags: .control,
                                       timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: host.window.windowNumber,
                                       context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        let stop = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { $0.modifierFlags.contains(.control) ? nil : $0 }
        defer { stop.map(NSEvent.removeMonitor) }
        Host.post(event)
        try await Task.sleep(for: .milliseconds(300))
        #expect(!model.inspectorOpen)
    }

    // MARK: The pressed card stays in sight

    private static func manyRows(_ key: String) -> String {
        let rows = (0..<60).map { #"{"productID":\#(9_000_000 + $0),"finish":"Normal","count":2,"condition":"","name":"Card \#(100 + $0)"}"# }.joined(separator: ",")
        return #"{"version":1,"collection":[\#(rows)],"\#(key)":[\#(key == "collection" ? "" : rows)]}"#
    }

    private func scrollView(_ host: Host) -> NSScrollView? {
        func all(in view: NSView) -> [NSScrollView] { ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap { all(in: $0) } }
        return host.window.contentView.flatMap { all(in: $0).max { ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0) } }
    }

    /// Asked of the accessibility tree: a picture of the Collection is white now and then (its white glass button).
    private func expectInSight(_ selected: CardSelection?, _ cell: String, _ host: Host) throws {
        host.look(cell)
        let selected = try #require(selected)
        let frame = try #require(host.frame("\(cell)-\(selected.id.replacingOccurrences(of: "|", with: "-"))"), "no cell of \(selected.id)")
        #expect(min(frame.maxY, host.window.frame.height) - max(frame.minY, 52) > 150, "\(cell): \(frame)")
    }

    /// A press in the last row in sight; the grid has fewer columns afterwards, so the card's row is further down.
    @Test(arguments: [Screen.collection, .forSale]) func aPressInTheLastRowKeepsItsCardInSight(_ screen: Screen) async throws {
        let user = Self.manyRows("forSale")
        let model = try await model("riftbound", category: 89, screen: screen == .collection ? "collection" : "for-sale", user: user)
        model.collectionViewMode = .gallery
        let collection = CollectionScreenState(gameID: "riftbound"), sale = ForSaleScreenState(gameID: "riftbound")
        let host = screen == .collection
            ? Host(stack(Bindable(collection).path, on: screen) { CollectionView(state: collection) }, model: model)
            : Host(stack(Bindable(sale).path, on: screen) { ForSaleView(state: sale) }, model: model)
        defer { host.window.close() }
        try await Task.sleep(for: .seconds(2))
        await host.wake()
        await host.click(600, 520)
        try #require((collection.selected ?? sale.selected) != nil, "the click hit no card")
        #expect(model.inspectorOpen)
        try await Task.sleep(for: .seconds(1))
        try expectInSight(collection.selected ?? sale.selected, screen == .collection ? "collection-cell" : "for-sale-cell", host)
    }

    /// Far down a set's page.
    @Test func aPressFarDownASetsPageKeepsItsCardInSight() async throws {
        var json = try #require(try JSONSerialization.jsonObject(with: fixture("products-89.json")) as? [String: Any])
        let first = try #require((json["results"] as? [[String: Any]])?.last)
        json["results"] = (0..<300).map { index in
            first.merging(["productId": 800_000 + index, "name": "Card \(1000 + index)", "cleanName": "Card \(1000 + index)"]) { $1 }
        }
        let model = try await model("riftbound", category: 89, screen: "sets", user: #"{"version":1,"collection":[]}"#,
                                    products: try JSONSerialization.data(withJSONObject: json))
        await model.waitForSetIndexes()
        let sets = SetsScreenState(gameID: "riftbound")
        let host = Host(stack(Bindable(sets).path, on: .sets) { SetsView(state: sets) }, model: model)
        defer { host.window.close() }
        #expect(await soon { sets.rows?.isEmpty == false })
        let set = try #require(sets.rows?.max { $0.numbers.total < $1.numbers.total })
        sets.path.append(SetPageTarget(groupID: set.id))
        let page = sets.page(set.id)
        #expect(await soon { (page.products?.count ?? 0) >= 300 })
        try await Task.sleep(for: .seconds(1))
        let scroll = try #require(scrollView(host))
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 7000))
        scroll.reflectScrolledClipView(scroll.contentView)
        try await Task.sleep(for: .seconds(1))
        var y: CGFloat = 480
        while page.selected == nil, y > 200 {
            await host.click(600, y)
            y -= 40
        }
        try #require(page.selected != nil, "the clicks hit no card")
        #expect(model.inspectorOpen)
        try await Task.sleep(for: .seconds(1))
        try expectInSight(page.selected, "set-cell", host)
    }

    /// Nothing scrolls for a card that is still in sight, nor in the table, whose rows do not move.
    @Test(arguments: CollectionViewMode.allCases) func aCardInSightScrollsNothing(_ mode: CollectionViewMode) async throws {
        let model = try await model("riftbound", category: 89, screen: "collection", user: Self.manyRows("forSale"))
        model.collectionViewMode = mode
        let state = CollectionScreenState(gameID: "riftbound")
        let host = Host(stack(Bindable(state).path, on: .collection) { CollectionView(state: state) }, model: model)
        defer { host.window.close() }
        try await Task.sleep(for: .seconds(2))
        await host.wake()
        let before = try #require(scrollView(host)).contentView.bounds.origin.y
        await host.click(100, mode == .rows ? 540 : 240)
        try #require(state.selected != nil && model.inspectorOpen)
        try await Task.sleep(for: .seconds(1))
        #expect(scrollView(host)?.contentView.bounds.origin.y == before)
    }

    // MARK: A low window

    /// At 450 pt the name, the price and two rows stand under the picture.
    @Test func theFirstRowsAreSeenInALowWindow() async throws {
        let model = try await model("riftbound", category: 89, screen: "deck:d", user: Self.user)
        model.inspectorOpen = true
        let state = DeckScreenState(gameID: "riftbound", deckID: "d")
        let host = Host(stack(Bindable(state).path, on: .deck("d")) { DeckView(state: state) }, model: model, height: 450)
        defer { host.window.close() }
        #expect(await soon { state.join.read != nil })
        state.selected = CardSelection(id: "kai sa rebel|main", product: try #require(try await model.reader.product(721337)), cardKey: "kai sa rebel",
                                       name: "Kai'Sa, Rebel", finish: nil, offersPrintings: false)
        try await Task.sleep(for: .seconds(1))
        host.look("low-window")
        // The second row's +: one more copy owned. (A name of two lines moves it 20 pt down, a mouse's scroll bar 17 pt to the left.)
        let plus = try #require(host.frame("count-plus-Normal"))
        #expect(plus.maxY < 430 && plus.maxX > 850)
        await host.click(plus.midX, plus.midY)
        #expect(model.library.count(game: "riftbound", key: PrintingKey(productID: 721337, finish: "Normal")) == 2, "the second row is out of sight")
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
        await escape(host)
        #expect(!model.deckSearch.isShown && model.inspectorOpen)
        await escape(host)
        try await Task.sleep(for: .milliseconds(500))
        #expect(!model.deckSearch.isShown, "the search came back")
        #expect(!model.inspectorOpen)
        #expect(host.window.frame.width == 900)
    }

    // MARK: The panel's redraws

    /// While a window opens the panel is not drawn again for each pass of the layout: each drawing changed the window's bar, which
    /// asked for the next pass, and on a busy Mac AppKit threw ("more Update Constraints in Window passes than there are views").
    @Test func aLayoutDoesNotDrawThePanelAgain() async throws {
        let model = try await model("riftbound", category: 89, screen: "collection", user: Self.user)
        var reads = 0
        let selected = Binding<CardSelection?> { reads += 1; return nil } set: { _ in }
        let host = Host(stack(.constant(NavigationPath()), on: .collection) {
            Color.clear.collectionChrome(CollectionScreenState(gameID: "riftbound"), phase: .list, all: [], shown: [])
                .cardInspector(selected)
                .environment(\.reachesWindowTop, true)
        }, model: model)
        defer { host.window.close() }
        try await Task.sleep(for: .seconds(1))
        #expect(reads < 8, "\(reads) drawings")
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

    /// Taken to 0 and brought back, a row has the printing it was given; one that had none is not pinned to what it showed.
    @Test(arguments: [721334, nil]) func aRowComesBackWithItsPrinting(_ printing: Int?) async throws {
        let (model, state, host) = try await deck(panel: true)
        defer { host.window.close() }
        func line() -> DeckCard? { model.library.deck(game: "riftbound", id: "d")?.cards.first { $0.id == "dockside lock up|main" } }
        let key = try #require(line()).key
        if let printing { model.library.setDeckPrinting(printing, game: "riftbound", deck: "d", key: key) }
        let product = try #require(try await model.reader.product(721334))
        let card = try #require(line())
        state.selected = DeckLine(card: card, shown: product, kind: nil, isBasic: false, owned: 0, missing: 0, price: nil).selection
        state.changeSelected(by: -1, model: model)
        #expect(line() == nil)
        state.changeSelected(by: 1, model: model)
        #expect(line()?.count == 1)
        #expect(line()?.productID == printing)
    }
}

extension Host {
    /// The second click of a double-click whose first came with `click`, some 400 ms before.
    func secondClick(_ x: CGFloat, _ y: CGFloat) async { await laterClick(x, y, count: 2) }

    func isSelected(_ identifier: String) -> Bool? { accessible(identifier)?.value(forKey: "isAccessibilitySelected") as? Bool }
    func label(_ identifier: String) -> String? { accessible(identifier)?.value(forKey: "accessibilityLabel") as? String }

    func laterClick(_ x: CGFloat, _ y: CGFloat, count: Int) async {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            Self.post(NSEvent.mouseEvent(with: type, location: CGPoint(x: x, y: window.frame.height - y), modifierFlags: [],
                                         timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                         context: nil, eventNumber: 0, clickCount: count, pressure: 1)!)
            try? await Task.sleep(for: .milliseconds(30))
        }
        try? await Task.sleep(for: .milliseconds(400))
    }
}
#endif

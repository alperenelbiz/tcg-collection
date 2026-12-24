#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TCGCollection2

/// The Mac's deck workspace in its real views, off the screen, with the events of `SelectionHostTests` (one suite: two
/// windows that both want the keys would take them from each other).
extension SelectionHostTests {
    private static let dockside = "dockside lock up", kaisa = "kai sa rebel"

    /// Kai'Sa ×2, one owned.
    private static let deck = """
        {"version":1,"collection":[{"productID":721337,"finish":"Normal","count":1,"condition":"","name":"Kai'Sa, Rebel"}],
         "decks":[{"id":"d","name":"Wind","format":"standard","active":false,"cards":
          [{"cardKey":"\(kaisa)","name":"Kai'Sa, Rebel","section":"main","count":2}]}]}
        """

    private func cards(_ model: AppModel) -> [String] {
        (model.library.deck(game: "riftbound", id: "d")?.cards ?? []).map { "\($0.cardKey)|\($0.section)|\($0.count)" }
    }

    private struct Page {
        let model: AppModel, state: DeckScreenState, host: Host
    }

    /// The deck alone in a 900 pt window, its search beside it, the field with the keys.
    private func page() async throws -> Page {
        let model = try await model("riftbound", category: 89, screen: "deck:d", user: Self.deck)
        let state = DeckScreenState(gameID: "riftbound", deckID: "d")
        let host = Host(stack(Bindable(state).path, on: .deck("d")) { DeckView(state: state) }, model: model)
        #expect(await soon { state.search.cards?.isEmpty == false && state.join.read != nil })
        model.deckSearch.show()
        #expect(await soon { host.window.firstResponder is NSTextView }, "the field has not the keys")
        return Page(model: model, state: state, host: host)
    }

    private func type(_ text: String, _ host: Host) async {
        for character in text { await host.tap(String(character), code: character == "\r" ? 36 : 0) }
    }

    /// A deck by the keyboard alone: a name, Enter, the next name.
    @Test func enterAddsTheFirstResultAndTheFieldKeepsTheKeys() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        await type("dock", page.host)
        #expect(await soon { page.state.search.searched?.text == "dock" })
        await type("\r", page.host)
        #expect(cards(page.model) == ["\(Self.kaisa)|main|2", "\(Self.dockside)|main|1"])
        #expect(page.state.search.text.isEmpty)
        await type("calm", page.host)
        #expect(page.state.search.text == "calm", "the field lost the keys: \(String(describing: page.host.window.firstResponder))")
        #expect(await soon { page.state.search.searched?.text == "calm" })
        await type("\r\r\r", page.host)
        #expect(cards(page.model).last == "calm rune|runes|1", "a blank text added a card: \(cards(page.model))")
        // Each add is a step of its own.
        page.model.undo()
        #expect(cards(page.model) == ["\(Self.kaisa)|main|2", "\(Self.dockside)|main|1"])
    }

    /// Enter before the list has caught up: the list shows every card, Calm Rune first.
    @Test func enterNeverAddsAStaleResult() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        await type("dock\rkai\r", page.host)
        #expect(await soon { cards(page.model).count == 2 && cards(page.model).first == "\(Self.kaisa)|main|3" }, "\(cards(page.model))")
        #expect(cards(page.model) == ["\(Self.kaisa)|main|3", "\(Self.dockside)|main|1"])
        #expect(page.state.search.text.isEmpty)
        // Nothing found: said, and the text is there again.
        await type("zzz\r", page.host)
        #expect(await soon { page.state.entry.note == "No card matches \"zzz\"." && page.state.search.text == "zzz" })
        #expect(cards(page.model) == ["\(Self.kaisa)|main|3", "\(Self.dockside)|main|1"])
    }

    /// The picture selects, the `+` on it adds, and neither takes the field's text; with a selected card the keys stay in
    /// the field after a click on `+`.
    @Test func theCrossOnAPictureAddsAndTheFieldKeepsTheKeys() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        await type("dock", page.host)
        #expect(await soon { page.state.search.cards?.map(\.id) == [Self.dockside] })
        page.state.selected = page.state.search.cards.map { CardSelection(id: $0[0].id, product: $0[0].cover, cardKey: $0[0].id,
                                                                          name: $0[0].name, finish: nil, offersPrintings: true) }
        try await Task.sleep(for: .milliseconds(500))
        page.host.look("one-result")
        await page.host.click(115, 300)
        #expect(cards(page.model).last == "\(Self.dockside)|main|1")
        await type("s", page.host)
        #expect(page.state.search.text == "docks", "the click took the keys")
    }

    /// The keys on a selected row are the deck's; a press on a result moves the one selection there.
    @Test func plusAndMinusChangeTheSelectedRow() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        page.host.look("both-panes")
        await page.host.click(560, 406)
        try #require(page.state.selected?.id == "\(Self.kaisa)|main", "the click hit no row")
        await page.host.plus()
        #expect(cards(page.model) == ["\(Self.kaisa)|main|3"])
        await page.host.minus()
        await page.host.minus()
        #expect(cards(page.model) == ["\(Self.kaisa)|main|1"])
        #expect(page.model.library.count(game: "riftbound", key: PrintingKey(productID: 721337, finish: "Normal")) == 1)
        // By name: Calm Rune, Dockside Lock-Up, Kai'Sa.
        await page.host.click(200, 200)
        #expect(page.state.selected?.id == Self.dockside)
        #expect(cards(page.model) == ["\(Self.kaisa)|main|1"], "a press on the picture added the card")
        await page.host.plus()
        #expect(cards(page.model) == ["\(Self.kaisa)|main|1", "\(Self.dockside)|main|1"])
    }

    /// The 900 pt window keeps its width in every state of the page, also beside the card panel.
    @Test(arguments: [false, true]) func theWindowKeepsItsWidth(panel: Bool) async throws {
        let model = try await model("riftbound", category: 89, screen: "deck:d", user: Self.deck)
        model.inspectorOpen = panel
        let host = window(model)
        defer { host.window.close() }
        try await Task.sleep(for: .seconds(2))
        #expect(host.window.frame.width == 900)
        #expect(model.deckSearch.hasRoom == !panel)
        #expect(model.deckSearch.isShown == !panel)
        #expect(host.window.firstResponder === sidebar(host), "at launch the keys are the sidebar's")
        model.deckSearch.toggle()
        try await Task.sleep(for: .seconds(1))
        #expect(host.window.frame.width == 900)
        #expect(model.deckSearch.isShown == panel)
        model.deckViewMode = .gallery
        try await Task.sleep(for: .seconds(1))
        #expect(host.window.frame.width == 900)
    }

    /// Beside the card panel: the search opens over the deck with the keys in its field, and Escape brings the deck back.
    /// Command-F does the first two where the search shows already.
    @Test func theSearchOverTheDeck() async throws {
        let model = try await model("riftbound", category: 89, screen: "deck:d", user: Self.deck)
        model.inspectorOpen = true
        let host = window(model)
        defer { host.window.close() }
        try await Task.sleep(for: .seconds(2))
        model.deckSearch.toggle()
        #expect(await soon { host.window.firstResponder is NSTextView }, "the field has not the keys")
        try await Task.sleep(for: .milliseconds(500))
        host.look("over-the-deck")
        await type("calm\r", host)
        #expect(await soon { cards(model).last == "calm rune|runes|1" }, "\(cards(model))")
        await host.tap("\u{1B}", code: 53)
        #expect(await soon { !model.deckSearch.isShown }, "Escape did not close it")
        #expect(model.deckSearch.isOpen, "closed over the deck, it is not wanted beside it any more")
        try await Task.sleep(for: .milliseconds(500))
        host.look("deck-alone")
    }

    @Test func commandFGivesTheFieldTheKeys() async throws {
        let model = try await model("riftbound", category: 89, screen: "deck:d", user: Self.deck)
        let host = window(model)
        defer { host.window.close() }
        try await Task.sleep(for: .seconds(2))
        #expect(!(host.window.firstResponder is NSTextView))
        await host.tap("f", code: 3, .command)
        #expect(await soon { host.window.firstResponder is NSTextView })
        model.deckSearch.toggle()
        try await Task.sleep(for: .seconds(1))
        host.look("search-hidden")
    }

    /// The divider follows the pointer, stops at the panes' least widths, and its place is kept.
    @Test func theDividerIsDragged() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        // 900 pt of page: the search has 414.
        await page.host.drag(from: CGPoint(x: 414, y: 400), to: CGPoint(x: 500, y: 400))
        #expect(abs((page.model.deckSearch.width ?? 0) - 500) <= 2, "\(String(describing: page.model.deckSearch.width))")
        page.host.look("divider-500")
        print("divider: \(String(describing: page.model.deckSearch.width)) \(page.model.deckSearch.hasRoom)")
        await page.host.drag(from: CGPoint(x: 500, y: 400), to: CGPoint(x: 880, y: 400))
        #expect(page.model.deckSearch.width == 900 - DeckLayout.dividerWidth - DeckLayout.deckMinWidth)
        #expect(page.model.defaults.double(forKey: DeckSearchSetting.widthKey) == 599)
        #expect(page.host.window.frame.width == 900)
    }

    /// The summary looks at a part of the deck, in the rows and in the gallery; adding goes on meanwhile.
    @Test func theSummaryFadesTheOtherCards() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        await type("dock\r", page.host)
        #expect(await soon { cards(page.model).count == 2 })
        page.state.focus = .type("Units")
        try await Task.sleep(for: .milliseconds(600))
        page.host.look("focus-units")
        page.model.deckViewMode = .gallery
        try await Task.sleep(for: .milliseconds(600))
        page.host.look("focus-units-gallery")
        await type("calm\r", page.host)
        #expect(await soon { cards(page.model).count == 3 })
        #expect(page.state.focus == .type("Units"))
    }

    /// A card's page opened from the search over the deck: Back is the search again. Another deck does not open behind it.
    @Test func theSearchOverTheDeckComesBackAfterACardsPage() async throws {
        let model = try await model("riftbound", category: 89, screen: "deck:d", user: Self.deck.replacingOccurrences(of: "]}]}", with: """
            ]},{"id":"e","name":"Other","format":"standard","active":false,"cards":[]}]}
            """))
        model.inspectorOpen = true
        let host = window(model)
        defer { host.window.close() }
        try await Task.sleep(for: .seconds(2))
        model.deckSearch.toggle()
        try await Task.sleep(for: .seconds(1))
        // The first result, right of the 230 pt sidebar, under the summary's header.
        await host.click(290, 330, times: 2)
        try await Task.sleep(for: .seconds(1))
        host.look("a-page-from-the-search")
        #expect(model.deckSearch.isOver, "the page closed the search")
        #expect(host.window.title == "Calm Rune", "no card's page: \(host.window.title)")
        model.screen = .deck("e")
        try await Task.sleep(for: .seconds(1))
        #expect(!model.deckSearch.isOver)
        host.look("another-deck")
    }

    @Test func probe() async throws {
        let model = try await model("riftbound", category: 89, screen: "deck:d", user: Self.deck)
        final class Box { var log: [String] = [] }
        let box = Box()
        let host = Host(Color.red.gesture(DragGesture(minimumDistance: 1).onChanged { box.log.append("\($0.location.x)") }.onEnded { _ in box.log.append("end") }), model: model)
        try await Task.sleep(for: .milliseconds(500))
        await host.drag(from: CGPoint(x: 414, y: 400), to: CGPoint(x: 500, y: 400))
        print("PROBE plain drag \(box.log)")
        host.window.close()
        for typing in [false, true] {
            let state = DeckScreenState(gameID: "riftbound", deckID: "d")
            let host = Host(stack(Bindable(state).path, on: .deck("d")) { DeckView(state: state) }, model: model)
            #expect(await soon { state.search.cards?.isEmpty == false && state.join.read != nil })
            if typing { model.deckSearch.show() }
            try await Task.sleep(for: .milliseconds(700))
            await host.click(80, 200, times: 2)
            try await Task.sleep(for: .milliseconds(700))
            print("PROBE typing \(typing): selected \(state.selected?.id ?? "-") path \(state.path.count)")
            host.window.close()
        }
        for panel in [false, true] {
            model.inspectorOpen = panel
            let host = window(model)
            try await Task.sleep(for: .seconds(2))
            await host.click(290, 330, times: 2)
            try await Task.sleep(for: .seconds(1))
            print("PROBE window panel \(panel) root \(model.showsRoot(.deck("d")))")
            host.look("probe-\(panel)")
            host.window.close()
        }
    }
}

extension SelectionHostTests.Host {
    /// One key without the wait of `press`: a fast typist.
    func tap(_ characters: String, code: UInt16, _ modifiers: NSEvent.ModifierFlags = []) async {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            let event = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: modifiers, timestamp: ProcessInfo.processInfo.systemUptime,
                                         windowNumber: window.windowNumber, context: nil, characters: characters,
                                         charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!
            Self.post(event)
        }
        try? await Task.sleep(for: .milliseconds(40))
    }

    func drag(from start: CGPoint, to end: CGPoint) async {
        func post(_ type: NSEvent.EventType, _ point: CGPoint) async {
            let event = NSEvent.mouseEvent(with: type, location: CGPoint(x: point.x, y: window.frame.height - point.y), modifierFlags: [],
                                           timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                           context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
            Self.post(event)
            try? await Task.sleep(for: .milliseconds(30))
        }
        await post(.leftMouseDown, start)
        for step in 1...8 {
            await post(.leftMouseDragged, CGPoint(x: start.x + (end.x - start.x) * CGFloat(step) / 8, y: start.y))
        }
        await post(.leftMouseUp, end)
        try? await Task.sleep(for: .milliseconds(300))
    }

    /// With TEST_RUNNER_TCG_LOOK_DIR=<dir>: a picture of the window, to find where to click.
    func look(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["TCG_LOOK_DIR"], let view = window.contentView?.superview,
              let picture = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: picture)
        try? picture.representation(using: .png, properties: [:])?.write(to: URL(filePath: dir).appending(path: "\(name).png"))
    }
}
#endif

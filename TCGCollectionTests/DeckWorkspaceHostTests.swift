#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TCGCollection2

/// The Mac's deck workspace in its real views, off the screen (`HostTesting`).
@MainActor @Suite(.serialized, .oneWindow) struct DeckWorkspaceHostTests: HostTesting {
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
        #expect(await soon { state.join.read != nil })
        model.deckSearch.show()
        #expect(await soon { state.search.cards?.isEmpty == false })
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
        await page.host.click(115, 372)
        #expect(cards(page.model).last == "\(Self.dockside)|main|1")
        await type("s", page.host)
        #expect(page.state.search.text == "docks", "the click took the keys")
    }

    /// The keys on a selected row are the deck's; a press on a result moves the one selection there.
    @Test func plusAndMinusChangeTheSelectedRow() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        page.host.look("both-panes")
        await page.host.click(560, 258)
        try #require(page.state.selected?.id == "\(Self.kaisa)|main", "the click hit no row")
        await page.host.plus()
        #expect(cards(page.model) == ["\(Self.kaisa)|main|3"])
        await page.host.minus()
        await page.host.minus()
        #expect(cards(page.model) == ["\(Self.kaisa)|main|1"])
        #expect(page.model.library.count(game: "riftbound", key: PrintingKey(productID: 721337, finish: "Normal")) == 1)
        // By name: Calm Rune, Dockside Lock-Up, Kai'Sa.
        let picture = try #require(page.host.frame("card-cell-\(Self.dockside)"))
        await page.host.click(picture.midX, picture.minY + picture.height / 3)
        #expect(page.state.selected?.id == Self.dockside)
        #expect(cards(page.model) == ["\(Self.kaisa)|main|1"], "a press on the picture added the card")
        await page.host.plus()
        #expect(cards(page.model) == ["\(Self.kaisa)|main|1", "\(Self.dockside)|main|1"])
    }

    /// A press on a row's number types it: Return takes it as one step of Undo and opens no page, Escape and a text that is no
    /// number leave it, and the open card panel stays.
    @Test func aRowsNumberCanBeTyped() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        let host = page.host, value = "deck-cell-value-\(Self.kaisa)-main"
        await host.wake()
        func press() async throws {
            let number = try #require(host.frame(value))
            await host.point(number.midX, number.midY)
            await host.pressText(number.midX, number.midY)
            #expect(await soon { host.accessible(value + "-field") != nil }, "the number has no field")
            try await Task.sleep(for: .milliseconds(300))
        }
        try await press()
        host.look("typed-count")
        await type("12\r", host)
        #expect(cards(page.model) == ["\(Self.kaisa)|main|12"])
        #expect(page.state.path.isEmpty, "Return opened the card's page")
        page.model.undo()
        #expect(cards(page.model) == ["\(Self.kaisa)|main|2"])
        page.model.inspectorOpen = true
        try await Task.sleep(for: .milliseconds(600))
        try await press()
        await type("7", host)
        await host.press("\u{1b}", code: 53)
        #expect(cards(page.model) == ["\(Self.kaisa)|main|2"], "Escape took the number")
        #expect(page.model.inspectorOpen, "Escape closed the panel")
        try await press()
        await type("x\r", host)
        #expect(cards(page.model) == ["\(Self.kaisa)|main|2"])
    }

    /// The header says whether the deck is active, and its switch changes it.
    @Test func theHeaderSetsTheDeckActive() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        func active() -> Bool? { page.model.library.deck(game: "riftbound", id: "d")?.active }
        let before = try #require(active()), toggle = try #require(page.host.frame("deck-header-active"))
        page.host.look("header-active")
        await page.host.click(toggle.maxX - 10, toggle.midY)
        #expect(await soon { active() == !before })
        page.host.look("header-active-changed")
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
        #expect(!model.deckSearch.isShown)
        #expect(host.window.firstResponder === sidebar(host), "at launch the keys are the sidebar's")
        model.deckSearch.toggle()
        try await Task.sleep(for: .seconds(1))
        #expect(host.window.frame.width == 900)
        #expect(model.deckSearch.isShown && model.deckSearch.isOver == panel)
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
        #expect(!model.deckSearch.isOpen, "closed over the deck, it would come back beside it")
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

    /// The panes follow the divider's place, and stop at their least widths. (The drag itself is a UI test's: a drag gesture
    /// sees no events sent to a window off the screen.)
    @Test func thePanesFollowTheDivider() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        page.model.deckSearch.setWidth(500)
        try await Task.sleep(for: .milliseconds(500))
        page.host.look("divider-500")
        page.model.deckSearch.setWidth(5000)
        try await Task.sleep(for: .milliseconds(500))
        page.host.look("divider-5000")
        #expect(page.host.window.frame.width == 900)
        // The deck still has its row where its least width puts it.
        await page.host.click(700, 258)
        #expect(page.state.selected?.id == "\(Self.kaisa)|main")
    }

    /// The summary looks at a part of the deck, in the rows and in the gallery; adding goes on meanwhile.
    @Test func theSummaryFadesTheOtherCards() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        await type("dock\r", page.host)
        #expect(await soon { cards(page.model).count == 2 })
        page.state.focus = .missing
        try await Task.sleep(for: .milliseconds(600))
        page.host.look("focus-missing")
        page.model.deckViewMode = .gallery
        try await Task.sleep(for: .milliseconds(600))
        page.host.look("focus-missing-gallery")
        await type("calm\r", page.host)
        #expect(await soon { cards(page.model).count == 3 })
        #expect(page.state.focus == .missing)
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

    /// The middle of the header's facts and of the tools' line in `page`'s window, whose title bar is above the header.
    private static let factsY: CGFloat = 100, toolsY: CGFloat = 150

    /// "1 missing" in the header, by its colour.
    private func missing(_ host: Host) throws -> CGRect {
        try #require(host.ink(CGRect(x: 0, y: 32, width: host.window.frame.width, height: 92), NSColor(Theme.riskText)), "no missing copies in the header")
    }

    /// In a narrow page every fact and every tool is inside it, beside the search and without it.
    @Test(arguments: [false, true]) func theHeaderAndTheToolsFitANarrowPage(search: Bool) async throws {
        let page = try await page()
        defer { page.host.window.close() }
        let host = page.host, model = page.model
        try model.prices.replace("riftbound", with: GamePrices(day: "2026-12-01", finishes: ["Normal"], rows: [
            721337: [0: Price(market: 1250, low: nil, mid: nil, high: nil)],
        ]), paths: model.paths)
        try await Task.sleep(for: .milliseconds(500))
        let whole = try missing(host), facts = try #require(host.frame("deck-summary"))
        if !search { model.deckSearch.hide() }
        host.window.setFrame(CGRect(x: -3000, y: -3000, width: 660, height: 450), display: true)
        try await Task.sleep(for: .seconds(1))
        host.look(search ? "narrow-search" : "narrow")
        #expect(abs(host.window.frame.width - 660) < 1, "the page made the window grow")
        #expect(model.deckSearch.isShown == search)
        let fact = try missing(host)
        #expect(abs(fact.width - whole.width) < 1 && fact.maxX < 660 - 20, "\(fact), whole \(whole)")
        // The format, the count and the price, as wide as in the wide page, left of the missing ones or above them.
        let narrow = try #require(host.frame("deck-summary"))
        #expect(abs(narrow.width - facts.width) <= 24, "\(narrow), whole \(facts)")
        #expect(narrow.minX >= 0 && narrow.maxX <= 660 - 24)
        let summary = try #require(host.accessible("deck-summary"))
        let label = try #require(summary.value(forKey: "accessibilityLabel") as? String)
        #expect(label.contains("2 cards") && label.contains("$2,500.00"), "\(label)")
        // The format is the first of them, the price the last.
        let start = CGRect(x: narrow.minX, y: narrow.minY, width: 24, height: narrow.height)
        #expect(host.ink(start, NSColor(Theme.muted)) != nil, "no format")
        let end = CGRect(x: narrow.maxX - 24, y: narrow.minY, width: 24, height: narrow.height)
        #expect(host.ink(end, NSColor(Theme.text)) != nil, "no price")
        // "…", then the panel's button at the right margin.
        #expect(host.ink(CGRect(x: 660 - 24 - 58, y: Self.toolsY - 13, width: 26, height: 26)) != nil, "no \"…\"")
        #expect(!model.inspectorOpen)
        await host.click(660 - 24 - 13, Self.toolsY)
        #expect(model.inspectorOpen)
    }

    /// "1 missing" fades the other cards, a second press ends it, and so does the last missing copy.
    @Test func aPressOnMissingLooksAtTheMissingCards() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        let place = try missing(page.host)
        func press() async { await page.host.click(place.midX, place.midY) }
        await press()
        #expect(page.state.focus == .missing)
        await press()
        #expect(page.state.focus == nil)
        await press()
        #expect(page.state.focus == .missing)
        page.model.library.setCount(2, game: "riftbound", key: PrintingKey(productID: 721337, finish: "Normal"), name: "Kai'Sa, Rebel")
        #expect(await soon { page.state.focus == nil }, "the next missing card would find the page faded")
    }

    // MARK: The list

    /// A unit and a gear of the main section, and a rune. Kai'Sa and the gear are a copy short.
    private static let threeHeadings = """
        {"version":1,"collection":[{"productID":721337,"finish":"Normal","count":1,"condition":"","name":"Kai'Sa, Rebel"}],
         "decks":[{"id":"d","name":"Wind","format":"standard","active":false,"cards":
          [{"cardKey":"\(kaisa)","name":"Kai'Sa, Rebel","section":"main","count":2},
           {"cardKey":"\(dockside)","name":"Dockside Lock-Up","section":"main","count":1},
           {"cardKey":"calm rune","name":"Calm Rune","section":"runes","count":12}]}]}
        """

    /// The deck's list alone, 540 pt wide: one column of three headings with a card each.
    private func list() async throws -> Page {
        let model = try await model("riftbound", category: 89, screen: "deck:d", user: Self.threeHeadings)
        model.deckSearch.hide()
        let state = DeckScreenState(gameID: "riftbound", deckID: "d")
        let host = Host(stack(Bindable(state).path, on: .deck("d")) { DeckView(state: state) }, model: model)
        #expect(await soon { state.join.read != nil })
        host.window.setFrame(CGRect(x: -3000, y: -3000, width: 540, height: 600), display: true)
        try await Task.sleep(for: .milliseconds(600))
        return Page(model: model, state: state, host: host)
    }

    /// The middle of the list's headings and rows while nothing is folded: the header, the tools and two lines of warnings are
    /// above them.
    private static let listTop: CGFloat = 220
    private static func headingY(_ index: CGFloat) -> CGFloat {
        listTop + index * (Theme.deckHeadingHeight + Theme.deckRowHeight + Theme.deckHeadingGap) + Theme.deckHeadingHeight / 2
    }
    private static func rowY(_ index: CGFloat) -> CGFloat { headingY(index) + (Theme.deckHeadingHeight + Theme.deckRowHeight) / 2 }

    @Test func aPressOnAHeadingFoldsIt() async throws {
        let page = try await list()
        defer { page.host.window.close() }
        page.host.look("list")
        await page.host.click(100, Self.headingY(1))
        #expect(page.state.folded == ["main|Gear"])
        // The rune's row has moved up by the gear's.
        await page.host.click(100, Self.rowY(2) - Theme.deckRowHeight)
        #expect(page.state.selected?.id == "calm rune|runes", "\(page.state.selected?.id ?? "nothing")")
        page.host.look("list-folded")
        await page.host.click(100, Self.headingY(1))
        #expect(page.state.folded.isEmpty)
        await page.host.click(100, Self.rowY(1))
        #expect(page.state.selected?.id == "\(Self.dockside)|main")
    }

    @Test func theArrowsSkipAFoldedHeading() async throws {
        let page = try await list()
        defer { page.host.window.close() }
        await page.host.click(100, Self.rowY(0))
        try #require(page.state.selected?.id == "\(Self.kaisa)|main", "the click hit no row")
        page.state.folded = ["main|Gear"]
        try await Task.sleep(for: .milliseconds(300))
        await page.host.down()
        #expect(page.state.selected?.id == "calm rune|runes")
        await page.host.press(String(UnicodeScalar(NSUpArrowFunctionKey)!), code: 126)
        #expect(page.state.selected?.id == "\(Self.kaisa)|main")
    }

    /// In a wide page the units and the gear stand in the first column, the runes in the second.
    @Test func leftAndRightGoAcrossTheColumns() async throws {
        let page = try await list()
        defer { page.host.window.close() }
        page.host.window.setFrame(CGRect(x: -3000, y: -3000, width: 900, height: 600), display: true)
        try await Task.sleep(for: .milliseconds(600))
        page.host.look("list-columns")
        await page.host.click(100, Self.rowY(0) - 20)
        try #require(page.state.selected?.id == "\(Self.kaisa)|main", "the click hit \(page.state.selected?.id ?? "nothing")")
        page.model.closePanel()
        try await Task.sleep(for: .milliseconds(600))
        await page.host.right()
        #expect(page.state.selected?.id == "calm rune|runes")
        await page.host.right()
        #expect(page.state.selected?.id == "calm rune|runes")
        await page.host.left()
        #expect(page.state.selected?.id == "\(Self.kaisa)|main")
        await page.host.down()
        #expect(page.state.selected?.id == "\(Self.dockside)|main")
    }

    /// Folded away, the selected card stays selected, and the arrows go on from its heading.
    @Test func foldingKeepsTheSelection() async throws {
        let page = try await list()
        defer { page.host.window.close() }
        for (code, key, next) in [(UInt16(125), NSDownArrowFunctionKey, "calm rune|runes"), (126, NSUpArrowFunctionKey, "\(Self.kaisa)|main")] {
            page.state.folded = []
            try await Task.sleep(for: .milliseconds(300))
            await page.host.click(100, Self.rowY(1))
            await page.host.click(100, Self.headingY(1))
            #expect(page.state.folded == ["main|Gear"])
            #expect(page.state.selected?.id == "\(Self.dockside)|main")
            await page.host.press(String(UnicodeScalar(key)!), code: code)
            #expect(page.state.selected?.id == next)
        }
    }

    /// A folded heading does not hide what was asked for.
    @Test func missingAndAnAddedCardOpenTheirHeadings() async throws {
        let page = try await list()
        defer { page.host.window.close() }
        let all: Set = ["main|Units", "main|Gear", "runes"], state = page.state, library = page.model.library
        state.folded = all
        #expect(page.host.pressAccessible("deck-header-missing"))
        // The runes are missing none: a basic card.
        #expect(await soon { state.folded == ["runes"] })
        state.folded = all
        library.changeDeck(game: "riftbound", id: "d") { DeckRules.addingOne($0, cardKey: "calm rune", name: "Calm Rune", section: "runes") }
        #expect(await soon { state.folded == ["main|Units", "main|Gear"] })
        library.changeDeck(game: "riftbound", id: "d") { DeckRules.setting($0, count: 0, cardKey: Self.dockside, name: "", section: "main") }
        try await Task.sleep(for: .milliseconds(500))
        state.folded = all
        page.model.undo()
        #expect(await soon { state.folded == ["main|Units", "runes"] }, "\(state.folded)")
    }

    /// The milliseconds an arrow key takes in the real Magic deck of 100 cards. With TCG_DECK_ROOT=<a copy of a `-store` root
    /// with a deck "d1">.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["TCG_DECK_ROOT"] != nil)) func theArrowsInARealDeck() async throws {
        let root = try #require(ProcessInfo.processInfo.environment["TCG_DECK_ROOT"])
        let model = AppModel(options: LaunchOptions(arguments: ["app", "-store", root, "-offline", "YES", "-game", "magic-the-gathering",
                                                                "-screen", "deck:d1", "-inspector", "NO"]),
                             catalogClient: FakeCatalog(groups: Data(), products: Data(), category: 1),
                             archiveClient: FakeArchive(files: [:]), fetcher: FakeFetcher(body: Data()))
        await model.start()
        model.deckSearch.hide()
        let state = DeckScreenState(gameID: "magic-the-gathering", deckID: "d1")
        let host = Host(stack(Bindable(state).path, on: .deck("d1")) { DeckView(state: state) }, model: model, height: 900)
        defer { host.window.close() }
        host.window.setFrame(CGRect(x: -3000, y: -3000, width: 1440, height: 900), display: true)
        #expect(await soon { state.join.read != nil })
        try await Task.sleep(for: .seconds(2))
        await host.click(100, 230)
        try #require(state.selected != nil, "the click hit no row")
        await host.down()
        var times: [Double] = []
        for _ in 0..<30 {
            let before = state.selected?.id
            let down = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.numericPad, .function],
                                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: host.window.windowNumber, context: nil,
                                        characters: String(UnicodeScalar(NSDownArrowFunctionKey)!),
                                        charactersIgnoringModifiers: String(UnicodeScalar(NSDownArrowFunctionKey)!), isARepeat: false, keyCode: 125)!
            let time = ContinuousClock().measure {
                host.window.sendEvent(down)
                host.window.layoutIfNeeded()
                host.window.displayIfNeeded()
                CATransaction.flush()
            }
            #expect(state.selected?.id != before)
            times.append(Double(time.components.attoseconds) / 1e15 + Double(time.components.seconds) * 1000)
            try await Task.sleep(for: .milliseconds(60))
        }
        times.sort()
        print("DECK ARROWS ms: median \(times[15]) least \(times[0]) most \(times[29])")
    }

    @Test func plusOnASelectedRowAddsACopy() async throws {
        let page = try await list()
        defer { page.host.window.close() }
        await page.host.click(100, Self.rowY(1))
        await page.host.plus()
        #expect(cards(page.model).contains("\(Self.dockside)|main|2"))
        page.host.look("list-selected")
    }

    /// The control is not seen without the pointer, also in the selected row, and is there for VoiceOver.
    @Test func theCountControlAnswersWithoutThePointer() async throws {
        let page = try await list()
        defer { page.host.window.close() }
        await page.host.click(100, Self.rowY(2))
        try #require(page.state.selected?.id == "calm rune|runes")
        // The press opened the card panel, over the place looked at.
        page.model.closePanel()
        try await Task.sleep(for: .milliseconds(600))
        // Left of the rune's mark, where the control's "−" would be.
        let place = CGRect(x: 442, y: Self.rowY(2) - 9, width: 34, height: 18)
        #expect(page.host.ink(place, NSColor(Theme.raised), within: 0.03) == nil, "the control is seen")
        #expect(page.host.pressAccessible("deck-cell-plus-\(Self.kaisa)-main"), "VoiceOver finds no +")
        #expect(await soon { cards(page.model).first == "\(Self.kaisa)|main|3" })
        #expect(page.host.pressAccessible("deck-cell-minus-\(Self.kaisa)-main"))
        #expect(await soon { cards(page.model).first == "\(Self.kaisa)|main|2" })
        func gear() -> String? { page.host.accessible("deck-heading-main|Gear")?.value(forKey: "accessibilityValue") as? String }
        #expect(gear() == "open")
        #expect(page.host.pressAccessible("deck-heading-main|Gear"))
        #expect(await soon { page.state.folded == ["main|Gear"] && gear() == "folded" })
    }

    // MARK: From "Add a card" to the search and back

    /// A deck as it opens: without its search.
    private func opened(panel: Bool = false) async throws -> Page {
        let model = try await model("riftbound", category: 89, screen: "deck:d", user: Self.deck)
        model.inspectorOpen = panel
        let state = DeckScreenState(gameID: "riftbound", deckID: "d")
        let host = Host(stack(Bindable(state).path, on: .deck("d")) { DeckView(state: state) }, model: model)
        try #require(await soon { state.join.read != nil })
        try await Task.sleep(for: .milliseconds(500))
        return Page(model: model, state: state, host: host)
    }

    private func editor(_ host: Host) -> NSTextView? { host.window.firstResponder as? NSTextView }

    private func escape(_ host: Host) async { await host.press("\u{1B}", code: 53) }

    /// The first letter opens the search; it and the ones after it are in the search's field, the caret after them. Also
    /// where the search lies over the deck, and however fast they come.
    @Test(arguments: [0, 5, 60], [false, true]) func typingInAddACardOpensTheSearch(pause: Int, over: Bool) async throws {
        let page = try await opened(panel: over)
        defer { page.host.window.close() }
        let host = page.host, search = page.model.deckSearch
        if over {
            host.window.setFrame(CGRect(x: -3000, y: -3000, width: 860, height: 450), display: true)
            try await Task.sleep(for: .milliseconds(500))
        }
        #expect(!search.isShown && search.hasRoom == !over)
        await host.click(100, Self.toolsY)
        try #require(editor(host) != nil, "the field has not the keys")
        #expect(!search.isShown, "a press alone opened the search")
        for letter in "ang" {
            host.send(String(letter))
            if pause > 0 { try await Task.sleep(for: .milliseconds(pause)) }
        }
        #expect(await soon { search.isShown && page.state.search.text == "ang" }, "\(page.state.search.text)")
        #expect(search.isOver == over)
        try await Task.sleep(for: .milliseconds(400))
        #expect(editor(host)?.string == "ang")
        #expect(editor(host)?.selectedRange() == NSRange(location: 3, length: 0))
        host.send("e")
        #expect(await soon { page.state.search.text == "ange" })
        host.look("typed-\(over ? "over" : "beside")")
        // The field is where the search is.
        let field = try #require(editor(host)).convert(try #require(editor(host)).bounds, to: nil)
        #expect(field.minX < 60 && abs(host.window.frame.height - field.midY - Self.searchFieldY) < 8, "\(field)")
    }
    /// The middle of the search's field.
    private static let searchFieldY: CGFloat = 158

    /// One thing at a press: the text, the search, the panel; wherever the keys are.
    @Test(arguments: [true, false]) func escapeClosesOneThingAtATime(fromTheField: Bool) async throws {
        let page = try await opened(panel: true)
        defer { page.host.window.close() }
        let host = page.host, model = page.model, state = page.state
        await host.click(100, Self.toolsY)
        await type("kai", host)
        #expect(await soon { state.search.searched?.text == "kai" })
        if !fromTheField {
            await host.click(80, 300)
            try #require(state.selected?.id == Self.kaisa, "the click hit no result")
            try #require(editor(host) == nil)
        }
        await escape(host)
        #expect(state.search.text.isEmpty && model.deckSearch.isShown && model.inspectorOpen)
        await escape(host)
        #expect(!model.deckSearch.isShown && model.inspectorOpen)
        #expect(editor(host) == nil, "the next letter would open it again")
        await escape(host)
        #expect(!model.inspectorOpen && !model.deckSearch.isShown)
    }

    /// X empties the field and closes the search, beside the deck and over it.
    @Test(arguments: [false, true]) func theCrossClosesTheSearch(over: Bool) async throws {
        let page = try await opened(panel: over)
        defer { page.host.window.close() }
        let host = page.host, search = page.model.deckSearch, width: CGFloat = over ? 860 : 900
        host.window.setFrame(CGRect(x: -3000, y: -3000, width: width, height: 450), display: true)
        try await Task.sleep(for: .milliseconds(500))
        await host.click(100, Self.toolsY)
        await type("calm", host)
        try #require(search.isShown && search.isOver == over)
        try await Task.sleep(for: .milliseconds(700))
        host.look("cross-\(over)")
        let paneWidth = over ? width - Theme.inspectorWidth : DeckLayout.searchFirstWidth
        await host.click(paneWidth - Theme.margin - 13, Self.searchFieldY)
        #expect(!search.isShown && page.state.search.text.isEmpty)
        #expect(editor(host) == nil)
        page.model.closePanel()
        try await Task.sleep(for: .milliseconds(500))
        #expect(!search.isShown, "it came back with the room")
    }

    /// Where the search lies over the deck, there are no cards to fade.
    @Test func missingIsPlainTextOverACoveredDeck() async throws {
        let page = try await opened(panel: true)
        defer { page.host.window.close() }
        let host = page.host
        host.window.setFrame(CGRect(x: -3000, y: -3000, width: 860, height: 450), display: true)
        try await Task.sleep(for: .milliseconds(500))
        page.model.deckSearch.show()
        try await Task.sleep(for: .milliseconds(500))
        let place = try missing(host)
        await host.click(place.midX, place.midY)
        #expect(page.state.focus == nil)
        page.model.deckSearch.hide()
        try await Task.sleep(for: .milliseconds(500))
        await host.click(place.midX, place.midY)
        #expect(page.state.focus == .missing)
    }

    /// Nothing without a warning; several on two lines at most, the whole text for VoiceOver.
    @Test func theWarningsLine() async throws {
        let model = try await model("riftbound", category: 89, screen: "deck:d", user: Self.deck), id = "deck-summary-warning"
        func shown(_ warnings: [String]) async throws -> (text: String, height: CGFloat)? {
            let host = Host(VStack { DeckWarnings(warnings: warnings); Spacer() }, model: model)
            defer { host.window.close() }
            try await Task.sleep(for: .milliseconds(300))
            guard let element = host.accessible(id) else { return nil }
            let text = element.value(forKey: "accessibilityValue") as? String ?? element.value(forKey: "accessibilityLabel") as? String
            return (text ?? "", host.frame(id)?.height ?? 0)
        }
        #expect(try await shown([]) == nil)
        let one = try #require(try await shown(["Runes: needs 12 cards"])), two = try #require(try await shown(["Runes: needs 12 cards", "Legend: needs 1 card"]))
        #expect(one.text == "Runes: needs 12 cards" && two.text == "Runes: needs 12 cards · Legend: needs 1 card")
        let many = Array(repeating: "Main Deck: more than 3 copies of a card with a long name", count: 20), long = try #require(try await shown(many))
        #expect(long.text == many.joined(separator: " · "))
        #expect(one.height == two.height && long.height > one.height && long.height < 3 * one.height, "\(one.height), \(long.height)")
    }

    /// The deck of one kind of card is too small: said over the deck and in the search that covers it, once.
    @Test func theRuleWarningsStayInSightOverACoveredDeck() async throws {
        let page = try await opened(panel: true)
        defer { page.host.window.close() }
        let host = page.host, warning = "deck-summary-warning"
        host.window.setFrame(CGRect(x: -3000, y: -3000, width: 860, height: 450), display: true)
        try await Task.sleep(for: .milliseconds(500))
        #expect(host.identifiers().filter { $0 == warning }.count == 1)
        page.model.deckSearch.show()
        try await Task.sleep(for: .milliseconds(700))
        try #require(page.model.deckSearch.isOver)
        host.look("covered-warning")
        let shown = host.identifiers()
        #expect(shown.filter { $0 == warning }.count == 1, "\(shown)")
        let place = try #require(shown.firstIndex(of: warning)), filter = try #require(shown.firstIndex(of: "filter-set"))
        #expect(place > filter, "\(shown)")
        page.model.deckSearch.hide()
        try await Task.sleep(for: .milliseconds(500))
        #expect(host.identifiers().filter { $0 == warning }.count == 1)
    }

    /// Held down, Escape clears the text and stops there: the field keeps the keys.
    @Test func aHeldEscapeOnlyClearsTheText() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        await type("dock", page.host)
        await page.host.tap("\u{1B}", code: 53)
        for _ in 0..<3 { await page.host.tap("\u{1B}", code: 53, repeats: true) }
        #expect(page.state.search.text.isEmpty && page.model.deckSearch.isShown)
        await type("c", page.host)
        #expect(page.state.search.text == "c", "the field lost the keys")
    }

    /// VoiceOver meets the field where it stands: before the tools, and at the head of the open search.
    @Test func theFieldComesFirstForVoiceOver() async throws {
        let page = try await opened()
        defer { page.host.window.close() }
        func order(_ field: String, _ after: [String]) {
            let shown = page.host.identifiers()
            let places = ([field] + after).map { shown.firstIndex(of: $0) }
            #expect(!places.contains(nil) && places.compactMap { $0 } == places.compactMap { $0 }.sorted(), "\(shown)")
        }
        order("deck-add-field", ["deck-tools-view", "deck-heading-main|Units"])
        page.model.deckSearch.show()
        #expect(await soon { page.state.search.cards?.isEmpty == false })
        try await Task.sleep(for: .milliseconds(500))
        order("deck-search-field", ["deck-search-close", "filter-set", "gallery", "deck-tools-view"])
    }

    /// Every deck opens without the search and with an empty field, also the one whose search was left open.
    @Test func aDeckOpensWithoutTheSearch() async throws {
        let model = try await model("riftbound", category: 89, screen: "deck:d", user: Self.deck.replacingOccurrences(of: "]}]}", with: """
            ]},{"id":"e","name":"Other","format":"standard","active":false,"cards":[]}]}
            """))
        let host = window(model)
        defer { host.window.close() }
        try await Task.sleep(for: .seconds(2))
        #expect(!model.deckSearch.isShown)
        for screen in [Screen.deck("e"), .collection] {
            await host.tap("f", code: 3, .command)
            #expect(await soon { editor(host) != nil })
            await type("calm", host)
            #expect(editor(host)?.string == "calm" && model.deckSearch.isShown)
            model.screen = screen
            try await Task.sleep(for: .milliseconds(700))
            #expect(!model.deckSearch.isShown)
            model.screen = .deck("d")
            try await Task.sleep(for: .milliseconds(700))
            #expect(!model.deckSearch.isShown)
            await host.tap("f", code: 3, .command)
            #expect(await soon { editor(host) != nil })
            #expect(editor(host)?.string == "", "the text of the last visit")
            model.deckSearch.hide()
            try await Task.sleep(for: .milliseconds(300))
        }
    }

    /// The panel's button takes the search's room: the text waits in "Add a card", and the next letter goes on with it.
    @Test func aTextOutlivesTheRoomForTheSearch() async throws {
        let page = try await opened()
        defer { page.host.window.close() }
        let host = page.host, search = page.model.deckSearch
        host.window.setFrame(CGRect(x: -3000, y: -3000, width: 860, height: 450), display: true)
        try await Task.sleep(for: .milliseconds(300))
        await host.click(100, Self.toolsY)
        await type("cal", host)
        #expect(search.isShown && !search.isOver)
        page.model.inspectorOpen = true
        #expect(await soon { !search.isShown })
        #expect(page.state.search.text == "cal")
        await type("m", host)
        #expect(await soon { search.isOver })
        #expect(page.state.search.text == "calm" && editor(host)?.string == "calm")
    }

    /// What Return would add, as the list and the line above it show it.
    @Test func theResultThatReturnAdds() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        let entry = page.state.entry
        #expect(entry.ready == nil, "a blank text adds nothing")
        await type("dock", page.host)
        #expect(await soon { entry.ready == Self.dockside })
        page.host.look("ready")
        await type("s", page.host)
        #expect(entry.ready == nil, "the list is of another text")
        #expect(await soon { entry.ready == Self.dockside })
        await escape(page.host)
        #expect(await soon { entry.ready == nil })
        // Asked first, then added.
        await type("lock", page.host)
        #expect(await soon { page.state.search.searched?.text == "lock" })
        #expect(entry.ready == nil)
        await type("\r", page.host)
        #expect(await soon { entry.ready == Self.dockside })
        page.model.library.removeDeck(game: "riftbound", id: "d")
        #expect(await soon { entry.ready == nil })
    }

    /// An Enter whose card is not found after the search was closed: the status line says it, and it opens nothing.
    @Test func anEnterThatFindsNothingDoesNotOpenAClosedSearch() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        page.state.search.text = "zzz"
        page.state.entry.enter(page.state.search, deck: "d", model: page.model) { _ in }
        page.model.deckSearch.hide()
        #expect(await soon { page.model.statusNotice == "Not added: \"zzz\"." })
        #expect(page.state.entry.missed.isEmpty)
        try await Task.sleep(for: .milliseconds(300))
        #expect(page.state.search.text.isEmpty && !page.model.deckSearch.isShown)
    }

    /// Another screen has come, with a card search open there: this deck's note is not on show.
    @Test func anEnterThatFindsNothingOnAnotherScreenIsSaid() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        page.state.search.text = "zzz"
        page.state.entry.enter(page.state.search, deck: "d", model: page.model) { _ in }
        page.model.screen = .deck("other")
        page.model.deckSearch.show()
        #expect(await soon { page.model.statusNotice == "Not added: \"zzz\"." })
        #expect(page.state.entry.missed.isEmpty && page.state.search.text.isEmpty)
    }

    /// A name that was not found while the next one was being typed is said until it is dismissed.
    @Test func aMissedNameStaysNamed() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        await type("zzz\rdock", page.host)
        #expect(await soon { page.state.entry.note == "Not added: \"zzz\"." }, "\(page.state.entry.note ?? "no note")")
        await type("side\r", page.host)
        #expect(await soon { cards(page.model).last == "\(Self.dockside)|main|1" })
        #expect(page.state.entry.note == "Not added: \"zzz\".")
        page.host.look("missed")
        page.state.entry.dismiss()
        #expect(page.state.entry.note == nil)
    }

    /// "lock" only stands in Dockside Lock-Up: the first Enter selects it, the second adds it. Also when the second comes
    /// before the list.
    @Test func aNameThatOnlyHoldsTheTextIsAskedAbout() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        await type("lock\r", page.host)
        #expect(await soon { page.state.selected?.id == Self.dockside })
        #expect(page.state.search.text == "lock")
        #expect(page.state.entry.note == "Press Enter again to add Dockside Lock-Up.")
        #expect(cards(page.model).count == 1, "added unasked")
        page.host.look("asked")
        await type("\r", page.host)
        #expect(await soon { cards(page.model).last == "\(Self.dockside)|main|1" })
        #expect(page.state.search.text.isEmpty)
        // Another text asks again.
        await type("rebel\r", page.host)
        #expect(await soon { page.state.selected?.id == Self.kaisa })
        // The text is selected: the next name types over it, and it is not forgotten.
        try await Task.sleep(for: .milliseconds(200))
        await type("x", page.host)
        #expect(page.state.search.text == "x")
        #expect(page.state.entry.note == "Not added: \"rebel\".")
        #expect(cards(page.model).first == "\(Self.kaisa)|main|2")
    }

    /// `+` and `-` on a selected card whose row is gone or has moved, and on a result the list no longer has.
    @Test func theSelectionOutlivesItsRow() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        let state = page.state, model = page.model
        await page.host.click(560, 258)
        try #require(state.selected?.id == "\(Self.kaisa)|main", "the click hit no row")
        await page.host.minus()
        await page.host.minus()
        #expect(cards(model).isEmpty)
        state.changeSelected(by: -1, model: model)
        state.changeSelected(by: 1, model: model)
        #expect(cards(model) == ["\(Self.kaisa)|main|1"])
        let line = try #require(state.selectedCard(model.library))
        model.library.changeDeck(game: "riftbound", id: "d") { DeckRules.moving($0, cardKey: Self.kaisa, from: "main", to: "sideboard") }
        state.selectionMoved(from: line, to: "sideboard")
        #expect(state.selected?.id == "\(Self.kaisa)|sideboard")
        state.changeSelected(by: 1, model: model)
        #expect(cards(model) == ["\(Self.kaisa)|sideboard|2"])
        // A result, then a list without it.
        let rune = try #require(state.search.cards?.first { $0.id == "calm rune" })
        state.selected = rune.selection
        state.search.text = "dock"
        #expect(await soon { state.search.cards?.map(\.id) == [Self.dockside] })
        state.changeSelected(by: 1, model: model)
        #expect(await soon { cards(model).last == "calm rune|runes|1" })
    }

    /// A new card stands in its own group from the first moment, not under "Other" until the join has run.
    @Test func aNewCardStandsInItsGroupAtOnce() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        let game = try #require(Games.game("riftbound"))
        page.model.library.changeDeck(game: "riftbound", id: "d") {
            DeckRules.addingOne($0, cardKey: Self.dockside, name: "Dockside Lock-Up", section: "main")
        }
        let deck = try #require(page.model.library.deck(game: "riftbound", id: "d"))
        #expect(page.state.join.read?.keys.contains(Self.dockside) == false, "the join was faster: nothing tested")
        let listed = try #require(page.state.content(deck, game: game, model: page.model))
        #expect(listed.sections.first { $0.id == "main" }?.groups.map(\.name) == ["Units", "Gear"])
    }

    /// Under a card's page the menu's Show Card Search is off.
    @Test func underACardsPageTheSearchIsNotOnShow() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        #expect(page.model.deckSearch.isOnShow)
        page.state.path.append(CardTarget(gameID: "riftbound", cardKey: Self.dockside, startProductID: 721334))
        #expect(await soon { !page.model.deckSearch.isOnShow })
        page.state.path = NavigationPath()
        #expect(await soon { page.model.deckSearch.isOnShow })
    }

    @Test(arguments: [false, true]) func underACardsPageCommandFDoesNothing(searchIsOpen: Bool) async throws {
        let page = try await page()
        defer { page.host.window.close() }
        if !searchIsOpen { page.model.deckSearch.hide() }
        page.state.path.append(CardTarget(gameID: "riftbound", cardKey: Self.kaisa, startProductID: 721337))
        #expect(await soon { !page.model.deckSearch.isOnShow })
        try await Task.sleep(for: .milliseconds(700))
        let before = cards(page.model)
        await page.host.wake()
        await page.host.press("f", code: 3, modifiers: .command)
        try await Task.sleep(for: .milliseconds(500))
        await type("dock\r", page.host)
        try await Task.sleep(for: .seconds(1))
        #expect(cards(page.model) == before)
        #expect(page.state.search.text.isEmpty)
        page.state.path = NavigationPath()
        #expect(await soon { page.model.deckSearch.isOnShow })
        #expect(page.model.deckSearch.isShown == searchIsOpen, "Command-F opened the search under the page")
    }

    @Test func theOwnedCopiesAreCountedOncePerSearch() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        let owned = OwnedOfResults(), library = page.model.library, printings = page.state.search.deckPrintings
        for _ in 0..<5 { #expect(owned.copies(printings, library: library, game: "riftbound")[Self.kaisa] == 1) }
        #expect(owned.counts == 1)
        library.setCount(3, game: "riftbound", key: PrintingKey(productID: 721337, finish: "Normal"), name: "Kai'Sa, Rebel")
        #expect(owned.copies(printings, library: library, game: "riftbound")[Self.kaisa] == 3)
    }

    /// A held Enter is one Enter: it selects the card that only holds the text, and does not add it.
    @Test func aHeldEnterDoesNotConfirm() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        await type("lock\r", page.host)
        #expect(await soon { page.state.selected?.id == Self.dockside })
        for _ in 0..<5 { await page.host.tap("\r", code: 36, repeats: true) }
        try await Task.sleep(for: .milliseconds(300))
        #expect(cards(page.model).count == 1, "\(cards(page.model))")
        await type("\r", page.host)
        #expect(await soon { cards(page.model).last == "\(Self.dockside)|main|1" })
    }

    /// Enters still being looked up when the deck goes, or the game's decks are switched off: said, not dropped, and the
    /// second does not clear what the first said.
    @Test(arguments: [true, false]) func aWaitingEnterThatCannotAddIsSaid(deckGoes: Bool) async throws {
        let model = try await model("riftbound", category: 89, screen: "deck:d", user: Self.deck)
        let state = DeckScreenState(gameID: "riftbound", deckID: "d")
        for _ in 0..<2 {
            state.search.text = "dock"
            state.entry.enter(state.search, deck: "d", model: model) { _ in }
            #expect(state.search.text.isEmpty)
        }
        if deckGoes {
            model.library.removeDeck(game: "riftbound", id: "d")
        } else {
            var profile = model.library.profile(game: "riftbound")
            profile.player = false
            model.library.setProfile(profile, game: "riftbound")
        }
        #expect(await soon { model.statusNotice == "Not added: \"dock\"." })
        try await Task.sleep(for: .milliseconds(300))
        #expect(model.statusNotice == "Not added: \"dock\".")
        #expect(!cards(model).contains { $0.hasPrefix(Self.dockside) })
        // Now an Enter does nothing, and the text stays in the field.
        state.search.text = "dock"
        state.entry.enter(state.search, deck: "d", model: model) { _ in }
        #expect(state.search.text == "dock")
    }

    /// The menu bar's Deck menu is off under a sheet or a dialog.
    @Test func theDeckMenuIsOffUnderASheet() async throws {
        let model = try await model("riftbound", category: 89, screen: "deck:d", user: Self.deck)
        let state = DeckScreenState(gameID: "riftbound", deckID: "d")
        #expect(DeckCommands.canChange(state, model: model))
        model.renamingDeck = true
        #expect(!DeckCommands.canChange(state, model: model))
        model.renamingDeck = false
        let export = UUID()
        model.coveringDialogs.insert(export)
        #expect(!DeckCommands.canChange(state, model: model))
        model.coveringDialogs.remove(export)
        model.pasteDeck(into: "d")
        #expect(!DeckCommands.canChange(state, model: model))
    }
}

extension Host {
    /// One key and no wait at all.
    func send(_ characters: String) {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            Self.post(NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                       windowNumber: window.windowNumber, context: nil, characters: characters,
                                       charactersIgnoringModifiers: characters, isARepeat: false, keyCode: 0)!)
        }
    }

    /// One key without the wait of `press`: a fast typist.
    func tap(_ characters: String, code: UInt16, _ modifiers: NSEvent.ModifierFlags = [], repeats: Bool = false) async {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            let event = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: modifiers, timestamp: ProcessInfo.processInfo.systemUptime,
                                         windowNumber: window.windowNumber, context: nil, characters: characters,
                                         charactersIgnoringModifiers: characters, isARepeat: repeats, keyCode: code)!
            Self.post(event)
        }
        try? await Task.sleep(for: .milliseconds(40))
    }

    /// What is drawn in `rect` (from the window's top left): the bounds of the pixels near `color`, or of those that stand out
    /// from the ground.
    func ink(_ rect: CGRect, _ color: NSColor? = nil, within tolerance: CGFloat = 0.15) -> CGRect? {
        guard let picture = picture(), let ground = NSColor(Theme.ground).usingColorSpace(.sRGB) else { return nil }
        let color = color?.usingColorSpace(.sRGB), scale = CGFloat(picture.pixelsWide) / window.frame.width
        func distance(_ a: NSColor, _ b: NSColor) -> CGFloat {
            max(abs(a.redComponent - b.redComponent), abs(a.greenComponent - b.greenComponent), abs(a.blueComponent - b.blueComponent))
        }
        var bounds: CGRect?
        for y in Int(rect.minY * scale)..<Int(rect.maxY * scale) {
            for x in Int(rect.minX * scale)..<Int(rect.maxX * scale) {
                guard let pixel = picture.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                      color.map({ distance(pixel, $0) < tolerance }) ?? (distance(pixel, ground) > 0.3) else { continue }
                let point = CGRect(x: CGFloat(x) / scale, y: CGFloat(y) / scale, width: 1 / scale, height: 1 / scale)
                bounds = bounds?.union(point) ?? point
            }
        }
        return bounds
    }

    /// The element VoiceOver finds by its identifier. SwiftUI's nodes answer the accessibility methods without saying that
    /// they do (`NSAccessibilityProtocol`), so they are asked by name.
    func accessible(_ identifier: String) -> NSObject? {
        // SwiftUI makes the tree only once an assistive app is there.
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        func value(_ name: String, of element: NSObject) -> Any? {
            element.responds(to: Selector(name)) ? element.value(forKey: name) : nil
        }
        func find(_ element: NSObject) -> NSObject? {
            if value("accessibilityIdentifier", of: element) as? String == identifier { return element }
            return (value("accessibilityChildren", of: element) as? [NSObject] ?? []).lazy.compactMap(find).first
        }
        return find(window)
    }

    /// An element's place from the window's top left.
    func frame(_ identifier: String) -> CGRect? {
        guard let element = accessible(identifier), element.responds(to: Selector(("accessibilityFrame"))),
              let screen = (element.value(forKey: "accessibilityFrame") as? NSValue)?.rectValue else { return nil }
        let frame = window.convertFromScreen(screen)
        return CGRect(x: frame.minX, y: window.frame.height - frame.maxY, width: frame.width, height: frame.height)
    }

    /// Every identifier, in VoiceOver's order.
    func identifiers() -> [String] {
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        func value(_ name: String, of element: NSObject) -> Any? {
            element.responds(to: Selector(name)) ? element.value(forKey: name) : nil
        }
        func all(_ element: NSObject) -> [String] {
            let children = value("accessibilityChildren", of: element) as? [NSObject] ?? []
            // `accessibilitySortPriority` orders these alone.
            let ordered = value("accessibilityChildrenInNavigationOrder", of: element) as? [NSObject] ?? []
            return [value("accessibilityIdentifier", of: element) as? String].compactMap { $0 }.filter { !$0.isEmpty }
                + (ordered.count == children.count ? ordered : children).flatMap(all)
        }
        return all(window)
    }

    func pressAccessible(_ identifier: String) -> Bool {
        guard let element = accessible(identifier) else { return false }
        _ = element.perform(#selector(NSAccessibilityProtocol.accessibilityPerformPress))
        return true
    }

    func picture() -> NSBitmapImageRep? {
        guard let view = window.contentView?.superview, let picture = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: picture)
        return picture
    }

    /// With TEST_RUNNER_TCG_LOOK_DIR=<dir>: a picture of the window, to find where to click.
    func look(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["TCG_LOOK_DIR"], let picture = picture() else { return }
        try? picture.representation(using: .png, properties: [:])?.write(to: URL(filePath: dir).appending(path: "\(name).png"))
    }
}
#endif

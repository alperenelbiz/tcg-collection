#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TCGCollection2

/// A list's page on the Mac: its header and its line of tools, in the real Collection in a window off the screen.
@MainActor @Suite(.serialized, .oneWindow) struct ListPageHostTests: HostTesting {
    private static let user = """
        {"version":1,"collection":[
         {"productID":722282,"finish":"Normal","count":3,"condition":"","name":"Calm Rune (R02a)"},
         {"productID":721334,"finish":"Foil","count":1,"condition":"","name":"Dockside Lock-Up"},
         {"productID":721334,"finish":"Normal","count":2,"condition":"","name":"Dockside Lock-Up"},
         {"productID":721337,"finish":"Normal","count":1,"condition":"","name":"Kai'Sa, Rebel"}]}
        """
    private static let rune = PrintingKey(productID: 722282, finish: "Normal")

    private struct Page {
        let model: AppModel
        let state: CollectionScreenState
        let host: Host
    }

    private func page(_ size: CGSize = CGSize(width: 900, height: 600), mode: CollectionViewMode = .gallery,
                      inspector: Bool = false, filter: Bool = false) async throws -> Page {
        let model = try await model("riftbound", category: 89, screen: "collection", user: Self.user)
        model.collectionViewMode = mode
        model.inspectorOpen = inspector
        let state = CollectionScreenState(gameID: "riftbound")
        if filter { state.playset = .aPlaysetOrFewer }
        let host = Host(stack(Bindable(state).path, on: .collection) { CollectionView(state: state) }, model: model, height: size.height)
        host.window.setFrame(CGRect(origin: CGPoint(x: -3000, y: -3000), size: size), display: true)
        try #require(await soon { state.join.entries?.count == 4 })
        try await Task.sleep(for: .milliseconds(700))
        return Page(model: model, state: state, host: host)
    }

    private func editor(_ host: Host) -> NSTextView? {
        (host.window.firstResponder as? NSTextView).flatMap { $0.isEditable ? $0 : nil }
    }

    private func escape(_ host: Host) async { await host.press("\u{1B}", code: 53) }
    private func find(_ host: Host) async { await host.press("f", code: 3, modifiers: .command) }

    // MARK: What stands there

    @Test(arguments: [CGSize(width: 366, height: 450), CGSize(width: 600, height: 450), CGSize(width: 1180, height: 900)],
          [false, true])
    func theHeaderAndTheToolsFit(_ size: CGSize, filter: Bool) async throws {
        let page = try await page(size, filter: filter)
        defer { page.host.window.close() }
        page.host.look("list-\(Int(size.width))\(filter ? "-filter" : "")")
        #expect(page.host.window.frame.size == size, "the window is now \(page.host.window.frame.size)")
        var parts = ["list-header-name", "list-header-facts", "collection-field", "collection-filter", "collection-more", "inspector-toggle"]
        if filter { parts.append("collection-clear-filters") }
        if size.width > 500 { parts += ["collection-view", "collection-sort"] }
        var frames: [String: CGRect] = [:]
        let top = try #require(page.host.frame("list-header")).minY        // this window's title bar is above it
        for part in parts {
            let frame = try #require(page.host.frame(part), "no \(part)")
            frames[part] = frame
            #expect(frame.minX >= 23 && frame.maxX <= size.width - 15 && frame.minY >= top && frame.maxY <= top + 134 && frame.width > 12,
                    "\(part): \(frame)")
        }
        #expect(try #require(frames["collection-field"]).width >= 100)
        #expect(page.host.text("collection-filter") == (filter ? "1" : "None"), "\(page.host.text("collection-filter") ?? "nothing")")
        // Nothing on top of another.
        let tools = parts.dropFirst(2).compactMap { frames[$0] }.sorted { $0.minX < $1.minX }
        for (left, right) in zip(tools, tools.dropFirst()) { #expect(left.maxX <= right.minX + 1, "\(left) lies on \(right)") }
        #expect(page.host.text("list-header-facts") == (filter ? "7 cards · 4 printings · found" : "7 cards · 4 printings"))
    }

    @Test func aSearchSaysWhatItFound() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        page.state.text = "dock"
        #expect(await soon { page.host.text("list-header-facts") == "3 cards · 2 printings · found" },
                "\(page.host.text("list-header-facts") ?? "none")")
        page.state.text = "zzz"
        #expect(await soon { page.host.accessible("list-header-facts") == nil })
    }

    /// Mission Control and the Window menu.
    @Test func theWindowKeepsItsTitle() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        #expect(await soon { page.host.window.title == "Collection" }, "\(page.host.window.title)")
        #expect(page.host.window.subtitle == "7 copies · 4 printings", "\(page.host.window.subtitle)")
        #expect(page.host.window.titleVisibility == .hidden || page.host.window.toolbar == nil)
    }

    @Test func thePanelBeginsAtTheWindowsTop() async throws {
        let page = try await page(inspector: true)
        defer { page.host.window.close() }
        page.host.look("list-panel")
        let close = try #require(page.host.frame("inspector-close"))
        let top = try #require(page.host.frame("list-header")).minY
        #expect(close.midY - top < Theme.panelTopTabsHeight && close.minY >= top, "\(close)")
        #expect(page.host.accessible("inspector-toggle") == nil, "the open panel has its own X")
    }

    @Test func theTableHasNoSort() async throws {
        let page = try await page(mode: .rows)
        defer { page.host.window.close() }
        page.host.look("list-table")
        #expect(page.host.accessible("collection-view") != nil)
        #expect(page.host.accessible("collection-sort") == nil)
    }

    @Test func clearTakesTheFiltersAway() async throws {
        let page = try await page(filter: true)
        defer { page.host.window.close() }
        #expect(page.host.pressAccessible("collection-clear-filters"))
        #expect(await soon { page.state.filtersOn == 0 })
        #expect(await soon { page.host.accessible("collection-clear-filters") == nil })
    }

    // MARK: The keys

    @Test func theFieldHasNoKeysAtFirst() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        #expect(editor(page.host) == nil)
        await page.host.wake()
        await page.host.click(100, 240)
        try #require(page.state.selectedKey == Self.rune, "the click hit no card")
        await page.host.plus()
        #expect(page.model.library.count(game: "riftbound", key: Self.rune) == 4)
        #expect(page.state.text.isEmpty)
    }

    /// Also after a switch of screen or game, made by code.
    @Test func noListOpensWithTheKeysInItsField() async throws {
        let model = try await model("riftbound", category: 89, screen: "sets", user: Self.user)
        let host = window(model)
        defer { host.window.close() }
        try await Task.sleep(for: .seconds(1))
        model.screen = .collection
        #expect(await soon { host.accessible("collection-field") != nil })
        try await Task.sleep(for: .milliseconds(700))
        #expect(editor(host) == nil, "after a switch of screen")
        await find(host)
        #expect(editor(host) != nil)
        model.gameID = "cyberpunk"
        try await Task.sleep(for: .seconds(1))
        #expect(editor(host) == nil, "after a switch of game")
    }

    @Test(arguments: CollectionViewMode.allCases) func findTypeAndAPressOnACard(_ mode: CollectionViewMode) async throws {
        let page = try await page(mode: mode)
        defer { page.host.window.close() }
        await page.host.wake()
        await find(page.host)
        #expect(editor(page.host) != nil, "Command-F gave the field no keys")
        for (letter, code) in [("d", 2), ("o", 31), ("c", 8)] as [(String, UInt16)] { await page.host.tap(letter, code: code) }
        #expect(await soon { page.state.text == "doc" })
        #expect(editor(page.host) != nil, "the first letters took the keys away")
        #expect(await soon { page.host.text("list-header-facts") == "3 cards · 2 printings · found" })
        await page.host.click(100, mode == .rows ? 216 : 240)
        #expect(page.state.selectedKey?.productID == 721334, "the click hit no card")
        #expect(editor(page.host) == nil, "the field kept the keys")
        let before = page.model.library.rows(game: "riftbound").reduce(0) { $0 + $1.count }
        await page.host.plus()
        #expect(page.model.library.rows(game: "riftbound").reduce(0) { $0 + $1.count } == before + 1)
        #expect(page.state.text == "doc")
    }

    @Test func aPressInTheFieldGivesItTheKeys() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        await page.host.wake()
        let field = try #require(page.host.frame("collection-field"))
        // On its frame at three sides, and on the text.
        for (x, y) in [(field.minX + 4, field.midY), (field.midX, field.minY + 3), (field.maxX - 5, field.midY), (field.midX, field.midY)] {
            page.host.window.makeFirstResponder(nil)
            try await Task.sleep(for: .milliseconds(200))
            #expect(editor(page.host) == nil)
            await page.host.pressText(x, y)
            #expect(await soon { editor(page.host) != nil }, "a press at \(x), \(y)")
        }
        await page.host.tap("k", code: 40)
        #expect(await soon { page.state.text == "k" })
    }

    /// VoiceOver and Voice Control: they ask for the focus, or press.
    @Test(arguments: [true, false]) func anAssistiveAppGivesItTheKeys(press: Bool) async throws {
        let page = try await page()
        defer { page.host.window.close() }
        let element = try #require(page.host.accessible("collection-field"))
        if press { #expect(page.host.pressAccessible("collection-field")) } else {
            try #require(element as? any NSAccessibilityProtocol).setAccessibilityFocused(true)
        }
        #expect(await soon { editor(page.host) != nil })
        await page.host.tap("k", code: 40)
        #expect(await soon { page.state.text == "k" })
    }

    @Test(arguments: [NSEvent.ModifierFlags(), .shift]) func tabGoesIntoTheField(_ modifiers: NSEvent.ModifierFlags) async throws {
        let page = try await page()
        defer { page.host.window.close() }
        await page.host.wake()
        await page.host.click(100, 240)
        try #require(page.state.selectedKey == Self.rune, "the click hit no card")
        await page.host.tap("\t", code: 48, modifiers)
        #expect(await soon { editor(page.host) != nil })
        await page.host.tap("k", code: 40)
        #expect(await soon { page.state.text == "k" })
    }

    @Test func returnKeepsTheKeys() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        await find(page.host)
        await page.host.tap("d", code: 2)
        // Past the half second the gate is open for.
        try await Task.sleep(for: .milliseconds(700))
        await page.host.tap("\r", code: 36)
        try await Task.sleep(for: .milliseconds(700))
        #expect(editor(page.host) != nil)
        await page.host.press(String(UnicodeScalar(NSRightArrowFunctionKey)!), code: 124)
        await page.host.tap("o", code: 31)
        #expect(await soon { page.state.text == "do" }, "\(page.state.text)")
    }

    /// A sheet that closes gives the window's keys back, not to the field.
    @Test func afterASheetTheFieldHasNoKeys() async throws {
        let model = try await model("riftbound", category: 89, screen: "collection", user: Self.user)
        let host = window(model)
        defer { host.window.close() }
        try await Task.sleep(for: .seconds(1))
        model.openNewDeck(game: "riftbound")
        #expect(await soon { host.window.attachedSheet != nil })
        try await Task.sleep(for: .milliseconds(500))
        let sheet = try #require(host.window.attachedSheet)
        host.window.endSheet(sheet)
        model.showsNewDeck = false
        #expect(await soon { host.window.attachedSheet == nil })
        try await Task.sleep(for: .seconds(1))
        #expect(editor(host) == nil)
    }

    /// With the keys in Quick Add's empty field: the panel, not the list's text.
    @Test func escapeInThePanelLeavesTheListsText() async throws {
        let page = try await page(CGSize(width: 1180, height: 600))
        defer { page.host.window.close() }
        page.state.text = "calm"
        page.model.openQuickAdd()
        #expect(await soon { editor(page.host) != nil }, "Quick Add has not the keys")
        // Once the panel has come in: an Escape in the middle of it did not close it here.
        try await Task.sleep(for: .seconds(1))
        await escape(page.host)
        #expect(!page.model.inspectorOpen)
        #expect(page.state.text == "calm")
    }

    @Test func escapeClearsTheTextThenClosesThePanel() async throws {
        let page = try await page(CGSize(width: 1180, height: 600), inspector: true)
        defer { page.host.window.close() }
        await find(page.host)
        await page.host.tap("d", code: 2)
        #expect(await soon { page.state.text == "d" })
        await escape(page.host)
        #expect(page.state.text.isEmpty && page.model.inspectorOpen)
        await escape(page.host)
        #expect(!page.model.inspectorOpen)
        await escape(page.host)
        #expect(editor(page.host) == nil, "the last one ends the typing")
    }

    /// With the keys on a card.
    @Test func escapeOnACardClearsTheTextFirst() async throws {
        let page = try await page(CGSize(width: 1180, height: 600), inspector: true)
        defer { page.host.window.close() }
        page.state.text = "calm"
        try await Task.sleep(for: .milliseconds(500))
        await page.host.wake()
        await page.host.click(100, 240)
        try #require(page.state.selectedKey == Self.rune, "the click hit no card")
        await escape(page.host)
        #expect(page.state.text.isEmpty && page.model.inspectorOpen)
        await escape(page.host)
        #expect(!page.model.inspectorOpen)
    }

    /// Escape in the empty field: `+` and the arrows are the card's again.
    @Test(arguments: [CollectionViewMode.gallery, .rows]) func escapeGivesTheKeysBackToTheCard(mode: CollectionViewMode) async throws {
        let page = try await page(CGSize(width: 1180, height: 600), mode: mode)
        defer { page.host.window.close() }
        let rune = try #require(page.state.join.entries?.first { $0.id == Self.rune })
        let listed = try #require(page.state.content(rows: page.model.library.rows(game: "riftbound")))
        page.state.selected = listed.selection(of: rune, game: "riftbound")
        try #require(page.state.selectedKey == Self.rune)
        try await Task.sleep(for: .milliseconds(500))
        await page.host.wake()
        await find(page.host)
        try #require(editor(page.host) != nil)
        await escape(page.host)
        #expect(await soon { editor(page.host) == nil })
        try await Task.sleep(for: .milliseconds(300))
        await page.host.tap("+", code: 24)
        #expect(await soon { page.model.library.count(game: "riftbound", key: Self.rune) == 4 }, "the key was lost")
        await page.host.press(String(UnicodeScalar(NSDownArrowFunctionKey)!), code: 125)
        #expect(await soon { page.state.selectedKey != Self.rune }, "the arrow was lost")
    }

    @Test func undoInTheFieldIsTheTypings() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        page.model.library.addCopies(1, game: "riftbound", key: Self.rune, name: "Calm Rune (R02a)")
        await find(page.host)
        await page.host.tap("d", code: 2)
        #expect(await soon { page.state.text == "d" })
        let z = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
                                              windowNumber: page.host.window.windowNumber, context: nil, characters: "z",
                                              charactersIgnoringModifiers: "z", isARepeat: false, keyCode: 6))
        #expect(TextUndoWatcher.handle(z, model: page.model, keyWindow: page.host.window))
        #expect(await soon { page.state.text.isEmpty }, "\(page.state.text)")
        #expect(page.model.library.count(game: "riftbound", key: Self.rune) == 4, "Command-Z took the card back")
    }

    @Test func underACardsPageCommandFDoesNothing() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        let field = try #require(page.host.frame("collection-field"))
        page.state.path.append(CardTarget(gameID: "riftbound", cardKey: "calm rune", startProductID: 722282))
        try await Task.sleep(for: .seconds(1))
        await page.host.click(field.minX + 4, field.midY)
        #expect(editor(page.host) == nil, "a press where the field was")
        await find(page.host)
        #expect(editor(page.host) == nil)
        await page.host.tap("d", code: 2)
        #expect(page.state.text.isEmpty)
        page.state.path = NavigationPath()
        try await Task.sleep(for: .milliseconds(700))
        #expect(editor(page.host) == nil, "back with the keys in the field")
    }

    // MARK: A card that left its list

    /// Alperen, 2026-12-25: a card wanted only by an active deck, selected; the deck is set not active; back on Wanted the panel
    /// still showed it. A card that is still on the list stays selected.
    @Test(arguments: [false, true]) func backInWantedACardThatLeftItIsNotSelected(stays: Bool) async throws {
        let model = try await model("riftbound", category: 89, screen: "wanted", user: """
            {"version":1,"collection":[],"wanted":[],
             "decks":[{"id":"d","name":"Wind","format":"standard","active":true,"cards":
              [{"cardKey":"dockside lock up","name":"Dockside Lock-Up","section":"main","count":3}]}]}
            """)
        model.inspectorOpen = true
        let host = window(model)
        defer { host.window.close() }
        #expect(await soon { host.frame("wanted-cell-dockside lock up") != nil })
        let cell = try #require(host.frame("wanted-cell-dockside lock up"))
        await host.click(cell.midX, cell.minY + 60)
        #expect(await soon { host.accessible("card-panel-title") != nil }, "nothing was selected")
        model.screen = .deck("d")
        try await Task.sleep(for: .milliseconds(500))
        if !stays { model.library.changeDeck(game: "riftbound", id: "d") { var deck = $0; deck.active = false; return deck } }
        model.screen = .wanted
        try await Task.sleep(for: .seconds(1))
        #expect((host.accessible("card-panel-title") != nil) == stays)
        #expect((host.accessible("card-panel-empty") != nil) == !stays)
    }

    // MARK: The sidebar

    /// Yours and the active decks' (`WantedListTests.copiesAreTheCardsTotals`); none for an empty list.
    @Test func theSidebarCountsTheWantedCopies() async throws {
        let model = try await model("riftbound", category: 89, screen: "collection", user: """
            {"version":1,"collection":[],"wanted":[{"cardKey":"calm rune","name":"Calm Rune","count":2}],
             "decks":[{"id":"d","name":"Wind","format":"standard","active":true,"cards":
              [{"cardKey":"dockside lock up","name":"Dockside Lock-Up","section":"main","count":3}]}]}
            """)
        let host = window(model)
        defer { host.window.close() }
        try await Task.sleep(for: .seconds(1))
        host.look("sidebar-wanted")
        // AppKit's table hides its rows from the search by identifier: the ink at the end of the second row, "5".
        let table = try #require(sidebar(host))
        let row = try #require((0..<table.numberOfRows).first { row in
            table.view(atColumn: 0, row: row, makeIfNecessary: false).map { $0.convert($0.bounds, to: nil).midY }
                .map { abs(host.window.frame.height - $0 - 154) < 14 } == true
        })
        let frame = table.convert(table.rect(ofRow: row), to: nil)
        let end = CGRect(x: frame.maxX - 50, y: host.window.frame.height - frame.maxY + 4, width: 46, height: frame.height - 8)
        #expect(await soon { host.ink(end) != nil }, "no count at \(end)")
        model.library.setWanted(0, game: "riftbound", cardKey: "calm rune", name: "Calm Rune")
        try await Task.sleep(for: .milliseconds(500))
        #expect(host.ink(end) != nil, "the decks' part is not counted")
        model.library.removeDeck(game: "riftbound", id: "d")
        #expect(await soon { host.ink(end) == nil })
    }
}

extension Host {
    /// A press on a text: AppKit follows the pointer from the press on and waits for its end, so both are there at once.
    func pressText(_ x: CGFloat, _ y: CGFloat) async {
        let events = [NSEvent.EventType.leftMouseDown, .leftMouseUp].map {
            NSEvent.mouseEvent(with: $0, location: CGPoint(x: x, y: window.frame.height - y), modifierFlags: [],
                               timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                               eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        NSApplication.shared.postEvent(events[0], atStart: false)
        Self.post(events[1])
        try? await Task.sleep(for: .milliseconds(400))
    }

    /// What VoiceOver reads of a text: its value, else its label.
    func text(_ identifier: String) -> String? {
        guard let element = accessible(identifier) else { return nil }
        return ["accessibilityValue", "accessibilityLabel"].lazy
            .filter { element.responds(to: Selector($0)) }
            .compactMap { element.value(forKey: $0) as? String }.first { !$0.isEmpty }
    }
}
#endif

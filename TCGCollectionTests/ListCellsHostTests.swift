#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TCGCollection2

/// The cells and the tools of Wanted, For Sale and All cards, in a window off the screen.
@MainActor @Suite(.serialized, .oneWindow) struct ListCellsHostTests: HostTesting {
    private static let user = """
        {"version":1,"collection":[
         {"productID":722282,"finish":"Normal","count":2,"condition":"","name":"Calm Rune (R02a)"},
         {"productID":721334,"finish":"Normal","count":3,"condition":"","name":"Dockside Lock-Up"}],
         "wanted":[{"cardKey":"calm rune","name":"Calm Rune","count":2},{"cardKey":"dockside lock up","name":"Dockside Lock-Up","count":1}],
         "forSale":[{"productID":722282,"finish":"Normal","count":1,"name":"Calm Rune (R02a)"},
         {"productID":721334,"finish":"Normal","count":1,"name":"Dockside Lock-Up"}]}
        """
    /// Both decks want the one copy owned: the card waits for an answer.
    private static let pending = """
        {"version":1,"collection":[{"productID":721337,"finish":"Normal","count":1,"condition":"","name":"Kai'Sa, Rebel"}],
         "decks":[{"id":"a","name":"Wind","format":"standard","active":true,
                   "cards":[{"cardKey":"kai sa rebel","name":"Kai'Sa, Rebel","section":"main","count":1}]},
                  {"id":"b","name":"Cheap","format":"standard","active":true,
                   "cards":[{"cardKey":"kai sa rebel","name":"Kai'Sa, Rebel","section":"main","count":1}]}]}
        """
    private static let rune = PrintingKey(productID: 722282, finish: "Normal")
    private nonisolated static let sizes = [CGSize(width: 366, height: 450), CGSize(width: 600, height: 450), CGSize(width: 1180, height: 900)]

    private func shown(_ host: Host, _ size: CGSize = CGSize(width: 900, height: 600)) async throws {
        host.window.setFrame(CGRect(origin: CGPoint(x: -3000, y: -3000), size: size), display: true)
        try await Task.sleep(for: .milliseconds(900))
    }

    private func wanted(_ size: CGSize = CGSize(width: 900, height: 600), user: String = Self.user) async throws
        -> (AppModel, WantedScreenState, Host) {
        let model = try await model("riftbound", category: 89, screen: "wanted", user: user)
        let state = WantedScreenState(gameID: "riftbound")
        let host = Host(stack(Bindable(state).path, on: .wanted) { WantedView(state: state) }, model: model)
        try #require(await soon { state.join.read != nil })
        try await shown(host, size)
        return (model, state, host)
    }

    private func sale(_ size: CGSize = CGSize(width: 900, height: 600)) async throws -> (AppModel, ForSaleScreenState, Host) {
        let model = try await model("riftbound", category: 89, screen: "for-sale", user: Self.user)
        let state = ForSaleScreenState(gameID: "riftbound")
        let host = Host(stack(Bindable(state).path, on: .forSale) { ForSaleView(state: state) }, model: model)
        try #require(await soon { state.join.entries != nil })
        try await shown(host, size)
        return (model, state, host)
    }

    private func catalog(_ size: CGSize = CGSize(width: 900, height: 600)) async throws -> (AppModel, CatalogScreenState, Host) {
        let model = try await model("riftbound", category: 89, screen: "all-cards", user: Self.user)
        let state = CatalogScreenState(gameID: "riftbound", search: "")
        let host = Host(CatalogStack(gameID: "riftbound", state: state, confirmRebuild: .constant(false)), model: model)
        try #require(await soon { state.cards?.isEmpty == false })
        try await shown(host, size)
        return (model, state, host)
    }

    /// The stepper's ground at the foot of a cell, right of the plain count.
    private func hasStepper(_ host: Host, _ cell: CGRect) -> Bool {
        host.ink(CGRect(x: cell.minX + 50, y: cell.maxY - 13, width: 24, height: 12), NSColor(Theme.raised), within: 0.03) != nil
    }

    // MARK: Under the pointer

    @Test func aWantedCellsStepper() async throws {
        let (model, state, host) = try await wanted()
        defer { host.window.close() }
        await host.wake()
        let cell = try #require(host.frame("wanted-cell-calm rune")), other = try #require(host.frame("wanted-cell-dockside lock up"))
        let plus = try #require(host.frame("wanted-cell-plus-calm rune"), "not there for VoiceOver")
        #expect(!hasStepper(host, cell))
        await host.point(cell.midX, cell.midY)
        host.look("wanted-pointer")
        #expect(hasStepper(host, cell))
        #expect(!hasStepper(host, other))
        #expect(host.frame("wanted-cell-calm rune") == cell && host.frame("wanted-cell-dockside lock up") == other, "the grid moved")
        await host.click(plus.midX, plus.midY)
        #expect(model.library.wantedCount(game: "riftbound", cardKey: "calm rune") == 3)
        #expect(state.selected == nil, "the press selected the card too")
    }

    @Test func aSaleCellsStepperStopsAtTheOwnedCount() async throws {
        let (model, state, host) = try await sale()
        defer { host.window.close() }
        await host.wake()
        let cell = try #require(host.frame("for-sale-cell-722282-Normal")), plus = try #require(host.frame("for-sale-plus-722282-Normal"))
        await host.point(cell.midX, cell.midY)
        host.look("for-sale-pointer")
        #expect(hasStepper(host, cell))
        await host.click(plus.midX, plus.midY)
        await host.click(plus.midX, plus.midY)
        #expect(model.library.forSaleCount(game: "riftbound", key: Self.rune) == 2, "two are owned")
        #expect(state.selected == nil)
    }

    @Test func soldOpensItsDialog() async throws {
        let (model, _, host) = try await sale()
        defer { host.window.close() }
        await host.wake()
        let cell = try #require(host.frame("for-sale-cell-722282-Normal")), sold = try #require(host.frame("for-sale-sold-722282-Normal"))
        #expect(sold.maxX <= cell.maxX + 1 && sold.minX > cell.minX + 80, "\(sold) in \(cell)")
        await host.point(cell.midX, cell.midY)
        await host.click(sold.midX, sold.midY)
        #expect(await soon { host.window.attachedSheet != nil })
        #expect(model.library.forSaleCount(game: "riftbound", key: Self.rune) == 1, "asked first")
        if let sheet = host.window.attachedSheet { host.window.endSheet(sheet) }
    }

    @Test func theControlStandsInPlaceOfTheCountAndThePrice() async throws {
        let (_, _, host) = try await wanted()
        defer { host.window.close() }
        await host.wake()
        let cell = try #require(host.frame("wanted-cell-calm rune"))
        func line() -> CGRect? { host.ink(CGRect(x: cell.maxX - 40, y: cell.maxY - 16, width: 40, height: 16), NSColor(Theme.muted), within: 0.2) }
        #expect(line() != nil, "no price")
        await host.point(cell.midX, cell.midY)
        host.look("wanted-pointer-line")
        #expect(line() == nil, "the price is still there")
    }

    /// The folder went away: the cards stay, nothing can be changed.
    @Test func aLockedListKeepsItsCountsUnderThePointer() async throws {
        let (model, _, host) = try await wanted()
        defer { host.window.close() }
        await host.wake()
        let folder = try #require(model.library.folder)
        try FileManager.default.removeItem(at: folder)
        await model.library.fileChanged(folder.appending(path: "riftbound.json"))?.value
        #expect(await soon { !model.library.canChange(game: "riftbound") })
        try await Task.sleep(for: .milliseconds(500))
        let cell = try #require(host.frame("wanted-cell-calm rune"), "the card is gone")
        let plus = try #require(host.frame("wanted-cell-plus-calm rune"))
        await host.point(cell.midX, cell.midY)
        host.look("wanted-locked")
        #expect(!hasStepper(host, cell))
        await host.click(plus.midX, plus.midY)
        #expect(model.library.wantedCount(game: "riftbound", cardKey: "calm rune") == 2)
        // SwiftUI opens none when every item is off.
        #expect(try host.menu(cell.midX, cell.midY)?.items.contains { $0.isEnabled } != true)
    }

    // MARK: A pending card

    @Test(arguments: sizes) func aPendingCardAsksUnderItsCell(_ size: CGSize) async throws {
        let (model, state, host) = try await wanted(size, user: Self.pending)
        defer { host.window.close() }
        await host.wake()
        host.look("wanted-pending-\(Int(size.width))")
        #expect(host.window.frame.size == size)
        let cell = try #require(host.frame("wanted-cell-kai sa rebel"))
        let row = try ["pending", "share", "buy"].map { try #require(host.frame("wanted-\($0)-kai sa rebel"), "no \($0)") }
        for part in row { #expect(part.minY >= cell.maxY - 1 && part.minX >= cell.minX - 1 && part.maxX <= cell.maxX + 1, "\(part) under \(cell)") }
        // The stepper reaches under its cell, not over the question.
        await host.point(cell.midX, cell.midY)
        host.look("wanted-pending-pointer-\(Int(size.width))")
        let minus = try #require(host.frame("wanted-cell-minus-kai sa rebel"))
        #expect(row.allSatisfy { !$0.intersects(minus.insetBy(dx: 0, dy: 1)) }, "\(minus) lies on \(row)")
        #expect(host.pressAccessible("wanted-share-kai sa rebel"))
        #expect(await soon { model.library.sharing(game: "riftbound")["kai sa rebel"] == true })
        #expect(state.selected == nil)
    }

    // MARK: The context menus

    @Test func theWantedMenu() async throws {
        let (model, _, host) = try await wanted()
        defer { host.window.close() }
        let cell = try #require(host.frame("wanted-cell-calm rune"))
        func count() -> Int { model.library.wantedCount(game: "riftbound", cardKey: "calm rune") }
        let menu = try host.contextMenu(cell.midX, cell.midY)
        #expect(menu.items.map(\.title) == ["Want One More", "Want One Fewer"])
        menu.performActionForItem(at: 0)
        #expect(await soon { count() == 3 })
        try host.contextMenu(cell.midX, cell.midY).performActionForItem(at: 1)
        #expect(await soon { count() == 2 })
    }

    @Test func theSaleMenu() async throws {
        let (model, _, host) = try await sale()
        defer { host.window.close() }
        let cell = try #require(host.frame("for-sale-cell-722282-Normal"))
        func count() -> Int { model.library.forSaleCount(game: "riftbound", key: Self.rune) }
        let menu = try host.contextMenu(cell.midX, cell.midY)
        #expect(menu.items.map(\.title).filter { !$0.isEmpty } == ["Mark One More for Sale", "Mark One Fewer", "Sold…"])
        menu.performActionForItem(at: 0)
        #expect(await soon { count() == 2 })
        try await Task.sleep(for: .milliseconds(300))
        let full = try host.contextMenu(cell.midX, cell.midY)
        #expect(full.items.first?.isEnabled == false, "two are owned")
        full.performActionForItem(at: 1)
        #expect(await soon { count() == 1 })
        let again = try host.contextMenu(cell.midX, cell.midY)
        again.performActionForItem(at: try #require(again.items.firstIndex { $0.title == "Sold…" }))
        #expect(await soon { host.window.attachedSheet != nil })
        if let sheet = host.window.attachedSheet { host.window.endSheet(sheet) }
    }

    // MARK: The header and the tools

    private func expectFits(_ host: Host, _ size: CGSize, _ parts: [String]) throws {
        #expect(host.window.frame.size == size, "the window is now \(host.window.frame.size)")
        let top = try #require(host.frame("list-header")).minY
        var tools: [CGRect] = []
        for part in ["list-header-name", "list-header-facts"] + parts {
            let frame = try #require(host.frame(part), "no \(part)")
            #expect(frame.minX >= 23 && frame.maxX <= size.width - 15 && frame.minY >= top && frame.maxY <= top + 134, "\(part): \(frame)")
            if !part.hasPrefix("list-header") { tools.append(frame) }
        }
        tools.sort { $0.minX < $1.minX }
        for (left, right) in zip(tools, tools.dropFirst()) { #expect(left.maxX <= right.minX + 1, "\(left) lies on \(right)") }
    }

    @Test(arguments: sizes) func wantedFits(_ size: CGSize) async throws {
        let (_, _, host) = try await wanted(size)
        defer { host.window.close() }
        host.look("wanted-\(Int(size.width))")
        try expectFits(host, size, ["wanted-field", "wanted-more", "inspector-toggle"] + (size.width > 500 ? ["wanted-sort"] : []))
        #expect(host.text("list-header-facts")?.hasPrefix("3 cards") == true, "\(host.text("list-header-facts") ?? "none")")
    }

    @Test(arguments: sizes) func forSaleFits(_ size: CGSize) async throws {
        let (_, _, host) = try await sale(size)
        defer { host.window.close() }
        host.look("for-sale-\(Int(size.width))")
        try expectFits(host, size, ["for-sale-field", "for-sale-more", "inspector-toggle"] + (size.width > 500 ? ["for-sale-sort"] : []))
    }

    @Test func allCardsSaysFound() async throws {
        let (_, state, host) = try await catalog()
        defer { host.window.close() }
        func says() -> Bool { host.text("list-header-facts")?.hasSuffix("found") == true }
        #expect(!says())
        state.filter.rarity = try #require(state.cards?.first?.cover.rarity)
        #expect(await soon(says))
        state.clearFilters()
        #expect(await soon { !says() })
        state.text = "calm"
        #expect(await soon(says))
    }

    @Test(arguments: sizes, [false, true]) func allCardsFits(_ size: CGSize, filter: Bool) async throws {
        let (_, state, host) = try await catalog(size)
        defer { host.window.close() }
        if filter {
            state.filter.rarity = try #require(state.cards?.first?.cover.rarity)
            try await Task.sleep(for: .milliseconds(700))
        }
        host.look("all-cards-\(Int(size.width))\(filter ? "-filter" : "")")
        try expectFits(host, size, ["catalog-field", "catalog-menu", "inspector-toggle"] + (filter ? ["catalog-clear-filters"] : [])
                       + (size.width > 500 ? ["filter-set", "filter-type", "filter-rarity"] : ["catalog-filter"]))
        guard filter else { return }
        #expect(host.pressAccessible("catalog-clear-filters"))
        #expect(await soon { state.filtersOn == 0 })
    }

    /// Also Escape's text and the keys: the tools are the Collection's (`ListPageHostTests`).
    @Test func eachListsFieldIsItsOwn() async throws {
        let (_, state, host) = try await wanted()
        defer { host.window.close() }
        await host.press("f", code: 3, modifiers: .command)
        await host.tap("d", code: 2)
        #expect(await soon { state.text == "d" })
        #expect(await soon { host.text("list-header-facts")?.hasSuffix("found") == true })
        await host.press("\u{1B}", code: 53)
        #expect(state.text.isEmpty)
    }

    // MARK: Cards picked for an image

    /// A press picks, the header counts, "Select All" and Cancel; the picture holds only what was picked.
    @Test func cardsArePickedForAnImage() async throws {
        let (model, state, host) = try await sale(CGSize(width: 366, height: 600))
        defer { host.window.close() }
        state.picks = ImagePicks()
        let rune = "for-sale-pick-722282-Normal"
        #expect(await soon { host.accessible(rune) != nil })
        #expect(host.accessible("for-sale-cell-722282-Normal") == nil)
        #expect(host.text("list-header-facts")?.contains("0 selected") == true, "\(host.text("list-header-facts") ?? "none")")
        let frame = try #require(host.frame(rune))
        await host.click(frame.midX, frame.minY + 40)
        #expect(await soon { state.picks?.ids == [Self.rune] })
        #expect(await soon { host.text("list-header-facts")?.contains("1 selected") == true })
        try await Task.sleep(for: .milliseconds(300))
        host.look("image-pick")
        for part in ["image-pick-all", "image-pick-cancel", "image-pick-export"] {
            let frame = try #require(host.frame(part), "no \(part)")
            #expect(frame.minX >= 0 && frame.maxX <= 366, "\(part): \(frame)")
        }
        #expect(host.pressAccessible("image-pick-export"))
        let export = try #require(state.imageExport)
        guard case .cards(let image) = export.job.subject else { Issue.record("no cards"); return }
        #expect(image.cards.map(\.name) == ["Calm Rune (R02a)"])
        #expect(await soon { export.png(prices: true) != nil })
        #expect(model.library.forSale(game: "riftbound").count == 2)
        state.imageExport = nil
        #expect(await soon { host.window.attachedSheet == nil })
        #expect(host.pressAccessible("image-pick-all"))
        #expect(await soon { state.picks?.ids.count == 2 })
        #expect(host.pressAccessible("image-pick-cancel"))
        #expect(await soon { state.picks == nil && host.accessible("for-sale-cell-722282-Normal") != nil })
    }

    /// Cmd-click starts it with the selected card; Shift-click takes the cards between.
    @Test func aCommandClickStartsPicking() async throws {
        let (_, state, host) = try await wanted()
        defer { host.window.close() }
        let rune = try #require(host.frame("wanted-cell-calm rune")), dock = try #require(host.frame("wanted-cell-dockside lock up"))
        await host.click(rune.midX, rune.minY + 40)
        #expect(await soon { state.selected?.id == "calm rune" })
        #expect(state.picks == nil, "a plain click picks nothing")
        await host.click(dock.midX, dock.minY + 40, modifiers: .command)
        #expect(await soon { state.picks?.ids == ["calm rune", "dockside lock up"] }, "\(String(describing: state.picks))")
        #expect(state.selected == nil)
        let pick = try #require(host.frame("wanted-pick-calm rune"))
        await host.click(pick.midX, pick.minY + 40)
        #expect(await soon { state.picks?.ids == ["dockside lock up"] })
    }

    // MARK: The PDF

    @Test func aRunningPDFStandsInTheToolsAndAPressCancelsIt() async throws {
        let (_, state, host) = try await wanted()
        defer { host.window.close() }
        #expect(host.accessible("wanted-pdf") == nil, "it is in the menu")
        let fetcher = PictureFetcher(body: try fixture("picture.jpg"), gated: true)
        let pictures = PictureStore(directory: tempDir(), fetcher: fetcher)
        let picture = try #require(URL(string: "https://tcgplayer-cdn.tcgplayer.com/product/1_in_1000x1000.jpg"))
        let job = PDFJob(title: "Wanted", fileName: "wanted.pdf", items: [PDFSource(name: "Calm Rune", count: 1, price: nil, picture: picture)])
        _ = state.export.start(job, pictures: pictures)
        #expect(await soon { host.text("wanted-pdf")?.contains("0 / 1") == true }, "\(host.text("wanted-pdf") ?? "none")")
        host.look("wanted-pdf")
        #expect(host.pressAccessible("wanted-pdf"))
        #expect(await soon { state.export.progress == nil })
        #expect(await soon { host.accessible("wanted-pdf") == nil })
        #expect(state.export.made == nil)
        await fetcher.open()
    }

    /// Three digits on both sides, beside the sidebar and the panel.
    @Test(arguments: [false, true]) func aLongPDFFitsTheNarrowestTools(sale isSale: Bool) async throws {
        let size = Self.sizes[0], name = isSale ? "for-sale" : "wanted"
        let host: Host, export: PDFExport
        if isSale { let made = try await sale(size); (host, export) = (made.2, made.1.export) }
        else { let made = try await wanted(size); (host, export) = (made.2, made.1.export) }
        defer { host.window.close() }
        let fetcher = PictureFetcher(body: try fixture("picture.jpg"), gated: true)
        let picture = try #require(URL(string: "https://tcgplayer-cdn.tcgplayer.com/product/1_in_1000x1000.jpg"))
        let items = (0..<888).map { PDFSource(name: "Card \($0)", count: 1, price: nil, picture: $0 < 444 ? nil : picture) }
        _ = export.start(PDFJob(title: "Wanted", fileName: "wanted.pdf", items: items),
                         pictures: PictureStore(directory: tempDir(), fetcher: fetcher))
        #expect(await soon { host.text("\(name)-pdf")?.contains("444 / 888") == true }, "\(host.text("\(name)-pdf") ?? "none")")
        try await Task.sleep(for: .milliseconds(300))
        host.look("\(name)-pdf-366")
        try expectFits(host, size, ["\(name)-field", "\(name)-pdf", "\(name)-more", "inspector-toggle"])
        #expect(host.pressAccessible("\(name)-pdf"))
        #expect(await soon { export.progress == nil })
        await fetcher.open()
    }
}

extension Host {
    /// The menu a right click at `x`, `y` opens, brought up to date.
    func contextMenu(_ x: CGFloat, _ y: CGFloat) throws -> NSMenu { try #require(try menu(x, y), "no menu") }

    func menu(_ x: CGFloat, _ y: CGFloat) throws -> NSMenu? {
        let event = try #require(NSEvent.mouseEvent(with: .rightMouseDown, location: CGPoint(x: x, y: window.frame.height - y),
                                                    modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        let frame = try #require(window.contentView?.superview)
        let view = try #require(frame.hitTest(frame.convert(event.locationInWindow, from: nil)))
        let menu = sequence(first: view, next: \.superview).lazy.compactMap { $0.menu(for: event) }.first
        if let menu { menu.delegate?.menuNeedsUpdate?(menu) }
        return menu
    }
}
#endif

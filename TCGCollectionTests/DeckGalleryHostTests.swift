#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TCGCollection2

/// The Mac's deck gallery in its real views, off the screen (`DeckWorkspaceHostTests`).
@MainActor @Suite(.serialized, .oneWindow) struct DeckGalleryHostTests: HostTesting {
    private static let magic = "magic-the-gathering"

    @MainActor private struct Gallery {
        let model: AppModel, state: DeckScreenState, host: Host

        var headings: [DeckHeading] {
            let game = Games.game("magic-the-gathering")!, deck = model.library.deck(game: game.id, id: "d")!
            return DeckArrange.headings(state.content(deck, game: game, model: model)!.sections, game: game, format: game.format(deck.format),
                                        grouping: model.deckGrouping, sort: model.deckSort)
        }

        /// The gallery's scroll view in the window, from its top left: without its part under the open card panel.
        var frame: CGRect {
            func find(_ view: NSView) -> NSScrollView? {
                (view as? NSScrollView) ?? view.subviews.lazy.compactMap { find($0) }.first
            }
            guard let content = host.window.contentView, let scroll = find(content) else { return .null }
            let frame = scroll.convert(scroll.bounds, to: nil)
            return CGRect(x: frame.minX, y: host.window.frame.height - frame.maxY, width: frame.width - scroll.contentInsets.right,
                          height: frame.height)
        }

        /// The middle of what is seen of a card in the first pile.
        func strip(_ index: Int) -> CGPoint {
            let frame = frame
            let layout = DeckPiles.columns(headings, width: frame.width - 2 * Theme.deckMargin, shape: 63.0 / 88.0, strip: 0.115)
            return CGPoint(x: Theme.deckMargin + layout.columnWidth / 2,
                           y: frame.minY + Theme.deckGalleryGap + layout.top(of: index, in: layout.columns[0][0]) + layout.strip / 2)
        }
    }

    /// `count` made-up creatures, three of each in a deck that breaks no rule: "Card 001", "Card 002", …
    private func gallery(_ count: Int = 20, picture: Data = Data()) async throws -> Gallery {
        var products = try #require(try JSONSerialization.jsonObject(with: fixture("products-1.json")) as? [String: Any])
        let results = try #require(products["results"] as? [[String: Any]])
        let ajani = try #require(results.first { ($0["name"] as? String)?.hasPrefix("Bloodline Recollector") == true })
        let names = (1...count).map { "Card " + String($0 + 1000).dropFirst() }
        products["results"] = names.enumerated().map { index, name in
            ajani.merging(["productId": 900_000 + index, "name": name, "cleanName": name]) { $1 }
        }
        let cards = names.map { #"{"cardKey":"\#($0.lowercased())","name":"\#($0)","section":"deck","count":3}"# }
        let root = tempRoot(), folder = AppPaths.userTestRoot(root)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("""
            {"version":1,"collection":[],"decks":[{"id":"d","name":"Pile","format":"constructed","active":false,"cards":[\(cards.joined(separator: ","))]}]}
            """.utf8).write(to: folder.appending(path: "\(Self.magic).json"))
        let model = AppModel(options: LaunchOptions(arguments: ["app", "-store", root.path, "-game", Self.magic, "-screen", "deck:d", "-inspector", "NO"]),
                             catalogClient: FakeCatalog(groups: try fixture("groups-1.json"),
                                                        products: try JSONSerialization.data(withJSONObject: products), category: 1),
                             archiveClient: FakeArchive(files: [:]), fetcher: FakeFetcher(body: picture))
        await model.start()
        model.deckSearch.hide()
        model.deckViewMode = .gallery
        let state = DeckScreenState(gameID: Self.magic, deckID: "d")
        let host = Host(stack(Bindable(state).path, on: .deck("d")) { DeckView(state: state) }, model: model)
        #expect(await soon { state.join.read?.printings.count == count })
        try await Task.sleep(for: .milliseconds(500))
        return Gallery(model: model, state: state, host: host)
    }

    private func count(_ gallery: Gallery, _ name: String) -> Int? {
        gallery.model.library.deck(game: Self.magic, id: "d")?.cards.first { $0.name == name }?.count
    }

    @Test func aPressOnAStripSelectsThatCard() async throws {
        let page = try await gallery()
        defer { page.host.window.close() }
        page.host.look("gallery-pile")
        for index in [0, 4, 1, 12] {
            let place = page.strip(index)
            await page.host.click(place.x, place.y)
            #expect(page.state.selected?.id == page.headings[0].lines[index].id)
        }
        #expect(page.model.inspectorOpen && page.frame.width < page.host.window.frame.width - 200, "the panel took no room")
        page.host.look("gallery-selected")
        // The lower edge of a strip is still that card's, the next point is the next card's.
        let layout = page.strip(3), height = page.strip(1).y - page.strip(0).y
        await page.host.click(layout.x, layout.y + height / 2 - 1.5)
        #expect(page.state.selected?.id == page.headings[0].lines[3].id)
        await page.host.click(layout.x, layout.y + height / 2 + 1.5)
        #expect(page.state.selected?.id == page.headings[0].lines[4].id)
    }

    @Test func theArrowsGoAlongAPile() async throws {
        let page = try await gallery()
        defer { page.host.window.close() }
        let ids = page.headings[0].lines.map(\.id)
        await page.host.click(page.strip(2).x, page.strip(2).y)
        try #require(page.state.selected?.id == ids[2])
        await page.host.down()
        #expect(page.state.selected?.id == ids[3])
        await page.host.down()
        await page.host.up()
        #expect(page.state.selected?.id == ids[3])
        // Into the pile beside it, at the same height, and back.
        await page.host.up()
        await page.host.right()
        #expect(page.state.selected?.id == ids[19])
        await page.host.up()
        await page.host.up()
        #expect(page.state.selected?.id == ids[17])
        // The deck's copies.
        await page.host.plus()
        #expect(count(page, "Card 018") == 4)
        await page.host.minus()
        await page.host.minus()
        #expect(count(page, "Card 018") == 2)
    }

    @Test func theContextMenuOfAStrip() async throws {
        let page = try await gallery()
        defer { page.host.window.close() }
        let place = page.strip(5), window = page.host.window
        let event = try #require(NSEvent.mouseEvent(with: .rightMouseDown, location: CGPoint(x: place.x, y: window.frame.height - place.y),
                                                    modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        let frame = try #require(window.contentView?.superview)
        let view = try #require(frame.hitTest(frame.convert(event.locationInWindow, from: nil)))
        let menu = try #require(sequence(first: view, next: \.superview).lazy.compactMap { $0.menu(for: event) }.first, "no menu")
        menu.delegate?.menuNeedsUpdate?(menu)
        #expect(menu.items.map(\.title).filter { !$0.isEmpty } == ["Add one copy", "Remove one copy", "Move to", "Move one to", "Add one to"])
        let add = try #require(menu.items.firstIndex { $0.title == "Add one copy" })
        menu.performActionForItem(at: add)
        #expect(await soon { count(page, "Card 006") == 4 })
    }

    /// A picture in memory is there in the first frame, before any task has run: no grey block when a card moves.
    @Test func aPictureInMemoryNeedsNoLoading() async throws {
        let page = try await gallery(3, picture: try fixture("picture.jpg"))
        defer { page.host.window.close() }
        let product = try #require(page.headings[0].lines.last?.shown), url = try #require(CardImage.url(for: product, model: page.model))
        #expect(await soon { CardImage.cached(at: url, size: .pile) != nil })
        page.host.look("gallery-pictures")
        func middle(_ deck: AppModel) throws -> NSColor {
            let view = NSHostingView(rootView: DeckGallery(headings: page.headings, game: Games.game(Self.magic)!, state: page.state,
                                                           canChange: true, isFaded: { _ in false }).environment(deck))
            view.frame = CGRect(x: 0, y: 0, width: 300, height: 400)
            view.layoutSubtreeIfNeeded()
            let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: picture)
            let scale = picture.pixelsWide / 300
            return try #require(picture.colorAt(x: 80 * scale, y: 170 * scale)?.usingColorSpace(.sRGB))
        }
        let loaded = try middle(page.model)
        CardImage.forgetPictures()
        let block = try middle(page.model)
        #expect(abs(loaded.redComponent - block.redComponent) + abs(loaded.greenComponent - block.greenComponent)
                + abs(loaded.blueComponent - block.blueComponent) > 0.05, "\(loaded), \(block)")
    }

    /// The whole page at once: nothing in it is lazy.
    @Test func aHundredCardsOpenQuickly() async throws {
        let page = try await gallery(100)
        defer { page.host.window.close() }
        let headings = page.headings
        #expect(headings.flatMap(\.lines).count == 100)
        var times: [Duration] = []
        for _ in 0..<3 {
            times.append(ContinuousClock().measure {
                let view = NSHostingView(rootView: DeckGallery(headings: headings, game: Games.game(Self.magic)!, state: page.state,
                                                               canChange: true, isFaded: { _ in false }).environment(page.model))
                view.frame = CGRect(x: 0, y: 0, width: 950, height: 700)
                view.layoutSubtreeIfNeeded()
                view.displayIfNeeded()
            })
        }
        print("a hundred cards: \(times)")
        // About 0.2 s, and up to twice that on a busy Mac: this finds a page that became several times slower.
        #expect(times.min()! < .seconds(1), "\(times)")
        page.host.look("gallery-hundred")
    }
}
#endif

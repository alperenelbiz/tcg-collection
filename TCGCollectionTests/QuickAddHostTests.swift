#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TCGCollection2

/// Quick Add in the app's real window, off the screen: the keys and clicks are events of the app itself.
/// `TEST_RUNNER_TCG_QUICK_ADD_LOOK_DIR=<dir>` writes pictures of the window as PNG files.
@MainActor @Suite(.serialized, .oneWindow) struct QuickAddHostTests {
    @MainActor private final class Host {
        let window: NSWindow
        let model: AppModel

        init(_ model: AppModel, width: CGFloat = 900, height: CGFloat = 600) {
            self.model = model
            _ = NSApplication.shared
            let hosting = NSHostingController(rootView: RootView().environment(model).preferredColorScheme(.dark))
            hosting.sceneBridgingOptions = .all
            window = NSWindow(contentViewController: hosting)
            window.isReleasedWhenClosed = false
            window.setFrame(CGRect(x: -4000, y: -3000, width: width, height: height), display: true)
            window.orderBack(nil)
            window.makeKey()
        }

        /// Without a running app (`xctest` alone) nobody takes the events from the queue: then this does.
        private func post(_ event: NSEvent) {
            NSApp.postEvent(event, atStart: false)
            guard !NSApp.isRunning else { return }
            while let next = NSApp.nextEvent(matching: .any, until: nil, inMode: .default, dequeue: true) {
                if next.windowNumber == window.windowNumber { window.sendEvent(next) } else { NSApp.sendEvent(next) }
            }
        }

        func key(_ characters: String, code: UInt16, repeats: Bool = false) async {
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                let event = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: code >= 123 ? [.numericPad, .function] : [],
                                             timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                             context: nil, characters: characters, charactersIgnoringModifiers: characters,
                                             isARepeat: repeats && type == .keyDown, keyCode: code)!
                post(event)
                try? await Task.sleep(for: .milliseconds(20))
            }
        }

        /// Fast, then Enter. The key codes do not matter to a text field.
        func type(_ text: String, enter: Bool = true) async {
            for character in text { await key(String(character), code: 0) }
            if enter { await self.enter() }
        }

        func enter(repeats: Bool = false) async {
            await key("\r", code: 36, repeats: repeats)
            try? await Task.sleep(for: .milliseconds(200))
        }

        func down() async {
            await key(String(UnicodeScalar(NSDownArrowFunctionKey)!), code: 125)
            try? await Task.sleep(for: .milliseconds(200))
        }

        func click(_ x: CGFloat, _ y: CGFloat) async {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = NSEvent.mouseEvent(with: type, location: CGPoint(x: x, y: window.frame.height - y), modifierFlags: [],
                                               timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                               context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
                post(event)
                try? await Task.sleep(for: .milliseconds(30))
            }
            try? await Task.sleep(for: .milliseconds(400))
        }

        var isTyping: Bool { (window.firstResponder as? NSTextView)?.isEditable == true }

        func picture(_ name: String) {
            guard let directory = ProcessInfo.processInfo.environment["TCG_QUICK_ADD_LOOK_DIR"],
                  let view = window.contentView?.superview, let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: image)
            try? image.representation(using: .png, properties: [:])?.write(to: URL(filePath: directory).appending(path: "\(name).png"))
        }
    }

    /// The hint stands only beside a whole text. The widths are the field's room for text in a panel of 260 and 304 pt.
    @Test(arguments: [(168.0, "11", true), (212.0, "11", true), (168.0, "dockside lock-up", false),
                      (212.0, "dockside lock-up", false)])
    func theReturnHint(_ width: Double, _ text: String, _ shown: Bool) throws {
        let view = NSHostingView(rootView: QuickAddReturnHint(text: text).frame(width: width, height: 40))
        view.frame = CGRect(x: 0, y: 0, width: width, height: 40)
        view.layoutSubtreeIfNeeded()
        let image = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: image)
        let drawn = (0..<image.pixelsWide).contains { x in
            (0..<image.pixelsHigh).contains { y in (image.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.1 }
        }
        #expect(drawn == shown)
    }

    private func soon(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<60 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return condition()
    }

    private func model(_ game: String, category: Int, screen: String = "collection", user: String = #"{"version":1,"collection":[]}"#,
                       groups: Data? = nil) async throws -> AppModel {
        let root = tempRoot(), folder = AppPaths.userTestRoot(root)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(user.utf8).write(to: folder.appending(path: "\(game).json"))
        let none = Data(#"{"success":true,"errors":[],"results":[],"totalItems":0}"#.utf8)
        // The fixture's one real set; the others of its list have no cards.
        let catalog = FakeCatalog(groups: try fixture("groups-\(category).json"), products: none, category: category)
        await catalog.setBody(try fixture("products-\(category).json"), forGroup: category == 89 ? 24819 : 24815)
        let model = AppModel(options: LaunchOptions(arguments: ["app", "-store", root.path, "-game", game, "-screen", screen,
                                                                "-inspector", "NO"]),
                             catalogClient: catalog,
                             archiveClient: FakeArchive(files: [PriceDay.wanted(now: .now): "prices-2026-01-02.ppmd.7z"]),
                             fetcher: FakeFetcher(body: try fixture("cardinfo-sample.json")))
        await model.start()
        await model.waitForSetIndexes()
        return model
    }

    private static let twoRows = """
        {"version":1,"collection":[{"productID":721334,"finish":"Normal","count":2,"condition":"","name":"Dockside Lock-Up"},
         {"productID":721337,"finish":"Normal","count":1,"condition":"","name":"Kai'Sa, Rebel"}]}
        """

    private func owned(_ model: AppModel) -> [Int: Int] {
        Dictionary(model.library.rows(game: model.gameID).map { ($0.productID, $0.count) }, uniquingKeysWith: +)
    }

    /// Goal 1, with the keys alone. The window keeps its width, also at 900 pt with the sidebar.
    @Test func numbersAndEnter() async throws {
        let model = try await model("riftbound", category: 89, user: Self.twoRows)
        let host = Host(model, height: 450)
        defer { host.window.close() }
        try await Task.sleep(for: .seconds(1))
        host.picture("mac-0-collection")
        model.openQuickAdd()
        #expect(await soon { host.isTyping }, "the field does not have the keys")
        #expect(model.quickAdd.set == nil)
        host.picture("mac-1-open")
        model.quickAdd.choose(set: 24819)
        await model.quickAdd.waitForAnswer()
        await host.type("136")
        #expect(owned(model) == [721334: 3, 721337: 1])
        #expect(host.isTyping, "the field lost the keys after an add")
        await host.type("3x63")
        #expect(owned(model) == [721334: 3, 721337: 4])
        #expect(model.quickAdd.text == "")
        // What was typed before the add is not what Cmd-Z takes back.
        model.textUndo.mainWindowIsKey = true
        model.textUndo.canUndo = true
        #expect(model.undoTarget == .library)
        #expect(!QuickAddPanel.saysReturnAdds(model.quickAdd), "nothing is typed")
        await host.type("63", enter: false)
        try await Task.sleep(for: .milliseconds(500))
        #expect(QuickAddPanel.saysReturnAdds(model.quickAdd))
        host.picture("mac-2-added")
        #expect(host.window.frame.width == 900, "the window grew")
    }

    @Test func enterGoesIntoTheMatchesAndAgainAdds() async throws {
        let model = try await model("yu-gi-oh", category: 2)
        let host = Host(model)
        defer { host.window.close() }
        model.openQuickAdd()
        #expect(await soon { host.isTyping })
        model.quickAdd.choose(set: 24815)
        await model.quickAdd.waitForAnswer()
        await host.type("1", enter: false)
        await model.quickAdd.waitForAnswer()
        #expect(!QuickAddPanel.saysReturnAdds(model.quickAdd), "Enter would only go into the matches")
        await host.enter()
        #expect(QuickAddPanel.saysReturnAdds(model.quickAdd))
        #expect(owned(model).isEmpty)
        #expect(model.quickAdd.chosen == 719834 || model.quickAdd.chosen == 719835)
        let first = model.quickAdd.chosen
        // Enter held down.
        await host.enter(repeats: true)
        #expect(owned(model).isEmpty)
        await host.down()
        #expect(model.quickAdd.chosen != first, "the arrow did not move")
        #expect(host.isTyping)
        host.picture("mac-3-two-cards")
        await host.enter()
        #expect(owned(model) == [try #require([719834, 719835].first { $0 != first }): 1])
    }

    @Test func aNameAndEnter() async throws {
        let model = try await model("riftbound", category: 89)
        let host = Host(model)
        defer { host.window.close() }
        model.openQuickAdd()
        #expect(await soon { host.isTyping })
        await host.type("dockside lock-up")
        #expect(await soon { owned(model) == [721334: 1] })
    }

    /// Selecting a card opens Card; the command opens Quick Add beside the list on show, and on the Collection from a page.
    @Test func theTabs() async throws {
        let model = try await model("riftbound", category: 89, user: Self.twoRows)
        let host = Host(model)
        defer { host.window.close() }
        try await Task.sleep(for: .seconds(1))
        model.openQuickAdd()
        #expect(await soon { host.isTyping })
        await host.click(320, 260)
        #expect(model.inspectorTab == .card)
        host.picture("mac-4-card")
        model.openQuickAdd()
        #expect(await soon { host.isTyping }, "a selected card keeps the keys")
        // The same card again.
        await host.click(320, 260)
        #expect(model.inspectorTab == .card)
        model.screen = .forSale
        try await Task.sleep(for: .milliseconds(700))
        model.openQuickAdd()
        #expect(model.screen == .forSale)
        // Another list's panel takes no keys that nobody asked for.
        #expect(await soon { host.isTyping })
        host.window.makeFirstResponder(nil)
        model.screen = .wanted
        try await Task.sleep(for: .seconds(1))
        #expect(!model.inspectorsShown.isEmpty)
        #expect(!host.isTyping, "the new list's panel took the keys")
        model.screen = .sets
        try await Task.sleep(for: .milliseconds(700))
        model.openQuickAdd()
        #expect(model.screen == .collection)
        #expect(await soon { host.isTyping })
        model.quickAdd.text = "63"
        model.inspectorOpen = false
        #expect(model.quickAdd.text == "")
        #expect(model.inspectorTab == .card)
    }

    @Test func onACardsPageItOpensTheCollection() async throws {
        let model = try await model("riftbound", category: 89, user: Self.twoRows)
        model.inspectorOpen = true
        let host = Host(model)
        defer { host.window.close() }
        try await Task.sleep(for: .seconds(1))
        #expect(!model.inspectorsShown.isEmpty)
        model.screen = .allCards
        try await Task.sleep(for: .milliseconds(700))
        model.pendingCard = CardTarget(gameID: "riftbound", cardKey: "kai sa rebel", startProductID: 721337)
        #expect(await soon { !model.pagesShown.isEmpty }, "no page")
        model.openQuickAdd()
        #expect(model.screen == .collection)
        #expect(await soon { host.isTyping })
        #expect(await soon { model.pagesShown.isEmpty }, "the page is still counted")
        model.screen = .wanted
        try await Task.sleep(for: .milliseconds(700))
        model.openQuickAdd()
        #expect(model.screen == .wanted)
    }
}
#endif

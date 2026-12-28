#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TCGCollection2

/// What the suites that host real views in a window off the screen share.
@MainActor protocol HostTesting {}

/// Suites of their own, so that each can run alone; in one process their windows still come one after another: two that both
/// want the keys would take them from each other.
struct OneWindow: SuiteTrait, TestTrait, TestScoping {
    let isRecursive = true

    @MainActor private static var isTaken = false
    @MainActor private static var waiting: [CheckedContinuation<Void, Never>] = []

    func provideScope(for test: Test, testCase: Test.Case?, performing function: @concurrent @Sendable () async throws -> Void) async throws {
        guard testCase != nil else { return try await function() }
        await Self.take()
        do { try await function() } catch {
            await Self.release()
            throw error
        }
        await Self.release()
    }

    @MainActor private static func take() async {
        guard isTaken else { return isTaken = true }
        await withCheckedContinuation { waiting.append($0) }
    }

    @MainActor private static func release() {
        if waiting.isEmpty { isTaken = false } else { waiting.removeFirst().resume() }
    }
}

extension Trait where Self == OneWindow {
    static var oneWindow: Self { OneWindow() }
}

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
        await settle()
    }

    /// 400 ms in which the queue is emptied again and again: a list's row answers a click a moment after the release.
    private func settle() async {
        for _ in 0..<20 {
            pump()
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    /// The very first click of a process without its app is lost: one on the window's edge, which selects nothing. AppKit holds
    /// a press there back for half a second and delivers it after a later one: in the table it then took the selection of
    /// the test's next click away.
    func wake() async {
        await click(5, window.frame.height - 10)
        try? await Task.sleep(for: .milliseconds(600))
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

/// A list in its stack, as `RootView` puts it there: beside a sidebar (hidden here). Without the split view a pushed page
/// inherits the stack's environment, and the page tests below pass with the fault they are for.
struct HostStack<List: View>: View {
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

extension HostTesting {
    /// True as soon as `condition` holds, for 6 s at most.
    func soon(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<60 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return condition()
    }

    /// The model on the fixtures of one game, synced; `user` is its game file.
    func model(_ game: String, category: Int, screen: String, user: String, products: Data? = nil,
               eventFetcher: any DataFetching = NoNetwork()) async throws -> AppModel {
        let root = tempRoot()
        let folder = AppPaths.userTestRoot(root)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(user.utf8).write(to: folder.appending(path: "\(game).json"))
        let model = AppModel(options: LaunchOptions(arguments: ["app", "-store", root.path, "-game", game, "-screen", screen,
                                                                "-inspector", "NO"]),
                             catalogClient: FakeCatalog(groups: try fixture("groups-\(category).json"),
                                                        products: try products ?? fixture("products-\(category).json"), category: category),
                             archiveClient: FakeArchive(files: [:]), fetcher: FakeFetcher(body: try fixture("cardinfo-sample.json")), eventFetcher: eventFetcher)
        await model.start()
        return model
    }

    func stack(_ path: Binding<NavigationPath>, on screen: Screen, @ViewBuilder _ list: () -> some View) -> some View {
        HostStack(path: path, screen: screen, list: list)
    }

    func window(_ model: AppModel) -> Host { Host(RootView(), model: model, height: 450) }

    /// The sidebar's list, a table for AppKit.
    func sidebar(_ host: Host) -> NSTableView? {
        func table(in view: NSView) -> NSTableView? {
            (view as? NSTableView) ?? view.subviews.lazy.compactMap { table(in: $0) }.first
        }
        return host.window.contentView.flatMap { table(in: $0) }
    }

    func sidebarScreens(_ model: AppModel) -> [Screen] {
        let game = model.gameID
        return GameSections.sidebar(model.profile(of: game), game: game, decks: model.library.decks(game: game))
    }

    /// A screen's row in the sidebar's table: under the picker and a gap; the decks after another gap; All cards last.
    func sidebarRow(of screen: Screen, _ table: NSTableView, _ model: AppModel) -> Int? {
        guard let index = sidebarScreens(model).firstIndex(of: screen) else { return nil }
        return switch screen {
        case .allCards: table.numberOfRows - 1
        case .deck: index + 3
        default: index + 2
        }
    }

    func clickRow(_ screen: Screen, _ host: Host, _ model: AppModel) async {
        guard let table = sidebar(host), let row = sidebarRow(of: screen, table, model) else { return }
        table.scrollRowToVisible(row)
        let frame = table.convert(table.rect(ofRow: row), to: nil)
        await host.click(frame.midX, host.window.frame.height - frame.midY)
    }
}
#endif

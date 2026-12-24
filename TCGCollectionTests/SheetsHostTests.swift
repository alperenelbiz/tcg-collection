#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TCGCollection2

/// Every sheet as the window presents it, off the screen (`HostTesting`). `TEST_RUNNER_TCG_LOOK_DIR=<dir>` writes pictures.
@MainActor @Suite(.serialized, .oneWindow) struct SheetsHostTests: HostTesting {
    private static let kaisa = "kai sa rebel"
    /// Two active decks that want more copies of one card than are owned.
    private static let riftbound = """
        {"version":1,"collection":[{"productID":721337,"finish":"Normal","count":2,"condition":"","name":"Kai'Sa, Rebel"},
           {"productID":721334,"finish":"Foil","count":1,"condition":"","name":"Dockside Lock-Up"}],
         "decks":[{"id":"a","name":"Wind","format":"standard","active":true,"cards":
           [{"cardKey":"\(kaisa)","name":"Kai'Sa, Rebel","section":"main","count":2}]},
          {"id":"b","name":"Cheap","format":"standard","active":true,"cards":
           [{"cardKey":"\(kaisa)","name":"Kai'Sa, Rebel","section":"main","count":1}]}]}
        """
    private static let empty = #"{"version":1,"collection":[]}"#

    private struct Presenter<Content: View>: View {
        @ViewBuilder let content: Content
        var body: some View { Theme.ground.sheet(isPresented: .constant(true)) { content } }
    }

    private func riftboundModel() async throws -> AppModel {
        try await model("riftbound", category: 89, screen: "collection", user: Self.riftbound)
    }

    /// The sheet's window, laid out.
    private func present(_ name: String, _ model: AppModel, height: CGFloat = 800, @ViewBuilder _ sheet: () -> some View) async throws -> Host {
        // As in a window in front: the default button is white.
        let content = sheet().environment(model).environment(\.controlActiveState, .key)
        let host = Host(Presenter { content }, model: model, height: height)
        #expect(await soon { host.window.attachedSheet != nil })
        try await Task.sleep(for: .milliseconds(900))
        host.lookAtSheet(name)
        return host
    }

    /// On the screen, whose y runs upwards.
    private func frame(_ identifier: String, _ host: Host) throws -> CGRect {
        let element = try #require(host.accessible(identifier), "no \(identifier)")
        return try #require(element.value(forKey: "accessibilityFrame") as? CGRect)
    }

    /// The colour at a point of the screen, in the sheet.
    private func colour(at point: CGPoint, _ host: Host) throws -> NSColor {
        let sheet = try #require(host.window.attachedSheet), picture = try #require(host.sheetPicture())
        let scale = CGFloat(picture.pixelsWide) / sheet.frame.width
        return try #require(picture.colorAt(x: Int((point.x - sheet.frame.minX) * scale), y: Int((sheet.frame.maxY - point.y) * scale))?
            .usingColorSpace(.sRGB))
    }

    private func isColour(_ a: NSColor, _ b: Color) -> Bool {
        guard let b = NSColor(b).usingColorSpace(.sRGB) else { return false }
        return max(abs(a.redComponent - b.redComponent), abs(a.greenComponent - b.greenComponent), abs(a.blueComponent - b.blueComponent)) < 0.03
    }

    /// The sheet's ground just inside its left edge, and its buttons' height.
    private func check(_ host: Host, buttons: [String]) throws {
        let sheet = try #require(host.window.attachedSheet)
        let ground = try colour(at: CGPoint(x: sheet.frame.minX + 6, y: sheet.frame.midY), host)
        #expect(isColour(ground, Theme.surface), "the ground is \(ground)")
        for button in buttons {
            let frame = try frame(button, host)
            #expect(abs(frame.height - 28) < 0.6, "\(button): \(frame)")
            #expect(sheet.frame.contains(frame), "\(button) leaves the sheet")
        }
    }

    private func checkField(_ identifier: String, _ host: Host) throws {
        let frame = try frame(identifier, host)
        let fill = try colour(at: CGPoint(x: frame.maxX - 4, y: frame.midY), host)
        #expect(isColour(fill, Theme.field), "\(identifier) is \(fill)")
    }

    @Test func newDeck() async throws {
        let model = try await model("magic-the-gathering", category: 1, screen: "collection", user: Self.empty)
        let host = try await present("new-deck", model) { NewDeckSheet(gameID: "magic-the-gathering", deckNames: []) }
        defer { host.closeSheet() }
        try check(host, buttons: ["new-deck-cancel", "new-deck-create", "new-deck-paste"])
        try checkField("new-deck-name", host)
    }

    @Test func rename() async throws {
        let model = try await riftboundModel()
        let host = try await present("rename", model) { RenameDeckSheet(gameID: "riftbound", deckID: "a", name: "Wind") }
        defer { host.closeSheet() }
        try check(host, buttons: ["deck-rename-cancel", "deck-rename-save"])
        try checkField("deck-rename-field", host)
    }

    @Test func export() async throws {
        let model = try await riftboundModel()
        let deck = try #require(model.library.deck(game: "riftbound", id: "a"))
        let text = DeckExport.text(deck, format: try #require(Games.game("riftbound")?.formats.first))
        let host = try await present("export", model) { DeckExportSheet(deckName: "Wind", text: text) }
        defer { host.closeSheet() }
        try check(host, buttons: ["deck-export-copy", "deck-export-done"])
    }

    @Test func paste() async throws {
        let model = try await riftboundModel()
        model.pasteDeck(into: nil, name: "Pasted", format: "standard",
                        text: "Main Deck:\n3 Dockside Lock-Up\n2 Kai'Sa, Rebl\n1 Calm Rune\n0 Calm Rune\nnot a card line\n")
        let paste = try #require(model.pasting)
        let host = try await present("paste-text", model) { PasteDeckSheet(paste: paste) }
        defer { host.closeSheet() }
        try check(host, buttons: ["paste-cancel", "paste-read"])
        try checkField("paste-name", host)
        paste.startRead()
        #expect(await soon { paste.step == .table })
        try await Task.sleep(for: .milliseconds(500))
        host.lookAtSheet("paste-table")
        try check(host, buttons: ["paste-cancel", "paste-back", "paste-apply"])
    }

    @Test func importing() async throws {
        let model = try await riftboundModel()
        let file = tempRoot().appending(path: "export.csv")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fixture("collection-mixed.csv").write(to: file)
        await model.importCSV(from: file)
        let importing = try #require(model.importing)
        let host = try await present("import", model) { ImportSheet(importModel: importing) }
        defer { host.closeSheet() }
        try check(host, buttons: ["import-cancel", "import-apply"])
    }

    @Test func sharing() async throws {
        let model = try await riftboundModel()
        let decks = model.library.decks(game: "riftbound")
        let needs = DeckNeeds.needs(decks: decks, sharing: [:], owned: { _ in 2 }, isBasic: { _ in false })
        let host = try await present("sharing", model) { SharingSheet(gameID: "riftbound", needs: Array(needs.values)) }
        defer { host.closeSheet() }
        try check(host, buttons: ["sharing-cancel", "sharing-done", "sharing-share-all", "sharing-buy-all"])
    }

    @Test func folder() async throws {
        let model = try await riftboundModel()
        let host = try await present("folder", model) { UserFolderSheet() }
        defer { host.closeSheet() }
        try check(host, buttons: ["user-folder-choose"])
    }

    @Test func firstRun() async throws {
        let model = try await riftboundModel()
        let host = try await present("first-run", model) { OnboardingSheet() }
        defer { host.closeSheet() }
        try check(host, buttons: ["onboarding-continue"])
    }

    @Test func settings() async throws {
        let model = try await riftboundModel()
        let host = Host(GamesSettingsPane(), model: model, height: 300)
        defer { host.window.close() }
        try await Task.sleep(for: .milliseconds(700))
        host.look("settings")
        #expect(try frame("settings-games", host).width == Theme.settingsWidth)
    }

    @Test(arguments: ["collection", "wanted", "for-sale", "sets", "deck:e"]) func emptyScreen(screen: String) async throws {
        let user = #"{"version":1,"collection":[],"decks":[{"id":"e","name":"Empty","format":"standard","active":false,"cards":[]}]}"#
        let model = try await model("riftbound", category: 89, screen: screen, user: user)
        let host = window(model)
        defer { host.window.close() }
        try await Task.sleep(for: .milliseconds(1500))
        host.look("empty-\(screen.prefix(4))")
        if screen == "collection" {
            for id in ["collection-empty-quick-add", "collection-empty-import"] { #expect(abs(try frame(id, host).height - 28) < 0.6, "\(id)") }
            #expect(host.accessible("collection-search-catalog") != nil)
        }
    }
}

extension Host {
    /// A window closed under its sheet keeps it: every later test would find a dialog open (`AppModel.dialogIsOpen`).
    func closeSheet() {
        if let sheet = window.attachedSheet { window.endSheet(sheet); sheet.orderOut(nil) }
        window.close()
    }

    func sheetPicture() -> NSBitmapImageRep? {
        guard let view = window.attachedSheet?.contentView?.superview, let picture = view.bitmapImageRepForCachingDisplay(in: view.bounds)
        else { return nil }
        view.cacheDisplay(in: view.bounds, to: picture)
        return picture
    }

    func lookAtSheet(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["TCG_LOOK_DIR"], let picture = sheetPicture() else { return }
        try? picture.representation(using: .png, properties: [:])?.write(to: URL(filePath: dir).appending(path: "\(name).png"))
    }
}
#endif

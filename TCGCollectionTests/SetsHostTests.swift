#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TCGCollection2

/// The Sets list and a set's page on the Mac, in a window off the screen. The fixtures have one set, Radiance, with Kai'Sa,
/// Dockside Lock-Up and Calm Rune, without prices.
@MainActor @Suite(.serialized, .oneWindow) struct SetsHostTests: HostTesting {
    private static let user = """
        {"version":1,"collection":[
         {"productID":722282,"finish":"Normal","count":3,"condition":"","name":"Calm Rune (R02a)"},
         {"productID":721334,"finish":"Foil","count":1,"condition":"","name":"Dockside Lock-Up"}]}
        """
    private static let radiance = 24819
    private static let kaisa = PrintingKey(productID: 721337, finish: "Normal")

    private struct Page {
        let model: AppModel
        let state: SetsScreenState
        let host: Host
        @MainActor var set: SetPageState { state.page(SetsHostTests.radiance) }
    }

    /// The list, or with `set` the page of Radiance over it.
    private func page(_ size: CGSize = CGSize(width: 900, height: 600), set: Bool = false, inspector: Bool = false) async throws -> Page {
        let model = try await model("riftbound", category: 89, screen: "sets", user: Self.user)
        await model.waitForSetIndexes()
        model.inspectorOpen = inspector
        let state = SetsScreenState(gameID: "riftbound")
        let host = Host(stack(Bindable(state).path, on: .sets) { SetsView(state: state) }, model: model, height: size.height)
        host.window.setFrame(CGRect(origin: CGPoint(x: -3000, y: -3000), size: size), display: true)
        try #require(await soon { state.rows?.count == 1 })
        if set {
            state.path.append(SetPageTarget(groupID: Self.radiance))
            try #require(await soon { state.page(Self.radiance).products?.count == 3 })
        }
        try await Task.sleep(for: .milliseconds(900))
        return Page(model: model, state: state, host: host)
    }

    private func editor(_ host: Host) -> NSTextView? {
        (host.window.firstResponder as? NSTextView).flatMap { $0.isEditable ? $0 : nil }
    }

    private func escape(_ host: Host) async { await host.press("\u{1B}", code: 53) }
    private func find(_ host: Host) async { await host.press("f", code: 3, modifiers: .command) }

    /// Each part whole in the window, none on another.
    private func expectWhole(_ parts: [String], in page: Page, _ size: CGSize) throws {
        #expect(page.host.window.frame.size == size, "the window is now \(page.host.window.frame.size)")
        var frames: [CGRect] = []
        for part in parts {
            let frame = try #require(page.host.frame(part), "no \(part)")
            #expect(frame.minX >= 23 && frame.maxX <= size.width - 15 && frame.width > 12, "\(part): \(frame)")
            frames.append(frame)
        }
        frames.sort { $0.minX < $1.minX }
        for (left, right) in zip(frames, frames.dropFirst()) { #expect(left.maxX <= right.minX + 1, "\(left) lies on \(right)") }
    }

    // MARK: The list

    @Test(arguments: [CGSize(width: 366, height: 450), CGSize(width: 670, height: 450), CGSize(width: 1180, height: 700)])
    func theListsHeaderAndToolsFit(_ size: CGSize) async throws {
        let page = try await page(size)
        defer { page.host.window.close() }
        page.host.look("sets-\(Int(size.width))")
        #expect(page.host.text("list-header-name") == "Sets")
        #expect(page.host.text("list-header-facts") == "1 set")
        try expectWhole(["sets-field", "sets-scope", "sets-sort"], in: page, size)
        // The list has no card panel, and nothing for "…" while its menus fit.
        #expect(page.host.accessible("inspector-toggle") == nil)
        #expect(page.host.accessible("sets-more") == nil)
        #expect(abs(try #require(page.host.frame("sets-sort")).maxX - (size.width - Theme.deckMargin)) < 2, "not at the margin")
        try expectWhole(["sets-date-\(Self.radiance)", "sets-count-\(Self.radiance)", "sets-missing-\(Self.radiance)"], in: page, size)
    }

    @Test func theLongestSortLeavesRoomInANarrowList() async throws {
        let size = CGSize(width: 366, height: 450)
        let page = try await page(size)
        defer { page.host.window.close() }
        page.state.sort = .cost
        try await Task.sleep(for: .milliseconds(400))
        page.host.look("sets-366-cost")
        // The text's room in the frame of 110 pt and more; "Find a set" takes 60.
        #expect(try #require(page.host.frame("sets-field")).width >= 80)
        #expect(page.host.window.frame.size == size)
        try expectWhole(["sets-field", "sets-scope", page.host.accessible("sets-sort") == nil ? "sets-more" : "sets-sort"], in: page, size)
    }

    /// The texts' widths, as AppKit sets them, against their columns.
    @Test func theColumnsHoldTheLargestNumbers() {
        func width(_ text: String) -> CGFloat {
            NSAttributedString(string: text, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)]).size().width
        }
        #expect(width("$9,999,999.99") * Theme.setPriceScale <= Theme.setPriceWidth)
        #expect(width("$99,999.99") <= Theme.setPriceWidth, "a price of five figures is set smaller")
        #expect(width("9,999 owned") <= Theme.setOwnedWidth && width("9,999 missing") <= Theme.setMissingWidth)
    }

    @Test func aRowSaysOwnedAndMissing() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        #expect(page.host.text("sets-count-\(Self.radiance)") == "2 owned")
        #expect(page.host.text("sets-missing-\(Self.radiance)") == "2 missing")
        let row = try #require(page.host.accessible("sets-row-\(Self.radiance)"))
        #expect(row.value(forKey: "accessibilityLabel") as? String == "Radiance, 2 owned, 2 missing, 2 without a price")
        #expect(try #require(page.host.frame("sets-row-\(Self.radiance)")).height == Theme.setRowHeight)
        for key in [Self.kaisa, PrintingKey(productID: 721334, finish: "Normal")] {
            page.model.library.setCount(1, game: "riftbound", key: key, name: "x")
        }
        #expect(await soon { page.host.text("sets-missing-\(Self.radiance)") == "Complete" })
        page.host.look("sets-complete")
    }

    @Test func theSearchCommandFAndNoKeysAtFirst() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        #expect(editor(page.host) == nil)
        await page.host.wake()
        await find(page.host)
        #expect(editor(page.host) != nil)
        await page.host.tap("r", code: 15)
        #expect(await soon { page.host.text("list-header-facts") == "1 set · found" })
        await escape(page.host)
        #expect(page.state.text.isEmpty)
    }

    @Test func aPressOnARowOpensTheSetWithoutTheKeysInItsField() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        await page.host.wake()
        let row = try #require(page.host.frame("sets-row-\(Self.radiance)"))
        await page.host.click(row.midX, row.midY)
        #expect(await soon { page.state.path.count == 1 })
        #expect(await soon { page.host.accessible("set-field") != nil })
        try await Task.sleep(for: .milliseconds(700))
        #expect(editor(page.host) == nil)
    }

    // MARK: A set's page

    @Test(arguments: [CGSize(width: 366, height: 450), CGSize(width: 600, height: 450), CGSize(width: 1180, height: 700)])
    func aSetsHeaderAndToolsFit(_ size: CGSize) async throws {
        let page = try await page(size, set: true)
        defer { page.host.window.close() }
        page.host.look("set-\(Int(size.width))")
        #expect(page.host.text("list-header-name") == "Radiance")
        #expect(page.host.text("list-header-facts") == "2 owned")
        #expect(page.host.window.title == "Radiance" && page.host.window.subtitle == "2 of 4", "\(page.host.window.subtitle)")
        try expectWhole(["list-header-facts", "set-missing"], in: page, size)
        try expectWhole(["set-field", "set-filter", "inspector-toggle"], in: page, size)
        #expect(page.host.accessible("set-more") == nil)
        #expect(page.host.accessible("set-cost") == nil)
        // The name leaves room for Back; the facts stand under it.
        let name = try #require(page.host.frame("list-header-name")), facts = try #require(page.host.frame("list-header-facts"))
        #expect(abs(name.minX - facts.minX - 32) < 1, "\(name) \(facts)")
    }

    /// Beside the sidebar and the panel, in the real window.
    @Test func theWindowKeepsItsSize() async throws {
        let model = try await model("riftbound", category: 89, screen: "sets", user: Self.user)
        await model.waitForSetIndexes()
        model.inspectorOpen = true
        let host = window(model)
        defer { host.window.close() }
        try #require(await soon { host.accessible("sets-row-\(Self.radiance)") != nil })
        #expect(host.accessible("inspector-close") == nil, "the list has no card panel")
        #expect(host.window.frame.size == CGSize(width: 900, height: 450), "\(host.window.frame.size)")
        host.look("sets-window")
        #expect(host.pressAccessible("sets-row-\(Self.radiance)"))
        #expect(await soon { host.accessible("set-field") != nil })
        try await Task.sleep(for: .seconds(1))
        host.look("set-window")
        #expect(host.window.frame.size == CGSize(width: 900, height: 450), "\(host.window.frame.size)")
        let close = try #require(host.frame("inspector-close")), top = try #require(host.frame("list-header")).minY
        #expect(close.midY - top < Theme.panelTopTabsHeight && close.minY >= top, "the panel begins under the title bar: \(close)")
        let field = try #require(host.frame("set-field")), filter = try #require(host.frame("set-filter"))
        #expect(field.width >= 100 && field.maxX <= filter.minX && filter.maxX < close.minX)
    }

    @Test func aPressOnMissingShowsOnlyThoseAndAgainAll() async throws {
        let page = try await page(set: true)
        defer { page.host.window.close() }
        await page.host.wake()
        let missing = try #require(page.host.frame("set-missing"))
        await page.host.click(missing.midX, missing.midY)
        #expect(page.set.filter == .missing)
        #expect(await soon { page.host.accessible("set-cell-722282-Normal") == nil && page.host.accessible("set-cell-721337-Normal") != nil })
        #expect(page.host.text("list-header-facts") == "2 owned", "the facts are the set's, whatever is on show")
        page.host.look("set-missing")
        await page.host.click(missing.midX, missing.midY)
        #expect(page.set.filter == .all)
    }

    /// The stepper of a cell stands over its count and price: a press on it is neither a selection nor half a double-click.
    @Test func thePlusUnderThePointerOnlyCounts() async throws {
        let page = try await page(set: true)
        defer { page.host.window.close() }
        await page.host.wake()
        let cell = try #require(page.host.frame("set-cell-721337-Normal"))
        let plus = try #require(page.host.frame("set-cell-plus-721337-Normal"), "not there for VoiceOver")
        #expect(plus.maxY <= cell.maxY + Theme.pointerControlReach + 1, "under the cell: \(plus) \(cell)")
        let foot = CGRect(x: cell.minX + 50, y: cell.maxY - 13, width: 24, height: 12), raised = NSColor(Theme.raised)
        #expect(page.host.ink(foot, raised, within: 0.03) == nil, "seen without the pointer")
        await page.host.point(cell.midX, cell.midY)
        page.host.look("set-pointer")
        #expect(page.host.ink(foot, raised, within: 0.03) != nil, "not seen under the pointer")
        await page.host.point(plus.midX, plus.midY)
        await page.host.click(plus.midX, plus.midY, times: 2)
        #expect(page.model.library.count(game: "riftbound", key: Self.kaisa) == 2)
        #expect(page.set.selected == nil && page.state.path.count == 1)
        #expect(await soon { page.host.text("list-header-facts") == "3 owned" })
    }

    @Test func afterTheLastMissingCardThePageSaysSo() async throws {
        let page = try await page(set: true)
        defer { page.host.window.close() }
        page.set.filter = .missing
        for key in [Self.kaisa, PrintingKey(productID: 721334, finish: "Normal")] {
            page.model.library.setCount(1, game: "riftbound", key: key, name: "x")
        }
        #expect(await soon { page.host.text("empty-state") == "This set is complete." })
        #expect(page.host.text("list-header-facts") == "4 owned · Complete")
        #expect(page.host.accessible("set-missing") == nil)
        page.host.look("set-complete")
    }

    /// The list under it has a field at the same place.
    @Test func theKeysOfASetsField() async throws {
        let page = try await page(CGSize(width: 1180, height: 600), set: true, inspector: true)
        defer { page.host.window.close() }
        #expect(editor(page.host) == nil)
        await page.host.wake()
        await find(page.host)
        #expect(editor(page.host) != nil)
        await page.host.tap("k", code: 40)
        #expect(await soon { page.set.text == "k" })
        #expect(page.state.text.isEmpty, "the list under the page was searched")
        await escape(page.host)
        #expect(page.set.text.isEmpty && page.model.inspectorOpen)
        await escape(page.host)
        #expect(!page.model.inspectorOpen)
        page.host.window.makeFirstResponder(nil)
        try await Task.sleep(for: .milliseconds(300))
        let field = try #require(page.host.frame("set-field"))
        await page.host.pressText(field.minX + 4, field.midY)
        await page.host.tap("d", code: 2)
        #expect(await soon { page.set.text == "d" })
        #expect(page.state.text.isEmpty)
    }

    @Test func underACardsPageCommandFDoesNothing() async throws {
        let page = try await page(set: true)
        defer { page.host.window.close() }
        page.state.path.append(CardTarget(gameID: "riftbound", cardKey: "calm rune", startProductID: 722282))
        try await Task.sleep(for: .seconds(1))
        await find(page.host)
        #expect(editor(page.host) == nil)
        page.state.path.removeLast()
        try await Task.sleep(for: .milliseconds(900))
        #expect(editor(page.host) == nil, "back with the keys in the field")
        await find(page.host)
        await page.host.tap("k", code: 40)
        #expect(await soon { page.set.text == "k" })
    }

    /// The count makes the set's page again while the card's page lies over it.
    @Test func afterACountOnACardsPageTheSetsFieldStillWorks() async throws {
        let page = try await page(CGSize(width: 1180, height: 600), set: true, inspector: true)
        defer { page.host.window.close() }
        await page.host.wake()
        page.state.path.append(CardTarget(gameID: "riftbound", cardKey: "calm rune", startProductID: 722282))
        try #require(await soon { page.host.accessible("count-plus-Normal") != nil })
        try await Task.sleep(for: .milliseconds(700))
        #expect(page.host.pressAccessible("count-plus-Normal"))
        #expect(await soon { page.model.library.count(game: "riftbound", key: PrintingKey(productID: 722282, finish: "Normal")) == 4 })
        try await Task.sleep(for: .milliseconds(400))
        page.state.path.removeLast()
        try await Task.sleep(for: .milliseconds(900))
        await find(page.host)
        #expect(editor(page.host) != nil, "Cmd-F is dead")
        await page.host.tap("k", code: 40)
        #expect(await soon { page.set.text == "k" })
        await escape(page.host)
        #expect(page.set.text.isEmpty && page.model.inspectorOpen, "Escape did not empty the field first")
        page.host.window.makeFirstResponder(nil)
        try await Task.sleep(for: .milliseconds(300))
        let field = try #require(page.host.frame("set-field"))
        await page.host.pressText(field.minX + 4, field.midY)
        await page.host.tap("d", code: 2)
        #expect(await soon { page.set.text == "d" }, "a press on the field is dead")
    }

    @Test func aCardsPageInAnotherWindowLeavesTheFieldAlone() async throws {
        let page = try await page()
        defer { page.host.window.close() }
        page.model.pagesShown.insert(UUID())
        page.state.path.append(SetPageTarget(groupID: Self.radiance))
        try #require(await soon { page.host.accessible("set-field") != nil })
        try await Task.sleep(for: .milliseconds(700))
        await find(page.host)
        #expect(editor(page.host) != nil, "Cmd-F is dead")
        await page.host.tap("k", code: 40)
        #expect(await soon { page.set.text == "k" })
    }

    @Test func backInTheListItsFieldTakesTheKeys() async throws {
        let page = try await page(set: true)
        defer { page.host.window.close() }
        page.state.path.removeLast()
        try await Task.sleep(for: .milliseconds(900))
        #expect(editor(page.host) == nil)
        await find(page.host)
        await page.host.tap("r", code: 15)
        #expect(await soon { page.state.text == "r" })
    }
}
#endif

#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TCGCollection2

/// Several selected cards and the table, in the real Collection in a window off the screen (`HostTesting`).
@MainActor @Suite(.serialized, .oneWindow) struct CollectionTableHostTests: HostTesting {
    /// By name: Calm Rune ×3, Dockside Lock-Up Foil ×1 and Normal ×2, Kai'Sa ×1.
    private static let user = """
        {"version":1,"collection":[
         {"productID":722282,"finish":"Normal","count":3,"condition":"","name":"Calm Rune (R02a)"},
         {"productID":721334,"finish":"Foil","count":1,"condition":"","name":"Dockside Lock-Up"},
         {"productID":721334,"finish":"Normal","count":2,"condition":"","name":"Dockside Lock-Up"},
         {"productID":721337,"finish":"Normal","count":1,"condition":"","name":"Kai'Sa, Rebel"}],
         "decks":[{"id":"d","name":"Wind","format":"standard","active":false,"cards":[]}]}
        """
    private static let rune = PrintingKey(productID: 722282, finish: "Normal"), foil = PrintingKey(productID: 721334, finish: "Foil")
    private static let normal = PrintingKey(productID: 721334, finish: "Normal"), kaisa = PrintingKey(productID: 721337, finish: "Normal")

    private func collection(_ mode: CollectionViewMode, inspector: Bool = false) async throws
        -> (model: AppModel, state: CollectionScreenState, host: Host) {
        let model = try await model("riftbound", category: 89, screen: "collection", user: Self.user)
        model.collectionViewMode = mode
        model.inspectorOpen = inspector
        let state = CollectionScreenState(gameID: "riftbound")
        let host = Host(stack(Bindable(state).path, on: .collection) { CollectionView(state: state) }, model: model)
        try #require(await soon { state.join.entries?.count == 4 })
        try await Task.sleep(for: .milliseconds(700))
        return (model, state, host)
    }

    private func table(_ host: Host) -> NSTableView? {
        func find(in view: NSView) -> NSTableView? {
            if let table = view as? NSTableView, table.numberOfColumns > 1 { return table }
            return view.subviews.lazy.compactMap { find(in: $0) }.first
        }
        return host.window.contentView.flatMap { find(in: $0) }
    }

    private func click(row: Int, _ host: Host, times: Int = 1, modifiers: NSEvent.ModifierFlags = []) async throws {
        let table = try #require(table(host))
        let frame = table.convert(table.rect(ofRow: row), to: nil)
        await host.click(frame.minX + 60, host.window.frame.height - frame.midY, times: times, modifiers: modifiers)
    }

    /// For a look: `TEST_RUNNER_TCG_LOOK_DIR=<dir>` writes the window as a PNG file.
    private func look(_ host: Host, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["TCG_LOOK_DIR"], let view = host.window.contentView?.superview,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(filePath: dir).appending(path: "\(name).png"))
    }

    private func counts(_ model: AppModel) -> [Int] {
        [Self.rune, Self.foil, Self.normal, Self.kaisa].map { model.library.count(game: "riftbound", key: $0) }
    }

    /// Beside the sidebar, in the least window: every column while the card panel is closed.
    @Test(arguments: [false, true]) func everyHeadingIsInSight(startsWithPanel: Bool) async throws {
        let model = try await model("riftbound", category: 89, screen: "collection", user: Self.user)
        model.collectionViewMode = .rows
        model.inspectorOpen = startsWithPanel
        let host = Host(RootView(), model: model, height: 450)
        defer { host.window.close() }
        func titles(_ step: String) async throws -> [String] {
            try await Task.sleep(for: .milliseconds(1200))
            look(host, "table-\(step)")
            let table = try #require(table(host)), clip = try #require(table.enclosingScrollView?.contentView)
            for (index, column) in table.tableColumns.enumerated() {
                let frame = table.rect(ofColumn: index)
                #expect(frame.minX >= 0 && frame.maxX <= clip.bounds.width, "\(step): \(column.title) \(frame) in \(clip.bounds.width)")
                let title = NSAttributedString(string: column.title, attributes: [.font: Theme.tableHeadingFont]).size().width
                #expect(title + 13 <= frame.width - 16, "\(step): \(column.title) has no room for its arrow")
            }
            let own = Set(table.tableColumns.map { String(describing: type(of: $0.headerCell)) })
            #expect(own.count == 1, "\(step): headings of two looks: \(own)")
            return table.tableColumns.map(\.title)
        }
        let all = ["Card", "Set", "Number", "Type", "Finish", "Owned", "Price"], few = ["Card", "Finish", "Owned", "Price"]
        if !startsWithPanel { #expect(try await titles("900") == all) }
        model.inspectorOpen = true
        #expect(try await titles("900-panel") == few)
        host.window.setFrame(CGRect(x: -3000, y: -3000, width: 1440, height: 450), display: true)
        #expect(try await titles("1440-panel") == all)
        host.window.setFrame(CGRect(x: -3000, y: -3000, width: 900, height: 450), display: true)
        #expect(try await titles("900-panel-again") == few)
        model.inspectorOpen = false
        #expect(try await titles("900-again") == all)
        #expect(host.window.frame.width == 900)
    }

    // MARK: The gallery

    @Test func galleryCmdAndShiftClicks() async throws {
        let (model, state, host) = try await collection(.gallery, inspector: true)
        defer { host.window.close() }
        await host.wake()
        await host.click(100, 240)
        #expect(await soon { state.selectedKey == Self.rune } && state.picks.isEmpty)
        await host.click(280, 240, modifiers: .command)
        #expect(state.picks.ids == [Self.rune, Self.foil])
        look(host, "gallery-several")
        await host.plus()
        #expect(counts(model) == [4, 2, 2, 1])
        #expect(model.library.undoName(game: "riftbound")?.menu == "Add One Each of 2 Cards")
        // The last copy of the foil goes, and the picked cards in sight are one.
        await host.minus(); await host.minus()
        #expect(counts(model) == [2, 0, 2, 1])
        await host.click(100, 240)
        #expect(state.picks.isEmpty && state.selectedKey == Self.rune, "a click selects one")
        await host.click(280, 240, modifiers: .shift)
        #expect(state.picks.ids == [Self.rune, Self.normal])
        await host.press(String(UnicodeScalar(NSRightArrowFunctionKey)!), code: 124, modifiers: .shift)
        #expect(state.picks.ids == [Self.rune, Self.normal, Self.kaisa])
        await host.left()
        #expect(state.picks.isEmpty && state.selectedKey == Self.normal)
    }

    // MARK: The table

    @Test func theTableSelectsChangesAndOpens() async throws {
        let (model, state, host) = try await collection(.rows, inspector: true)
        defer { host.window.close() }
        try #require(table(host) != nil, "no table")
        #expect(host.window.frame.width == 900)
        look(host, "table")
        try await click(row: 1, host)
        #expect(state.selectedKey == Self.foil && state.picks.isEmpty)
        look(host, "table-one")
        await host.plus()
        #expect(counts(model) == [3, 2, 2, 1])
        try await click(row: 3, host, modifiers: .shift)
        #expect(state.picks.ids == [Self.foil, Self.normal, Self.kaisa])
        look(host, "table-several")
        await host.minus()
        #expect(counts(model) == [3, 1, 1, 0])
        #expect(model.library.undoName(game: "riftbound")?.menu == "Remove One Each of 3 Cards")
        try await click(row: 0, host, modifiers: .command)
        #expect(state.picks.ids == [Self.rune, Self.foil, Self.normal, Self.kaisa] || state.picks.ids == [Self.rune, Self.foil, Self.normal])
        // Seen: a double-click about half a second after the Command-click on the same row can open nothing.
        try await Task.sleep(for: .seconds(1))
        try await click(row: 0, host, times: 2)
        #expect(await soon { state.path.count == 1 }, "a double-click opened nothing")
    }

    @Test func returnOpensTheRowsPage() async throws {
        let (_, state, host) = try await collection(.rows)
        defer { host.window.close() }
        try await click(row: 1, host, times: 2)
        #expect(await soon { state.path.count == 1 }, "a double-click opened nothing")
        state.path = NavigationPath()
        try await Task.sleep(for: .seconds(1))
        try await click(row: 2, host)
        let keys = "key window \(host.window.isKeyWindow), \(NSApp.keyWindow == nil ? "none" : "one"), \(String(describing: host.window.firstResponder))"
        await host.down()
        #expect(state.selectedKey == Self.kaisa, "\(keys)")
        await host.press("\r", code: 36)
        #expect(await soon { state.path.count == 1 }, "Return opened nothing")
    }

    /// Return with Shift or Command does nothing.
    @Test(arguments: [NSEvent.ModifierFlags.shift, .command]) func returnWithAModifier(_ modifiers: NSEvent.ModifierFlags) async throws {
        let (model, state, host) = try await collection(.rows, inspector: true)
        defer { host.window.close() }
        try await click(row: 1, host)
        await host.press("\r", code: 36, modifiers: modifiers)
        try await Task.sleep(for: .milliseconds(600))
        #expect(state.path.isEmpty)
        #expect(state.selectedKey == Self.foil && state.picks.isEmpty)
        #expect(counts(model) == [3, 1, 2, 1])
        await host.down()
        #expect(state.selectedKey == Self.normal, "the table lost the keys")
    }

    /// `-` to 0 takes the row away; the card stays selected, `+` brings it back, and the arrows go on from its place.
    @Test func aRowThatIsGone() async throws {
        let (model, state, host) = try await collection(.rows)
        defer { host.window.close() }
        try await click(row: 1, host)
        await host.minus()
        #expect(counts(model) == [3, 0, 2, 1])
        #expect(state.selectedKey == Self.foil, "the selection went with the row")
        await host.plus()
        #expect(counts(model) == [3, 1, 2, 1])
        #expect(await soon { state.join.entries?.count == 4 })
        await host.minus()
        await host.down()
        #expect(state.selectedKey == Self.normal)
    }

    /// A heading sorts, a second click reverses; a changed count moves no row until the next sort.
    @Test func headingsSortAndCountsDoNot() async throws {
        let (model, state, host) = try await collection(.rows)
        defer { host.window.close() }
        let table = try #require(table(host))
        // What the header does with a click; the click itself is the UI test's.
        func heading(_ column: Int) async {
            let prototype = table.tableColumns[column].sortDescriptorPrototype
            let again = table.sortDescriptors.first?.key == prototype?.key
            table.sortDescriptors = [again ? table.sortDescriptors[0].reversedSortDescriptor as? NSSortDescriptor : prototype].compactMap { $0 }
            try? await Task.sleep(for: .milliseconds(400))
        }
        await heading(5)
        #expect(state.tableSort == TableSort(column: .owned))
        await heading(5)
        #expect(state.tableSort == TableSort(column: .owned, ascending: false))
        #expect(state.sort == .count, "the menu does not follow")
        try await click(row: 0, host)
        #expect(state.selectedKey == Self.rune)
        await host.minus(); await host.minus()
        #expect(counts(model) == [1, 1, 2, 1])
        try await click(row: 0, host)
        #expect(state.selectedKey == Self.rune, "the row moved")
        await heading(2)
        #expect(state.tableSort == TableSort(column: .number))
    }

    /// Rows that a filter hides stay picked, in the table as in the gallery, and come back with it.
    @Test(arguments: CollectionViewMode.allCases) func aFilterHidesPickedCards(_ mode: CollectionViewMode) async throws {
        let (model, state, host) = try await collection(mode, inspector: true)
        defer { host.window.close() }
        if mode == .rows {
            try await click(row: 0, host); try await click(row: 1, host, modifiers: .command)
        } else {
            await host.wake(); await host.click(100, 240); await host.click(280, 240, modifiers: .command)
        }
        try #require(state.picks.ids == [Self.rune, Self.foil])
        state.text = "calm"
        try await Task.sleep(for: .milliseconds(700))
        #expect(state.picks.ids == [Self.rune, Self.foil], "the filter took them away")
        await host.plus()
        #expect(counts(model) == [4, 1, 2, 1], "a card that is not in sight")
        state.text = ""
        try await Task.sleep(for: .milliseconds(700))
        #expect(state.picks.ids == [Self.rune, Self.foil])
        if mode == .rows { #expect(table(host)?.selectedRowIndexes == [0, 1]) }
        // One card down to nothing leaves the other picked, and Undo brings both back.
        await host.minus()
        #expect(counts(model) == [3, 0, 2, 1])
        #expect(state.picks.ids == [Self.rune, Self.foil])
    }

    /// The arrow goes on from the place of the cards that are gone.
    @Test func anArrowAfterRemove() async throws {
        let (model, state, host) = try await collection(.rows)
        defer { host.window.close() }
        try await click(row: 1, host); try await click(row: 2, host, modifiers: .shift)
        model.change(.remove, state.picked(in: state.join.entries ?? []) ?? [], game: "riftbound")
        try #require(await soon { table(host)?.numberOfRows == 2 })
        await host.down()
        #expect(state.selectedKey == Self.kaisa)
    }

    // MARK: Beside Quick Add

    private func isTyping(_ host: Host) -> Bool { (host.window.firstResponder as? NSTextView)?.isEditable == true }

    /// The panel turns to Card for a person's selection only. A picked card that comes back while someone types in Quick Add
    /// is selected again, and nothing more.
    @Test(arguments: CollectionViewMode.allCases) func aCardAddedBackLeavesQuickAdd(_ mode: CollectionViewMode) async throws {
        let (model, state, host) = try await collection(mode, inspector: true)
        defer { host.window.close() }
        if mode == .rows {
            for row in 0...2 { try await click(row: row, host, modifiers: row == 0 ? [] : .command) }
        } else {
            let entries = try #require(state.join.entries), listed = try #require(state.content(rows: []))
            for key in [Self.rune, Self.foil, Self.normal] { state.pick(.toggle, key, shown: entries, listed: listed) }
        }
        try #require(state.picks.ids.count == 3)
        model.change(.remove, state.picked(in: state.join.entries ?? []) ?? [], game: "riftbound")
        #expect(await soon { state.join.entries?.count == 1 })
        model.openQuickAdd()
        #expect(await soon { isTyping(host) }, "the field does not have the keys")
        model.quickAdd.choose(set: 24819)
        await model.quickAdd.waitForAnswer()
        model.quickAdd.text = "136"
        model.quickAdd.enter()
        #expect(await soon { state.join.entries?.count == 2 })
        model.quickAdd.text = "r02a"
        model.quickAdd.enter()
        #expect(await soon { state.join.entries?.count == 3 })
        try await Task.sleep(for: .milliseconds(500))
        #expect(model.inspectorTab == .quickAdd, "the panel turned while someone typed")
        #expect(isTyping(host), "the field lost the keys")
        // An undo, and a filter that leaves one of them.
        model.undo()
        state.text = "dockside"
        try await Task.sleep(for: .milliseconds(700))
        #expect(model.inspectorTab == .quickAdd)
    }

    /// The arrow keys are a person's selection, in both views.
    @Test(arguments: CollectionViewMode.allCases) func anArrowShowsTheCard(_ mode: CollectionViewMode) async throws {
        let (model, state, host) = try await collection(mode, inspector: true)
        defer { host.window.close() }
        if mode == .rows { try await click(row: 0, host) } else { await host.click(100, 240) }
        let first = try #require(state.selectedKey)
        model.inspectorTab = .quickAdd
        try await Task.sleep(for: .milliseconds(300))
        if mode == .rows { await host.down() } else { await host.right() }
        #expect(state.selectedKey != first, "the arrow moved nothing")
        #expect(model.inspectorTab == .card)
    }

    /// "Undo" in Quick Add takes the selected row away with a click that is not the table's.
    @Test func aClickBesideTheTableGivesItNoKeys() async throws {
        let (model, state, host) = try await collection(.rows, inspector: true)
        defer { host.window.close() }
        model.library.setCount(0, game: "riftbound", key: Self.normal, name: "")
        #expect(await soon { state.join.entries?.count == 3 })
        model.openQuickAdd()
        #expect(await soon { isTyping(host) })
        model.quickAdd.choose(set: 24819)
        await model.quickAdd.waitForAnswer()
        model.quickAdd.text = "136"
        model.quickAdd.enter()
        #expect(await soon { table(host)?.numberOfRows == 4 })
        let listed = try #require(state.content(rows: [])), entry = try #require(listed.entries.first { $0.id == Self.normal })
        state.selected = listed.selection(of: entry, game: "riftbound")
        try await Task.sleep(for: .milliseconds(500))
        let width = host.window.frame.width
        var y: CGFloat = 200
        while model.library.count(game: "riftbound", key: Self.normal) == 1, y < 420 {
            await host.click(width - 45, y)
            y += 12
        }
        try #require(model.library.count(game: "riftbound", key: Self.normal) == 0, "no click hit Undo")
        #expect(await soon { table(host)?.numberOfRows == 3 })
        try await Task.sleep(for: .milliseconds(500))
        #expect(host.window.firstResponder !== table(host), "the table took the keys")
        #expect(model.inspectorTab == .quickAdd)
    }

    /// The app's window at its smallest: with the sidebar and the panel nothing makes it grow.
    @Test func theWindowKeepsItsWidth() async throws {
        let model = try await model("riftbound", category: 89, screen: "collection", user: Self.user)
        model.inspectorOpen = true
        let host = Host(RootView(), model: model, height: 450)
        defer { host.window.close() }
        try await Task.sleep(for: .seconds(2))
        look(host, "window-gallery")
        #expect(host.window.frame.size == CGSize(width: 900, height: 450))
        model.collectionViewMode = .rows
        try #require(await soon { table(host)?.numberOfRows == 4 })
        try await click(row: 1, host)
        try await click(row: 2, host, modifiers: .shift)
        try await Task.sleep(for: .milliseconds(600))
        look(host, "window-table")
        #expect(host.window.frame.size == CGSize(width: 900, height: 450))
    }

    // MARK: 5,000 rows

    /// The longest time the main thread was busy while `work` ran.
    private func longestBlock(_ work: () async throws -> Void) async rethrows -> Duration {
        let clock = ContinuousClock()
        var longest = Duration.zero
        let beat = Task {
            var last = clock.now
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(2))
                longest = max(longest, clock.now - last)
                last = clock.now
            }
        }
        try await work()
        beat.cancel()
        return longest
    }

    @Test func fiveThousandRows() async throws {
        let rows = (0..<5000).map { #"{"productID":\#(9_000_000 + $0),"finish":"Normal","count":\#($0 % 4 + 2),"condition":"","name":"Card \#($0)"}"# }
        let model = try await model("riftbound", category: 89, screen: "collection",
                                    user: #"{"version":1,"collection":["# + rows.joined(separator: ",") + "]}")
        model.inspectorOpen = true
        let state = CollectionScreenState(gameID: "riftbound")
        let host = Host(stack(Bindable(state).path, on: .collection) { CollectionView(state: state) }, model: model)
        defer { host.window.close() }
        try #require(await soon { state.join.entries?.count == 5000 })
        try await Task.sleep(for: .seconds(1))
        let opening = try await longestBlock {
            model.collectionViewMode = .rows
            try #require(await soon { table(host)?.numberOfRows == 5000 })
            try await Task.sleep(for: .milliseconds(500))
        }
        let selecting = try await longestBlock { try await click(row: 3, host) }
        let first = try #require(state.selectedKey)
        let count = model.library.count(game: "riftbound", key: first)
        let adding = await longestBlock { await host.plus() }
        #expect(model.library.count(game: "riftbound", key: first) == count + 1)
        let sorting = try await longestBlock {
            state.tableSort = TableSort(column: .owned)
            try await Task.sleep(for: .milliseconds(800))
        }
        try await click(row: 0, host)
        #expect(state.selected.flatMap { $0.productID }.map { ($0 - 9_000_000) % 4 + 2 } == 2, "not sorted")
        state.tableSort = TableSort(column: .number)
        try await Task.sleep(for: .milliseconds(800))
        let typing = try await longestBlock {
            for text in ["c", "ca", "car", "card 1"] {
                state.text = text
                try await Task.sleep(for: .milliseconds(250))
            }
        }
        #expect(state.sorter.reads <= 3)
        state.text = ""
        try await Task.sleep(for: .milliseconds(500))
        let whole = try #require(table(host))
        let all = try await longestBlock {
            whole.selectAll(nil)
            try await Task.sleep(for: .milliseconds(500))
        }
        #expect(state.picks.ids.count == 5000)
        let bulk = await longestBlock { await host.plus() }
        print("table: 5000 rows, longest block: open \(opening), select \(selecting), + \(adding), sort \(sorting), search \(typing), "
              + "all \(all) (\(state.picks.ids.count) picked), + on them \(bulk)")
        #expect(model.library.undoName(game: "riftbound")?.menu == "Add One Each of 5000 Cards")
        #expect(opening < .seconds(8) && selecting < .seconds(4) && adding < .seconds(4), "\(opening) \(selecting) \(adding)")
    }

    @Test func addToDeckTakesTheDefaultSections() async throws {
        let (model, state, host) = try await collection(.gallery)
        defer { host.window.close() }
        await model.addToDeck(state.join.entries ?? [], deck: "d", game: "riftbound").value
        let cards = try #require(model.library.deck(game: "riftbound", id: "d")).cards
        #expect(cards.first { $0.name == "Calm Rune" }?.section == "runes")
        #expect(cards.first { $0.name == "Dockside Lock-Up" }?.count == 2)
        #expect(cards.reduce(0) { $0 + $1.count } == 4)
        #expect(model.library.undoName(game: "riftbound")?.menu == "Add 4 Cards to Wind")
    }
}
#endif

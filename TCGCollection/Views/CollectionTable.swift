#if os(macOS)
import SwiftUI

/// The Collection as a table: a row per printing, sorted by its headings. Its own selection is the screen's
/// (`CollectionScreenState.selected` and `picks`), so a switch to the gallery keeps the selected cards.
struct CollectionTable: View {
    let rows: [CollectionEntry]
    let listed: CollectionContent
    /// The selected cards in sight when several are picked (`picked(in:)`).
    let picked: [CollectionEntry]?
    @Bindable var state: CollectionScreenState

    @Environment(AppModel.self) private var model
    @Environment(\.openCardPage) private var openCardPage
    /// Where the selected row stands, or stood last: a card counted down to 0 leaves the table, and the next arrow goes on
    /// from there.
    @State private var place = 0
    @State private var keys = TableKeys()
    @Environment(\.fieldLeft) private var fieldLeft

    var body: some View {
        GeometryReader { geometry in
            table(width: geometry.size.width - 2 * Theme.tableMargin)
        }
    }

    private func table(width: CGFloat) -> some View {
        let columns = TableColumns(width: width)
        return ScrollViewReader { reader in
            Table(rows, selection: selection, sortOrder: order) {
                TableColumn("Card", sortUsing: ColumnOrder(.card)) { entry in
                    // Given again: on macOS 27 the cell of a row that goes away draws once more without the table's
                    // environment, and a picture without the model stops the app.
                    CardColumnCell(entry: entry, state: state, keys: keys).environment(model)
                        .listRowSeparatorTint(Theme.rule)
                }
                    .width(min: TableColumns.least(.card), ideal: columns.start(.card))
                if columns.shows(.set) {
                    TableColumn("Set", sortUsing: ColumnOrder(.set)) { entry in
                        text(entry.setText).help(entry.setName)
                    }
                    .width(min: TableColumns.least(.set), ideal: columns.start(.set))
                }
                if columns.shows(.number) {
                    TableColumn("Number", sortUsing: ColumnOrder(.number)) { text($0.product?.number ?? "") }
                        .width(min: TableColumns.least(.number), ideal: columns.start(.number))
                        .alignment(.trailing)
                }
                if columns.shows(.type) {
                    TableColumn("Type", sortUsing: ColumnOrder(.type)) { text($0.typeText) }
                        .width(min: TableColumns.least(.type), ideal: columns.start(.type))
                }
                TableColumn("Finish", sortUsing: ColumnOrder(.finish)) { text($0.row.finish) }
                    .width(min: TableColumns.least(.finish), ideal: columns.start(.finish))
                TableColumn("Owned", sortUsing: ColumnOrder(.owned)) { value(String($0.row.count)) }
                    .width(min: TableColumns.least(.owned), ideal: columns.start(.owned))
                    .alignment(.trailing)
                TableColumn("Price", sortUsing: ColumnOrder(.price)) { text(CardFacts.priceText($0.price), Theme.faint).monospacedDigit() }
                    .width(min: TableColumns.least(.price), ideal: columns.start(.price))
                    .alignment(.trailing)
            }
            .tableStyle(.inset(alternatesRowBackgrounds: false))
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, Theme.tableRowHeight)
            // The first column stands under the page's title.
            .padding(.horizontal, Theme.tableMargin)
            .padding(.top, Theme.deckListTop)
            .contextMenu(forSelectionType: PrintingKey.self) { keys in
                BulkMenu(model: model, cards: SelectedCards(gameID: state.gameID, entries: rows.filter {
                    keys.contains($0.id) && listed.link(for: $0) != .none
                }))
            } primaryAction: { keys in
                // Of several, the one touched last.
                let key = PickedCards.lead(of: keys, selected: state.selectedKey, shown: rows.map(\.id))
                // With them a click changes the selection and opens nothing, as in the gallery.
                guard NSApp.currentEvent?.modifierFlags.isDisjoint(with: [.command, .shift]) != false else { return }
                if let entry = rows.first(where: { $0.id == key }),
                   let selection = listed.selection(of: entry, game: state.gameID) {
                    open(selection.page)
                }
            }
            .onKeyPress(phases: [.down, .repeat]) { press in handle(press, reader: reader) }
            .onChange(of: rows.firstIndex { $0.id == state.selectedKey }, initial: true) { _, index in
                if let index { place = index }
            }
            .onAppear { if let key = state.selectedKey { reader.scrollTo(key) } }
            // A press on the selected row, which changes no selection.
            .background {
                TablePresses(keys: keys) { row in
                    if state.picks.isEmpty, rows.indices.contains(row), rows[row].id == state.selectedKey { openCard() }
                }
            }
            // A column that comes back has the system's heading, and AppKit does not always fit the others when one goes or
            // comes: at once, and when the panel stands still.
            .task(id: width) {
                keys.table?.quieted()
                keys.fit(columns)
                guard (try? await Task.sleep(for: .milliseconds(120))) != nil else { return }
                keys.table?.quieted()
                keys.fit(columns)
            }
            .onChange(of: fieldLeft) { if state.selectedKey != nil { Task { keys.take() } } }
            // Back from a card's page: Return and the arrows go on where they were.
            .onChange(of: state.path.isEmpty) { _, isRoot in
                if isRoot, state.selectedKey != nil { Task { keys.take() } }
            }
        }
    }

    /// The arrows, Shift with them and Return are the table's own, but for an arrow from a row that is gone.
    private func handle(_ press: KeyPress, reader: ScrollViewProxy) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        switch press.key {
        case .downArrow, .upArrow:
            guard let key = state.selectedKey, !rows.contains(where: { $0.id == key || state.picks.ids.contains($0.id) }),
                  let index = GridMove.index(fromLost: place, count: rows.count, press.key == .downArrow ? .down : .up),
                  let found = listed.selection(of: rows[index], game: state.gameID) else { return .ignored }
            state.selected = found
            model.inspectorTab = .card
            reader.scrollTo(rows[index].id)
            return .handled
        default:
            switch press.typed {
            case "+": return changeOwned(by: 1)
            case "-": return changeOwned(by: -1)
            default: return .ignored
            }
        }
    }

    private func changeOwned(by delta: Int) -> KeyPress.Result {
        if state.changeAll(by: delta, picked: picked, model: model) { return .handled }
        guard let selected = state.selected, let key = state.selectedKey else { return .ignored }
        model.library.addCopies(delta, game: state.gameID, key: key, name: selected.savedName)
        return .handled
    }

    private func openCard() {
        let page = state.selected?.page
        model.openCard(state.selected) { modifiers in
            // With them the table's own second click changes nothing.
            if let page, modifiers.isDisjoint(with: [.command, .shift]) { open(page) }
        }
    }

    private func open(_ page: CardPage) {
        CardPanelEvents.takeFurtherClicks()
        openCardPage(page)
    }

    private var selection: Binding<Set<PrintingKey>> {
        Binding {
            state.picks.isEmpty ? Set([state.selectedKey].compactMap { $0 }) : state.picks.ids
        } set: { new in
            let event = NSApp.currentEvent, modifiers = event?.modifierFlags ?? []
            // The table also writes here when a row comes or goes (an undo from another view). A click in the table gives it
            // the keys, as it does in the gallery: it did not always take them itself.
            let isClick = keys.isClicked(event)
            if isClick { Task { keys.take() } }
            let before = (state.selectedKey, state.picks.ids)
            state.tableSelected(new, rows: rows, listed: listed, keepsHidden: modifiers.contains(.command))
            guard before != (state.selectedKey, state.picks.ids) else { return }
            if isClick, state.selectedKey != nil {
                openCard()
            } else if event?.type == .keyDown && keys.hasKeys {
                model.inspectorTab = .card
            }
        }
    }

    private var order: Binding<[ColumnOrder]> {
        Binding { [ColumnOrder(state.tableSort)] } set: { if let first = $0.first { state.tableSort = first.sort } }
    }

    private func text(_ text: String, _ color: Color = Theme.muted) -> some View {
        Text(text).foregroundStyle(color).lineLimit(1)
    }

    private func value(_ text: String) -> some View {
        Text(text).foregroundStyle(Theme.text).monospacedDigit().lineLimit(1)
    }
}

/// A heading's sort, as `Table` wants it. The rows come sorted (`TableSort.sorted`): it compares nothing.
struct ColumnOrder: SortComparator {
    let column: TableSort.Column
    var order: SortOrder

    init(_ column: TableSort.Column) {
        self.column = column
        order = .forward
    }

    init(_ sort: TableSort) {
        column = sort.column
        order = sort.ascending ? .forward : .reverse
    }

    var sort: TableSort { TableSort(column: column, ascending: order == .forward) }

    func compare(_ lhs: CollectionEntry, _ rhs: CollectionEntry) -> ComparisonResult { .orderedSame }
}

/// The table's own view, known from one of its rows (`RowFill`), so a click can give it the keys. A `FocusState` did not
/// always: after Back from a card's page it still said true while the window had the keys, and setting it did nothing.
private final class TableKeys {
    weak var table: NSTableView?

    var hasKeys: Bool { table.map { $0.window?.firstResponder === $0 } ?? false }

    /// The event is a click on the table, not one somewhere else that made it change.
    func isClicked(_ event: NSEvent?) -> Bool {
        // With Control a click asks for the menu.
        guard let event, [.leftMouseDown, .leftMouseDragged, .leftMouseUp].contains(event.type), !event.modifierFlags.contains(.control),
              let table, let window = table.window, event.window === window else { return false }
        return table.visibleRect.contains(table.convert(event.locationInWindow, from: nil))
    }

    /// The row under a click.
    func row(_ event: NSEvent) -> Int? {
        table.map { $0.row(at: $0.convert(event.locationInWindow, from: nil)) }.flatMap { $0 < 0 ? nil : $0 }
    }

    /// Nothing stands beyond the right edge. (`sizeToFit` gave endless widths while the panel moved.)
    func fit(_ columns: TableColumns) {
        let shown = TableSort.Column.allCases.filter(columns.shows)
        guard let table, let clip = table.enclosingScrollView?.contentView, table.numberOfColumns == shown.count,
              table.rect(ofColumn: shown.count - 1).maxX > clip.bounds.width else { return }
        for (column, kind) in zip(table.tableColumns, shown) { column.width = columns.start(kind) }
    }

    func take() {
        guard let table, let window = table.window, window.firstResponder !== table else { return }
        window.makeFirstResponder(table)
    }
}

/// Tells of every plain press on a row, once the table has done its own with it.
private struct TablePresses: NSViewRepresentable {
    let keys: TableKeys
    let pressed: (Int) -> Void

    func makeNSView(context: Context) -> Watcher { Watcher() }
    func updateNSView(_ view: Watcher, context: Context) {
        view.keys = keys
        view.pressed = pressed
    }
    static func dismantleNSView(_ view: Watcher, coordinator: ()) { view.stop() }

    final class Watcher: NSView {
        fileprivate weak var keys: TableKeys?
        fileprivate var pressed: (Int) -> Void = { _ in }
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
                if let self, event.clickCount == 1, event.modifierFlags.isDisjoint(with: [.command, .shift]), let keys, keys.isClicked(event),
                   let row = keys.row(event) {
                    Task { self.pressed(row) }
                }
                return event
            }
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }
}

private struct CardColumnCell: View {
    let entry: CollectionEntry
    let state: CollectionScreenState
    let keys: TableKeys

    var body: some View {
        let isSelected = state.picks.isEmpty ? state.selectedKey == entry.id : state.picks.ids.contains(entry.id)
        HStack(spacing: Theme.tableRowSpacing + 2) {
            CardImage(product: entry.product, size: .row)
                .frame(width: Theme.tablePictureHeight * PictureSize.row.aspectRatio, height: Theme.tablePictureHeight)
            Text(entry.name)
                .foregroundStyle(Theme.body)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The table puts 4 pt above and below its tallest cell.
        .frame(height: Theme.tableRowHeight - 8)
        .background { RowFill(isSelected: isSelected, keys: keys) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.name)
        .accessibilityIdentifier("collection-row-\(entry.row.productID)-\(entry.row.finish)")
    }
}

/// The fill of a selected row, in the place of the system's: that one is the whole accent while the table has the keys, and
/// light text cannot be read on it. It stands in the row behind its cells; this view, in the row's first cell, only knows
/// where the row is.
private struct RowFill: NSViewRepresentable {
    let isSelected: Bool
    let keys: TableKeys

    func makeNSView(context: Context) -> Marker {
        let marker = Marker()
        marker.keys = keys
        return marker
    }
    func updateNSView(_ marker: Marker, context: Context) { marker.isSelected = isSelected }
    static func dismantleNSView(_ marker: Marker, coordinator: ()) { marker.fill.removeFromSuperview() }

    final class Marker: NSView {
        let fill = Fill()
        weak var keys: TableKeys?
        var isSelected = false { didSet { fill.isHidden = !isSelected } }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            var view = superview
            while let now = view, !(now is NSTableRowView) { view = now.superview }
            guard let row = view as? NSTableRowView else { return fill.removeFromSuperview() }
            if let table = row.superview as? NSTableView {
                table.selectionHighlightStyle = .none
                keys?.table = table
                // Not now: the table is laying out its rows.
                Task { table.quieted() }
            }
            fill.isHidden = !isSelected
            fill.frame = row.bounds.insetBy(dx: Theme.tableRowInset, dy: 0)
            fill.autoresizingMask = [.width, .height]
            row.addSubview(fill, positioned: .below, relativeTo: nil)
        }
    }

    final class Fill: NSView {
        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            layer?.backgroundColor = NSColor(Theme.selectedRow).cgColor
            layer?.cornerRadius = Theme.pictureRadius
        }

        required init?(coder: NSCoder) { fatalError("not from a nib") }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

private extension NSTableView {
    /// The headings of the look; SwiftUI's table has no words for them. Not `gridColor`: SwiftUI's rows raise an exception for
    /// another one when a row comes in.
    func quieted() {
        guard tableColumns.contains(where: { !($0.headerCell is QuietHeading) }) else { return }
        for column in tableColumns {
            let heading = QuietHeading(textCell: column.title)
            heading.alignment = column.headerCell.alignment
            column.headerCell = heading
        }
        guard let headerView, let strip = headerView.superview else { return }
        headerView.needsDisplay = true
        let id = NSUserInterfaceItemIdentifier("headings-ground")
        guard !strip.subviews.contains(where: { $0.identifier == id }) else { return }
        // The system draws the headings as light on a lighter strip: the page's ground goes between the two.
        let ground = NSView(frame: headerView.frame)
        ground.identifier = id
        ground.wantsLayer = true
        ground.layer?.backgroundColor = NSColor(Theme.ground).cgColor
        ground.autoresizingMask = [.width, .height]
        strip.addSubview(ground, positioned: .below, relativeTo: headerView)
    }
}

/// A column's heading: `muted` on the page's ground, a line under it, and an arrow beside the one that sorts.
private final class QuietHeading: NSTableHeaderCell {
    private static let gap: CGFloat = 4, arrowWidth: CGFloat = 9
    /// Where the cells of a column begin and end.
    private static let inset: CGFloat = 8

    override func draw(withFrame frame: NSRect, in view: NSView) {
        NSColor(Theme.ruleStrong).setFill()
        NSRect(x: frame.minX, y: frame.maxY - 1, width: frame.width, height: 1).fill()
        drawInterior(withFrame: frame, in: view)
    }

    override func highlight(_ flag: Bool, withFrame frame: NSRect, in view: NSView) { draw(withFrame: frame, in: view) }

    override func drawInterior(withFrame frame: NSRect, in view: NSView) {
        let table = (view as? NSTableHeaderView)?.tableView
        let sort = table?.sortDescriptors.first
        let column = table?.tableColumns.first { $0.headerCell === self }
        let isSorted = sort != nil && column?.sortDescriptorPrototype?.key == sort?.key
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        let title = NSAttributedString(string: stringValue, attributes: [
            .font: Theme.tableHeadingFont, .foregroundColor: NSColor(isSorted ? Theme.text : Theme.muted), .paragraphStyle: style])
        let arrow = isSorted ? Self.gap + Self.arrowWidth : 0
        let room = frame.insetBy(dx: Self.inset, dy: 0), size = title.size()
        let width = min(ceil(size.width), max(room.width - arrow, 0))
        let x = alignment == .right ? room.maxX - width - arrow : room.minX
        title.draw(with: NSRect(x: x, y: frame.midY - size.height / 2, width: width, height: size.height), options: .usesLineFragmentOrigin)
        guard isSorted, let sort else { return }
        let symbol = NSImage(systemSymbolName: sort.ascending ? "chevron.up" : "chevron.down", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 8, weight: .semibold).applying(.init(paletteColors: [NSColor(Theme.text)])))
        if let symbol {
            symbol.draw(in: NSRect(x: x + width + Self.gap, y: frame.midY - symbol.size.height / 2, width: symbol.size.width, height: symbol.size.height),
                        from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
    }
}
#endif

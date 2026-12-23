import SwiftUI

/// A list's cell: a press selects its card, which the card panel then shows. On the Mac a double-click opens the card's page,
/// and does not hold up the click: the first of the two has already selected. The caller gives the label and the identifier.
struct SelectableCell<Content: View>: View {
    let selection: CardSelection
    /// The list's selected card.
    @Binding var selected: CardSelection?
    @ViewBuilder let content: Content

    #if os(macOS)
    @Environment(\.openCardPage) private var openCardPage
    @Environment(\.galleryKeys) private var keys
    #endif

    private var pressed: CardSelection { CardSelection.pressing(selection, selected: selected) }

    var body: some View {
        let isSelected = selected?.id == selection.id
        #if os(iOS)
        Button { selected = pressed } label: { content }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        #else
        Button {
            selected = pressed
            // Not with a change of the selection: a click on the selected card brings the keys back from a text field.
            keys?.takeFocus()
        } label: { content }
            .buttonStyle(.plain)
            .simultaneousGesture(TapGesture(count: 2).onEnded { openCardPage(pressed.page) })
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityAction(named: "Card page") { openCardPage(pressed.page) }
        #endif
    }
}

#if os(macOS)
/// What a gallery and the cells and grids inside it tell each other for the keyboard.
final class GalleryKeys {
    fileprivate(set) var takeFocus: () -> Void = {}
    /// How many columns the grids have now (`GalleryGrid`).
    var columns = 1
}

extension EnvironmentValues {
    /// Of the gallery around this view; nil outside one.
    @Entry var galleryKeys: GalleryKeys?
    /// A text field of the page beside the gallery has the keys (`isSearching` knows only the toolbar's).
    @Entry var typesBesideGallery = false
}
#endif

extension View {
    /// A list's place, kept with its state. Under the iPhone's card sheet it is counted from the bottom, where the selected
    /// card stands: SwiftUI puts the place back at every change of the list's margins.
    func keepsPlace<ID: Hashable>(_ place: Binding<ID?>) -> some View {
        modifier(KeepsPlace(place: place))
    }

    /// On a gallery's scroll view. While the selected card has a cell in the list, the selection is what that cell shows.
    /// The iPhone: room for the card sheet, with the selected card in sight above it (`RoomForCardSheet`). The Mac: its keys
    /// while the gallery has the focus: the arrows move the selection, Return opens the card's page, `+` and `-` change the
    /// owned copies of the selected printing (not where a list counts something else: `changesOwned`). A click on a card
    /// gives it the focus; a text field keeps its own keys.
    /// `groups`: the sizes of the grids of a page that has several; `columns`: 1 for rows, nil for a grid's own number.
    /// `selection` is nil for a cell that cannot be selected (still pending): the arrows pass over it.
    func followsSelection<Cell: Identifiable>(
        _ cells: [Cell], groups: [Int]? = nil, columns: Int? = nil, selected: Binding<CardSelection?>, changesOwned: Bool = true,
        selection: @escaping (Cell) -> CardSelection?
    ) -> some View {
        let now = SelectedCell(cells, selected: selected.wrappedValue, selection: selection)
        return modifier(ListKeys(cells: cells, groups: groups, columns: columns, now: now, selected: selected,
                                 changesOwned: changesOwned, selection: selection))
            .onChange(of: now, initial: true) { _, now in
                guard let old = selected.wrappedValue else { return }
                let new = old.following(now.selection)
                if new != old { selected.wrappedValue = new }
            }
    }
}

/// The cell of the selected card, as the list has it now.
private struct SelectedCell: Equatable {
    /// Its place among the list's cells; nil when the card has none.
    var index: Int?
    /// What it would select.
    var selection: CardSelection?

    init<Cell>(_ cells: [Cell], selected: CardSelection?, selection: (Cell) -> CardSelection?) {
        guard let selected else { return }
        for (index, cell) in cells.enumerated() {
            if let found = selection(cell), found.id == selected.id {
                self.index = index
                self.selection = found
                return
            }
        }
    }
}

#if os(iOS)
private struct ListKeys<Cell: Identifiable>: ViewModifier {
    let cells: [Cell]
    let groups: [Int]?
    let columns: Int?
    let now: SelectedCell
    @Binding var selected: CardSelection?
    let changesOwned: Bool
    let selection: (Cell) -> CardSelection?

    func body(content: Content) -> some View {
        content.modifier(RoomForCardSheet(selected: selected?.id, cell: now.index.map { cells[$0].id }))
    }
}
#endif

#if os(macOS)
private struct ListKeys<Cell: Identifiable>: ViewModifier {
    let cells: [Cell]
    let groups: [Int]?
    let columns: Int?
    let now: SelectedCell
    @Binding var selected: CardSelection?
    let changesOwned: Bool
    let selection: (Cell) -> CardSelection?

    @Environment(AppModel.self) private var model
    @Environment(\.openCardPage) private var openCardPage
    @FocusState private var focused: Bool
    /// The search field is in use. Then only a click on a card moves the focus here: a click on a cell's `+` must not take
    /// it from the text being typed, and a view that can have the focus takes it at any click.
    @Environment(\.isSearching) private var searching
    @Environment(\.typesBesideGallery) private var typing
    @State private var asked = false
    @State private var keys = GalleryKeys()
    /// Where the selected cell stands, or stood last: a card counted down to 0 leaves the list, and the next arrow goes on
    /// from there.
    @State private var place = 0

    func body(content: Content) -> some View {
        ScrollViewReader { reader in
            content
                .environment(\.galleryKeys, keys)
                // Not without a selected card: at launch the system then gave the keys to the search field, which took the
                // toolbar's room at 900 pt. With one, the keys come back with Back from a card's page.
                .focusable(asked || (selected != nil && !searching && !typing))
                .focusEffectDisabled()
                .focused($focused)
                .onKeyPress(phases: [.down, .repeat]) { press in handle(press, reader: reader) }
                .onChange(of: focused) { _, focused in if !focused { asked = false } }
                .onChange(of: now.index, initial: true) { _, index in if let index { place = index } }
                .onAppear {
                    keys.takeFocus = {
                        asked = true
                        // Once the gallery can have it.
                        Task { focused = true }
                    }
                }
        }
    }

    private func handle(_ press: KeyPress, reader: ScrollViewProxy) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        switch press.key {
        case .leftArrow: return move(.left, reader: reader)
        case .rightArrow: return move(.right, reader: reader)
        case .upArrow: return move(.up, reader: reader)
        case .downArrow: return move(.down, reader: reader)
        case .return:
            guard let selected, press.phase == .down else { return .ignored }
            openCardPage(selected.page)
            return .handled
        default:
            // `press.characters` is the key's own character on some layouts: `+` is Shift-4 on a Turkish keyboard.
            switch NSApp.currentEvent.flatMap({ $0.type == .keyDown ? $0.characters : nil }) ?? press.characters {
            case "+": return changeOwned(by: 1)
            case "-": return changeOwned(by: -1)
            default: return .ignored
            }
        }
    }

    private func move(_ direction: GridMove.Direction, reader: ScrollViewProxy) -> KeyPress.Result {
        guard !cells.isEmpty else { return .ignored }
        let columns = columns ?? keys.columns, groups = groups ?? [cells.count], from = now.index
        var next = from == nil && selected != nil
            ? GridMove.index(fromLost: place, count: cells.count, direction)
            : GridMove.index(from: from, groups: groups, columns: columns, direction)
        // Past the cells that cannot be selected, to the first one that can.
        while let index = next, selection(cells[index]) == nil {
            let further = GridMove.index(from: index, groups: groups, columns: columns, direction)
            next = further == index ? nil : further
        }
        guard let index = next, let found = selection(cells[index]) else { return .handled }
        if index != from { selected = found }
        reader.scrollTo(cells[index].id)
        return .handled
    }

    private func changeOwned(by delta: Int) -> KeyPress.Result {
        guard changesOwned, let selected, let id = selected.productID else { return .ignored }
        let library = model.library, game = selected.gameID
        guard library.canChange(game: game) else { return .handled }
        // Where a cell is a card, the panel's first line.
        let finish = selected.finish ?? CardPanel.finishes(selected, prices: model.prices,
                                                           rows: library.rows(game: game).filter { $0.productID == id },
                                                           sale: library.forSale(game: game).filter { $0.productID == id })[0]
        library.addCopies(delta, game: game, key: PrintingKey(productID: id, finish: finish), name: selected.savedName)
        return .handled
    }
}
#endif

private struct KeepsPlace<ID: Hashable>: ViewModifier {
    @Binding var place: ID?
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        content.scrollPosition(id: $place, anchor: model.cardSheet == nil ? .top : .bottom)
    }
}

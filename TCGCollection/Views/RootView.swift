import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmRebuild = false
    /// All cards' search, filters, results and card pages, for the life of this window.
    @State private var catalog = CatalogMemory()
    /// The Collection's search, filters, sort, scroll position and pages, for the life of this window.
    @State private var collection = CollectionMemory()
    /// Wanted's search, sort, scroll position and pages, for the life of this window.
    @State private var wanted = WantedMemory()
    /// For Sale's search, sort, scroll position and pages, for the life of this window.
    @State private var forSale = ForSaleMemory()
    /// The Sets list's scope, sort, search, rows and pages, for the life of this window.
    @State private var sets = SetsMemory()
    /// The events' open pages, for the life of this window.
    @State private var events = EventsMemory()
    /// Each deck page's search, pages and last join, for the life of this window.
    @State private var decks = DeckMemory()
    #if os(macOS)
    /// The profile's open matchup and its chosen deck, for the life of this window.
    @State private var profile = ProfileMemory()
    #endif
    /// The catalog read of every active deck of the game, for what they miss (A14, D7): one join for the sidebar's rows and the
    /// profile.
    @State private var activeDecks = DeckJoin()
    /// Whether the sidebar shows: the message after a change stands in it.
    @State private var columns = NavigationSplitViewVisibility.automatic

    #if os(macOS)
    @State private var windowID = UUID()
    #endif

    var body: some View {
        #if os(iOS)
        // Phase 6A: the iPhone has its own root (a tab bar); it calls `rootSheets` itself.
        PhoneRootView()
        #else
        splitView
            .rootSheets(confirmRebuild: $confirmRebuild)
            .background { WindowKeys(window: windowID) }
            .environment(\.windowID, windowID)
        #endif
    }

    /// The Mac's window: the sidebar and one screen at a time.
    private var splitView: some View {
        @Bindable var model = model
        return NavigationSplitView(columnVisibility: $columns) {
            Sidebar(activeDecks: activeDecks, showsMessage: columns != .detailOnly)
                .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 320)
        } detail: {
            // One screen at a time: a hidden screen would still have its shortcuts and the window's title.
            // Each screen keeps what it showed (`collection`, `wanted`, `forSale`, `catalog`), so a visit to another one
            // loses nothing; its open pages too (`kept(on:in:)`). Search text, filters and the open pages belong to one
            // game: a game switch drops the kept state of every screen (`keep(game:)` below; `.id` makes new stacks).
            switch model.screen {
            // `decks` is the iPhone's deck list; the Mac shows it only for a moment before the launch checks the screen
            // (`Screen.checked`: the Collection).
            case .collection, .decks:
                let state = collection.state(game: model.gameID)
                ListStack(path: Bindable(state).path.kept(on: .collection, in: model)) { CollectionView(state: state) }
                    .id(model.gameID)
            case .wanted:
                let state = wanted.state(game: model.gameID)
                ListStack(path: Bindable(state).path.kept(on: .wanted, in: model)) { WantedView(state: state) }
                    // The PDF's save panel and its end: on the stack, which leaves only with the screen.
                    .pdfSaving(state.export, model: model)
                    .id(model.gameID)
            case .forSale:
                let state = forSale.state(game: model.gameID)
                ListStack(path: Bindable(state).path.kept(on: .forSale, in: model)) { ForSaleView(state: state) }
                    .pdfSaving(state.export, model: model)
                    .id(model.gameID)
            case .sets:
                let state = sets.state(game: model.gameID)
                ListStack(path: Bindable(state).path.kept(on: .sets, in: model)) { SetsView(state: state) }
                    .id(model.gameID)
            case .events:
                let state = events.state(game: model.gameID)
                ListStack(path: Bindable(state).path.kept(on: .events, in: model)) { EventsView(state: state) }
                    .id(model.gameID)
            case .profile:
                #if os(macOS)
                let state = profile.state(game: model.gameID)
                ListStack(path: Bindable(state).path.kept(on: .profile, in: model)) { MacProfileView(state: state, activeDecks: activeDecks) }
                    .id(model.gameID)
                #else
                EmptyView()
                #endif
            case .allCards:
                CatalogStack(gameID: model.gameID, state: catalog.state(game: model.gameID, search: model.options.search),
                             confirmRebuild: $confirmRebuild)
                    // Search text, filters and the open card page belong to one game.
                    .id(model.gameID)
            case .deck(let id):
                let state = decks.state(game: model.gameID, deck: id)
                ListStack(path: Bindable(state).path.kept(on: .deck(id), in: model)) { DeckView(state: state) }
                    // Each deck has its own stack.
                    .id("\(model.gameID)|\(id)")
            }
        }
        // Every screen of the old game starts afresh, not only the one on show.
        .onChange(of: model.gameID) { _, game in
            catalog.keep(game: game)
            collection.keep(game: game)
            wanted.keep(game: game)
            forSale.keep(game: game)
            sets.keep(game: game)
            events.keep(game: game)
            decks.keep(game: game)
            #if os(macOS)
            profile.keep(game: game)
            #endif
        }
        // A deck deleted (here, or on another device) drops its kept state at once. A view of its own reads the decks, so a
        // change of the library does not compute this body again.
        .background { DeckMemoryKeeper(memory: decks) }
        // Not in the sidebar, which may be hidden; a view of its own, as above.
        .background { ActiveDecksReader(join: activeDecks) }
        #if os(macOS)
        .background { ProfileMemoryKeeper(memory: profile) }
        // Undo changes cards only from such a window (`TextUndoWatcher`).
        .background { MainWindowMark() }
        #endif
        // The message after a change is at the foot of the sidebar, where it covers nothing: over the content it lay on the
        // `−` beside the `+` just clicked. With the sidebar hidden it lies over the content, for want of another place. Over
        // the split view, not in its detail column: on macOS 27 a page pushed on a stack takes the place of everything in
        // the column, an overlay around the stack too.
        .overlay(alignment: .bottom) {
            if columns == .detailOnly { ChangeMessageView() }
        }
    }
}

extension EnvironmentValues {
    /// The Mac's window a view is in (`AppModel.eventWindow`).
    @Entry var windowID: UUID?
}

#if os(macOS)
/// Tells the model which window has the keys, and brings this one to the front when its event sheet is asked for. A view of
/// its own: the root is not drawn again for it.
private struct WindowKeys: View {
    let window: UUID
    @Environment(AppModel.self) private var model
    @Environment(\.controlActiveState) private var activeState
    @State private var place = WindowPlace()

    var body: some View {
        WindowPlaceMark(place: place)
            .accessibilityHidden(true)
            .onChange(of: model.eventWindowAsked) { if model.eventWindow == window { place.window?.makeKeyAndOrderFront(nil) } }
            .onChange(of: activeState, initial: true) { if activeState == .key { model.windowTookKeys(window) } }
            .onDisappear { model.windowClosed(window) }
    }
}

/// The window a view stands in.
final class WindowPlace { weak var window: NSWindow? }

struct WindowPlaceMark: NSViewRepresentable {
    let place: WindowPlace

    func makeNSView(context: Context) -> NSView {
        let view = MarkView()
        view.place = place
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class MarkView: NSView {
        var place: WindowPlace?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            place?.window = window
        }
    }
}
#endif

/// Drops the kept state of a deck that is gone (`DeckMemory.keep(decks:)`) as soon as the game's deck ids change.
struct DeckMemoryKeeper: View {
    @Environment(AppModel.self) private var model
    let memory: DeckMemory

    var body: some View {
        Color.clear
            .accessibilityHidden(true)
            .onChange(of: model.library.decks(game: model.gameID).map(\.id)) { _, ids in memory.keep(decks: Set(ids)) }
    }
}

/// The catalog gallery and the card pages pushed on it.
struct CatalogStack: View {
    /// The game this stack belongs to; `RootView` makes a new stack when the game changes.
    let gameID: String
    @Bindable var state: CatalogScreenState
    @Binding var confirmRebuild: Bool
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack(path: $state.path.kept(on: .allCards, in: model)) {
            // Phase 6A: on the iPhone the Catalog menu's actions are in the profile, so the bar keeps room for the filters
            // and the profile's picture.
            CatalogSearchView(state: state, confirmRebuild: $confirmRebuild)
                .cardInspector($state.selected)
                #if os(macOS)
                .environment(\.reachesWindowTop, true)
                #endif
                // The library's lines are in the Mac's sidebar here.
                .cardDestinations(lines: false)
                #if os(iOS)
                // Phase 6A: the game menu and the profile's picture, as on every tab's root.
                .phoneRootToolbar()
                // Review Focus 5: the library's problem, which the Mac's sidebar shows beside All cards.
                .safeAreaInset(edge: .top, spacing: 0) { LibraryLines(inSidebar: false, allGames: true) }
                #endif
        }
        .opensCardPages(on: $state.path.kept(on: .allCards, in: model))
        .task(id: model.pendingCard) {
            // The stack of the old game is still alive for a moment: only the new one takes the card.
            guard let card = model.pendingCard, card.gameID == gameID else { return }
            model.pendingCard = nil
            // Through the kept path: `-card` switched by code (`showRoot`), so the card's page replaces any kept page.
            $state.path.kept(on: .allCards, in: model).wrappedValue.append(card)
        }
    }
}

extension Binding where Value == NavigationPath {
    /// The path of `screen`'s navigation stack, kept in that screen's state, so its open pages are there again when the
    /// sidebar returns to it.
    /// - A stack that leaves the window writes an empty path through its binding (seen on macOS 27: the sidebar shows one
    ///   screen at a time, so a switch removes the stack). That write comes when `model.screen` is already another
    ///   screen, and is not taken.
    /// - After a switch made by code (`AppModel.showRoot(of:)`: "Search a card", the import, `-card`) the screen reads as
    ///   its root, whatever it kept; the first page opened or closed there replaces the kept pages
    ///   (`AppModel.pagesChanged(on:)`).
    /// - Every write while the screen is on show is taken: a link, Back, a game switch (the new game's state is fresh).
    func kept(on screen: Screen, in model: AppModel) -> Binding<NavigationPath> {
        Binding(get: { model.showsRoot(screen) ? NavigationPath() : wrappedValue },
                set: { path in
                    guard model.screen == screen else { return }
                    model.pagesChanged(on: screen)
                    wrappedValue = path
                })
    }
}

/// A list screen (the Collection, Wanted, For Sale, a deck) and the pages pushed on it, in the screen's own navigation
/// stack.
struct ListStack<Content: View>: View {
    @Binding var path: NavigationPath
    @ViewBuilder let content: Content

    var body: some View {
        NavigationStack(path: $path) {
            content.cardDestinations()
        }
        .opensCardPages(on: $path)
    }
}

private struct Sidebar: View {
    @Environment(AppModel.self) private var model
    /// The root's one join of the active decks, for the rows' missing counts.
    private let activeDecks: DeckJoin
    @FocusState private var focused: Bool

    /// Whether the message after a change stands here (the sidebar shows).
    private let showsMessage: Bool

    init(activeDecks: DeckJoin, showsMessage: Bool) {
        self.activeDecks = activeDecks
        self.showsMessage = showsMessage
    }

    /// The profile has no row in the list: with it on show none is selected.
    private static func row(of screen: Screen) -> Screen? { screen == .profile ? nil : screen }

    private var selection: Screen? { Self.row(of: model.screen) }

    var body: some View {
        // The status area has its own room under the list: the list scrolls above it, so with many decks in a short
        // window nothing is drawn over its last rows.
        VStack(spacing: 0) {
            ScrollViewReader { reader in
                list
                    // A row chosen by code, or a new deck's, may lie below the edge.
                    .task(id: model.screen) {
                        guard let row = Self.row(of: model.screen) else { return }
                        reader.scrollTo(row)
                        // The message that comes with a new deck takes the list's last rows away.
                        try? await Task.sleep(for: .milliseconds(400))
                        if !Task.isCancelled { reader.scrollTo(row) }
                    }
            }
                .scrollContentBackground(.hidden)
                #if DEBUG && os(macOS)
                .capturableSidebar()
                #endif
            #if os(macOS)
            // The list has the keys after it, as after a row of its own: ↑ and ↓ go on from here.
            SidebarProfile { Task { focused = true } }
            #endif
            if showsMessage { ChangeMessageView(inSidebar: true) }
            // A view of its own: a status change redraws only it, not the list and its decks (final fix B9).
            SidebarStatus()
        }
        .background { Theme.sidebar.ignoresSafeArea() }
        // E8: the count of pending cards of the game on screen, from the sidebar's join; a view of its own, as above.
        .background { PendingWatcher(activeDecks: activeDecks) }
    }

    /// A list without a selection of its own: its rows and the arrow keys set the model's screen. With one, the split view
    /// closes every page of the stack beside it whenever that selection changes (`popAllForSelectionChange`), at a moment of
    /// its own: after a change by code, or to none, that was already the new screen's stack, and the empty path looked like
    /// a Back (macOS 27, seen 2026-12-28).
    private var list: some View {
        let profile = model.profile(of: model.gameID)
        return List {
            // G4: the followed games only, in the games' order.
            // B8: the selection shown is always one of the items: when the game on screen stops being followed, the first
            // followed game, in this render (the model's own switch follows).
            Picker("Game", selection: Binding(
                get: { GameSelection.shown(asked: model.gameID, followed: model.followedGames.map(\.id)) },
                set: { model.gameID = $0 })) {
                ForEach(model.followedGames) { game in
                    Text(game.name).tag(game.id)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            // A control, not a selection: it does not take the accent.
            .tint(Theme.text)
            .accessibilityIdentifier("game-picker")
            // Collection, Wanted, For Sale, Sets, Events, in this order.
            Section {
                row(.collection, title: "Collection")
                    .accessibilityIdentifier("sidebar-collection")
                wantedRow
                row(.forSale, title: "For Sale")
                    .accessibilityIdentifier("sidebar-for-sale")
                // G8: only with the collector role; a hidden row leaves no gap.
                if GameSections.showsSets(profile) {
                    row(.sets, title: "Sets")
                        .accessibilityIdentifier("sidebar-sets")
                }
                if GameSections.showsEvents(profile, game: model.gameID) {
                    row(.events, title: "Events")
                        .accessibilityIdentifier("sidebar-events")
                }
            } header: {
                SidebarGap(heading: "Lists")
            }
            // G7: only with the player role; a hidden section leaves no heading.
            if GameSections.showsDecks(profile) {
                SidebarDecks(selection: selection, activeDecks: activeDecks, choose: choose)
            }
            Section {
                row(.allCards, title: "All cards")
                    .accessibilityIdentifier("sidebar-all-cards")
            } header: {
                SidebarGap(heading: "Catalog")
            }
        }
        // Else the system gives an empty heading the height of a written one.
        .environment(\.defaultMinListHeaderHeight, Theme.sidebarGap)
        .focused($focused)
        .onKeyPress(keys: [.upArrow, .downArrow], phases: [.down, .repeat]) { press in
            guard press.modifiers.isDisjoint(with: [.command, .option, .control, .shift]) else { return .ignored }
            let model = model, game = model.gameID
            let rows = GameSections.sidebar(model.profile(of: game), game: game, decks: model.decksInPlay(game: game))
            if let screen = GameSections.row(press.key == .downArrow ? 1 : -1, from: selection, in: rows) { choose(screen) }
            return .handled
        }
    }

    private func choose(_ screen: Screen) {
        if screen != model.screen { model.screen = screen }
        // Only after a choice made here, not after a switch by code. A gallery that had the keys leaves with its screen
        // and takes the focus this list just got along: the arrow keys were dead (macOS 27).
        Task { focused = true }
    }

    /// "Wanted" with the copies on it, as a deck's row.
    private var wantedRow: some View {
        let selected = selection == .wanted
        return HStack(spacing: 6) {
            SidebarRow(title: "Wanted", selected: selected) { choose(.wanted) }
            Spacer(minLength: 4)
            WantedCount(activeDecks: activeDecks)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sidebar-wanted")
        .id(Screen.wanted)
        .sidebarRow(selected) { choose(.wanted) }
    }

    private func row(_ screen: Screen, title: String) -> some View {
        let selected = selection == screen
        return SidebarRow(title: title, selected: selected) { choose(screen) }
            .id(screen)
            .sidebarRow(selected) { choose(screen) }
    }
}

/// The copies on Wanted, yours and the active decks' (`WantedList.copies`), from the sidebar's join of those decks: none
/// while they are not known, or 0. A view of its own, so a changed count does not compute the whole list again.
private struct WantedCount: View {
    @Environment(AppModel.self) private var model
    let activeDecks: DeckJoin

    var body: some View {
        if let copies, copies > 0 {
            Text(verbatim: "\(copies)")
                .monospacedDigit()
                .foregroundStyle(Theme.muted)
                .accessibilityIdentifier("sidebar-wanted-count")
        }
    }

    private var copies: Int? {
        let library = model.library, game = model.gameID
        guard library.isLoaded else { return nil }
        let decks = model.decksInPlay(game: game), read = activeDecks.read(game: game)
        guard read != nil || !decks.contains(where: \.active) else { return nil }
        // As on Wanted itself, a card without a printing has no decks' part (`WantedList.needs`).
        let needs = DeckPage.needs(decks: decks, sharing: library.sharing(game: game), read: read)
            .filter { read?.printings[$0.key]?.isEmpty == false }
        return WantedList.copies(wanted: library.wanted(game: game), needs: needs)
    }
}

extension View {
    /// The one join of every active deck of the game on screen (the deck rows' missing counts and E8's pending count):
    /// run again whenever its key changes. Each root keeps one.
    func activeDecksJoin(_ join: DeckJoin, model: AppModel) -> some View {
        task(id: DeckJoin.deckKey(game: model.gameID, model: model)) {
            let key = DeckJoin.deckKey(game: model.gameID, model: model)
            // G7: no deck in play without the player role: the join does not run.
            let active = model.decksInPlay(game: key.game).filter(\.active)
            // Without an active deck no row shows a count: nothing to read.
            guard !active.isEmpty else { return }
            await join.run(key, cardKeys: Set(active.flatMap { $0.cards.map(\.cardKey) }), model: model)
        }
    }
}

/// Runs the Mac's join of the active decks. A view of its own: the root is not drawn again for it.
private struct ActiveDecksReader: View {
    let join: DeckJoin
    @Environment(AppModel.self) private var model

    var body: some View {
        Color.clear
            .accessibilityHidden(true)
            .activeDecksJoin(join, model: model)
    }
}

/// E8: hands the count of pending cards of the game on screen to the model (`AppModel.pendingCountChanged`), which says
/// once when it goes up. The count is made in memory from the library's decks and answers and the owned copies of the
/// sidebar's last join of the active decks (`DeckPage.pendingCount`): no catalog read. Unknown (nil) until the folder is
/// read and, with an active deck, until a join of the game has read its cards; 0 with no active deck.
struct PendingWatcher: View {
    @Environment(AppModel.self) private var model
    let activeDecks: DeckJoin

    private struct Count: Equatable {
        let game: String
        let pending: Int?
    }

    var body: some View {
        let library = model.library, game = model.gameID
        // G7: no count without the player role (nil: no notice, and the base stays).
        let pending = GameSections.watchedPendingCount(loaded: library.isLoaded, profile: model.profile(of: game),
                                                       decks: model.decksInPlay(game: game),
                                                       sharing: library.sharing(game: game), read: activeDecks.read(game: game))
        Color.clear
            .accessibilityHidden(true)
            .onChange(of: Count(game: game, pending: pending), initial: true) { _, now in
                model.pendingCountChanged(now.pending, game: now.game)
            }
    }
}

/// The sidebar's status area: the library's lines (on a screen that is not a list) and the status line.
private struct SidebarStatus: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // On a list screen these lines are in the screen itself.
            if !model.screen.isList { LibraryLines(inSidebar: true) }
            StatusLine(text: model.statusLineText,
                       working: model.statusNotice == nil && (model.status.isSyncing || model.backfillProgress != nil))
        }
    }
}

/// D7: one row per deck of the game, in deck order (a drag changes it, E6), with its missing count (an active deck that
/// misses copies; the active decks are served in deck order, E4), the line for decks this build cannot read, then
/// "New Deck…", a button, not a selectable row. A view of its own, so a change of the status line does not compute it
/// again (final fix B9).
private struct SidebarDecks: View {
    @Environment(AppModel.self) private var model
    let selection: Screen?
    /// The sidebar's one join of every active deck (`Sidebar.activeDecks`).
    let activeDecks: DeckJoin
    let choose: (Screen) -> Void

    var body: some View {
        let library = model.library, game = model.gameID
        let read = activeDecks.read(game: game), decks = model.decksInPlay(game: game)
        // E4: the active decks are served in deck order (a shared card: each sees every owned copy).
        let needs = DeckPage.needs(decks: decks, sharing: library.sharing(game: game), read: read)
        Section {
            ForEach(decks) { deck in
                deckRow(deck, missing: DeckPage.sidebarCount(deck, read: read,
                                                             available: DeckPage.available(to: deck, needs: needs, read: read)))
            }
            // E6: a drag changes the deck order (the order the active decks are served in). Off while the game cannot change.
            .onMove(perform: library.canChange(game: game) ? { sources, destination in
                guard let source = sources.first, decks.indices.contains(source) else { return }
                library.moveDeck(game: game, id: decks[source].id,
                                 to: DeckPage.moveIndex(from: source, to: destination))
            } : nil)
            if let text = DeckPage.unreadableText(library.unreadableDecks(game: game)) {
                Text(text)
                    .font(Theme.labelFont)
                    .foregroundStyle(Theme.muted)
                    .accessibilityIdentifier("sidebar-decks-unreadable")
            }
            Button { model.openNewDeck(game: game) } label: {
                SidebarRow(title: "New Deck…", muted: true)
            }
            .buttonStyle(.plain)
            .disabled(!library.canChange(game: game))
            .accessibilityIdentifier("sidebar-new-deck")
        } header: {
            SidebarGap(heading: "Decks")
        }
    }

    /// A deck's row: as a Lists row, with the missing count, or that the deck is not active, as plain
    /// text at its trailing edge (no capsule, tabular digits).
    private func deckRow(_ deck: Deck, missing: String?) -> some View {
        let screen = Screen.deck(deck.id), selected = selection == screen
        return HStack(spacing: 6) {
            SidebarRow(title: deck.name, selected: selected) { choose(screen) }
            Spacer(minLength: 4)
            if let missing {
                Text(missing)
                    .monospacedDigit()
                    .foregroundStyle(Theme.muted)
                    .accessibilityIdentifier("sidebar-deck-missing-\(deck.id)")
            } else if !deck.active {
                Text("not active")
                    .font(Theme.labelFont)
                    .foregroundStyle(Theme.faint)
                    .fixedSize()
                    .accessibilityIdentifier("sidebar-deck-inactive-\(deck.id)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sidebar-deck-\(deck.id)")
        .id(screen)
        .sidebarRow(selected) { choose(screen) }
    }
}

private extension View {
    /// A row that chooses a screen: a click on its content (the table gives it none on the 6 pt at either end of the fill), and the fill of the selected one (`raised`, 10 pt in from each
    /// side, the row's full height). The click leaves the row's drag alone (a deck's place).
    func sidebarRow(_ selected: Bool, choose: @escaping () -> Void) -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: Theme.sidebarRowRadius)
                        .fill(Theme.raised)
                        // The content stands 16 pt in, and a title alone is 8 pt short of the row.
                        .padding(.horizontal, -6.5)
                        .padding(.vertical, -4)
                }
            }
            .contentShape(Rectangle().inset(by: -6.5))
            .simultaneousGesture(TapGesture().onEnded(choose))
            // Also the click that brings the window to the front, as a list's own selection takes it.
            .allowsWindowActivationEvents()
    }
}

/// A sidebar row: its title alone, in `body`; the selected one in `text`.
private struct SidebarRow: View {
    let title: String
    var selected = false
    /// "New Deck…".
    var muted = false
    /// For VoiceOver; the row itself has the click. None for a row that is a button already.
    var choose: (() -> Void)?

    var body: some View {
        let title = Text(title)
            .foregroundStyle(selected ? Theme.text : muted ? Theme.muted : Theme.body)
        if let choose {
            title
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                .accessibilityAction { choose() }
        } else {
            title
        }
    }
}

/// A group's heading in the sidebar: a gap to see, a heading for VoiceOver.
private struct SidebarGap: View {
    let heading: String

    var body: some View {
        Color.clear
            .frame(height: Theme.sidebarGap)
            .accessibilityElement()
            .accessibilityLabel(heading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// What the user folder needs said: a problem (the folder is missing, a file is refused, a write failed) and a settled
/// conflict, each with its one action. On a list screen it is this game's problem (`UserLibrary.problem(game:)`); in the
/// sidebar the first problem of all. Shown on a list screen (the Collection, Wanted, For Sale: `Screen.isList`) and the
/// pages pushed on it, or in the sidebar's status area while another screen is showing; the identifier
/// `collection-problem` is in one place at a time.
struct LibraryLines: View {
    let inSidebar: Bool
    /// Phase 6A: the iPhone's search tab, which stands where the Mac's sidebar shows its lines: the first problem of all
    /// games, in a screen's look.
    var allGames = false
    @Environment(AppModel.self) private var model
    @Environment(\.pageMargin) private var margin

    var body: some View {
        let library = model.library
        // The Collection and its pages show this game's problem first; the sidebar the first one of all.
        let problem = inSidebar || allGames ? library.problem : library.problem(game: model.gameID)
        if problem != nil || library.notice != nil {
            VStack(alignment: .leading, spacing: 6) {
                if let problem {
                    Text(problem)
                        .foregroundStyle(inSidebar ? Theme.faint : Theme.text)
                        .lineLimit(3)
                        .accessibilityIdentifier("collection-problem")
                    if library.folderIsMissing, model.userFolderSetup.canChoose {
                        Button("Choose the folder…") { model.afterCardSheet { model.showsFolderSheet = true } }
                            .accessibilityIdentifier("collection-choose-folder")
                    }
                }
                if let notice = library.notice {
                    Text(notice)
                        .foregroundStyle(inSidebar ? Theme.faint : Theme.muted)
                        .lineLimit(3)
                        .accessibilityIdentifier("collection-notice")
                    Button("OK") { library.clearNotice() }
                }
            }
            .font(inSidebar ? Theme.labelFont : Theme.bodyFont)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, inSidebar ? 16 : margin)
            .padding(.top, inSidebar ? 10 : Theme.ruleSpacing)
            .padding(.bottom, inSidebar ? 0 : Theme.ruleSpacing)
            .background(alignment: .bottom) {
                // On the screen the lines are a group of their own, ruled off from the content below.
                if !inSidebar { Theme.rule.frame(height: 1) }
            }
        }
    }
}

/// One or two lines, 11 pt `faint`; a long text is cut, it never makes the sidebar wider. An import's summary (`notice`)
/// stands in for the status until the status changes.
private struct StatusLine: View {
    /// `AppModel.statusLineText`: a notice, else the sync's line, else the 90-day download's progress, else the status.
    let text: String
    /// A sync or the 90-day download runs (and no notice stands in for it): the spinner shows.
    let working: Bool

    var body: some View {
        HStack(spacing: 6) {
            if working { ProgressView().controlSize(.small) }
            Text(text)
                .lineLimit(2)
                .truncationMode(.tail)
                .accessibilityIdentifier("status-line")
        }
        .font(Theme.labelFont)
        .foregroundStyle(Theme.faint)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

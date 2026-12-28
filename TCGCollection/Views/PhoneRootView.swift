#if os(iOS)
import SwiftUI

/// Phase 6A (A50, A54): the iPhone's root, a tab bar over the model's screens. The tab on show is the tab of
/// `model.screen` (`PhoneTabs.tab(of:)`); a tap on a tab shows that tab's last screen (`last`), else its root. Every tab
/// holds its stacks as the Mac's `RootView` does: the same screen views, the same kept state (`*Memory`), the same kept
/// paths (`kept(on:in:)`, whose guard drops the empty path a hidden tab's stack may write), one stack per game
/// (`.id(model.gameID)`).
struct PhoneRootView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmRebuild = false
    /// All cards' search, filters, results and card pages (the search tab).
    @State private var catalog = CatalogMemory()
    /// The Collection's search, filters, sort, scroll position and pages.
    @State private var collection = CollectionMemory()
    /// Wanted's search, sort, scroll position and pages.
    @State private var wanted = WantedMemory()
    /// For Sale's search, sort, scroll position and pages (in the Collection tab).
    @State private var forSale = ForSaleMemory()
    /// The Sets list's scope, sort, search, rows and pages.
    @State private var sets = SetsMemory()
    /// Each deck page's search, pages and last join.
    @State private var decks = DeckMemory()
    /// The events' pages (in the Decks tab).
    @State private var events = ScreenMemory<EventsScreenState>()
    /// The deck page was opened from an event: its back button returns there.
    @State private var deckIsFromEvent = false
    /// The catalog read of every active deck of the game, for the deck list's missing counts and E8's pending count: one
    /// join for all rows, as the Mac's sidebar keeps one.
    @State private var activeDecks = DeckJoin()
    /// Each tab's last screen: For Sale or the Collection in the Collection tab, the deck list, a deck or the events in Decks. One
    /// game's: a game switch forgets them.
    @State private var last: [PhoneTab: Screen] = [:]

    var body: some View {
        @Bindable var model = model
        // G7, G8: Decks with the player role, Sets with the collector role. A role turned off sends its screen to the
        // Collection (`AppModel.applyRoles`); until then (a reload removes the tab first) the selection names the
        // Collection, never a tab that is gone.
        let tabs = PhoneTabs.tabs(profile: model.profile(of: model.gameID))
        TabView(selection: Binding(get: { PhoneTabs.selection(of: model.screen, tabs: tabs) },
                                   set: { model.screen = PhoneTabs.screen(for: $0, last: last) })) {
            Tab("Collection", systemImage: "rectangle.portrait.on.rectangle.portrait", value: PhoneTab.collection) {
                tabContent(.collection)
            }
            Tab("Wanted", systemImage: "star", value: PhoneTab.wanted) {
                tabContent(.wanted)
            }
            if tabs.contains(.decks) {
                Tab("Decks", systemImage: "rectangle.stack", value: PhoneTab.decks) {
                    tabContent(.decks)
                }
            }
            if tabs.contains(.sets) {
                Tab("Sets", systemImage: "square.stack.3d.up", value: PhoneTab.sets) {
                    tabContent(.sets)
                }
            }
            // The system draws it as the separate search button.
            Tab(value: PhoneTab.search, role: .search) {
                tabContent(.search)
                    // The system draws the field in the tab bar's place. It is All cards' text. In the tab, not on the tab
                    // view: there every page without a field of its own (a deck's, the deck list) got it. While the search is
                    // presented the bar keeps the game menu, the "…" menu and the profile's picture (`avoidHidingContent`), so the filters
                    // stay at hand over the results.
                    .searchable(text: Binding(get: { catalog.state(game: model.gameID, search: model.options.search).text },
                                              set: { catalog.state(game: model.gameID, search: model.options.search).text = $0 }))
                    .searchPresentationToolbarBehavior(.avoidHidingContent)
            }
        }
        .launchPhoneWidth(model)
        .onChange(of: model.screen, initial: true) { old, screen in
            if case .deck = screen, PhoneTabs.tab(of: old) == .decks { deckIsFromEvent = old == .events }
            last[PhoneTabs.tab(of: screen)] = screen
            model.markDeckScreen()
        }
        // Every tab of the old game starts afresh, not only the one on show.
        .onChange(of: model.gameID) { _, game in
            catalog.keep(game: game)
            collection.keep(game: game)
            wanted.keep(game: game)
            forSale.keep(game: game)
            sets.keep(game: game)
            decks.keep(game: game)
            events.keep(game: game)
            // The old game's last screens (a deck of it) mean nothing in the new game.
            last = [PhoneTabs.tab(of: model.screen): model.screen]
        }
        .background { DeckMemoryKeeper(memory: decks) }
        .background { UndoGestureKeeper() }
        // Final fix wave item 3: a deck deleted elsewhere leaves the Decks tab's last screen, so a tap on Decks shows the
        // deck list, not "This deck was removed.".
        .onChange(of: model.library.decks(game: model.gameID).map(\.id)) { _, ids in
            last = PhoneTabs.keeping(last, deckIDs: Set(ids))
        }
        // E8: the count of pending cards of the game on screen, from the root's join (the Mac's sidebar does the same).
        .background { PendingWatcher(activeDecks: activeDecks) }
        .activeDecksJoin(activeDecks, model: model)
        .cardSheet(deck: deckOnShow) { open($0) }
        .quickAddSheet()
        // A sheet of this window like the others: it opens only while no other sheet is open or due (`openProfile`), and
        // what it hands over to opens once it has gone (`profileClosed`).
        .sheet(isPresented: $model.showsProfile, onDismiss: { model.profileClosed() }) {
            PhoneProfile(activeDecks: activeDecks)
                .launchPhoneWidth(model)
                .environment(model)
                .preferredColorScheme(.dark)
                .onAppear { model.profileOnScreen = true }
        }
        .rootSheets(confirmRebuild: $confirmRebuild)
    }

    private var deckOnShow: DeckScreenState? {
        if case .deck(let id) = model.screen { decks.state(game: model.gameID, deck: id) } else { nil }
    }

    /// Opens a card's page on the stack of the screen shown, from its sheet.
    private func open(_ page: CardPage) {
        let game = model.gameID, screen = model.screen
        let path: Binding<NavigationPath>
        switch screen {
        case .collection: path = Bindable(collection.state(game: game)).path
        case .forSale: path = Bindable(forSale.state(game: game)).path
        case .wanted: path = Bindable(wanted.state(game: game)).path
        case .sets: path = Bindable(sets.state(game: game)).path
        case .allCards: path = Bindable(catalog.state(game: game, search: model.options.search)).path
        case .deck(let id): path = Bindable(decks.state(game: game, deck: id)).path
        // The deck list and the events show no card.
        case .decks, .events: return
        }
        path.kept(on: screen, in: model).wrappedValue.append(page)
    }

    /// The screen a tab shows: the model's screen when it belongs to the tab, else the tab's last screen (or root).
    private func shown(in tab: PhoneTab) -> Screen {
        PhoneTabs.tab(of: model.screen) == tab ? model.screen : PhoneTabs.screen(for: tab, last: last)
    }

    /// A tab's stacks, with the message after a change over their bottom and the status line above the tab bar.
    private func tabContent(_ tab: PhoneTab) -> some View {
        stacks(of: shown(in: tab))
            // Around the stack, so it stays over pushed pages; before the inset, so it stands above the status line.
            // Above a deck's closed panel; over the open one only what that does not show itself.
            .overlay(alignment: .bottom) {
                if tab != .decks || !model.panelShowsChange {
                    ChangeMessageView().padding(.bottom, tab == .decks && !model.deckPanelOpen ? model.deckPanelHeight : 0)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { PhoneStatusLine() }
    }

    @ViewBuilder
    private func stacks(of screen: Screen) -> some View {
        let game = model.gameID
        switch screen {
        case .collection:
            let state = collection.state(game: game)
            ListStack(path: Bindable(state).path.kept(on: .collection, in: model)) {
                CollectionView(state: state).phoneRootToolbar()
            }
            .id(game)
        case .forSale:
            let state = forSale.state(game: game)
            ListStack(path: Bindable(state).path.kept(on: .forSale, in: model)) {
                ForSaleView(state: state).phoneRootToolbar(isPicking: state.picks != nil)
            }
            .pdfSaving(state.export, model: model)
            .id(game)
        case .wanted:
            let state = wanted.state(game: game)
            ListStack(path: Bindable(state).path.kept(on: .wanted, in: model)) {
                WantedView(state: state).phoneRootToolbar(isPicking: state.picks != nil)
            }
            .pdfSaving(state.export, model: model)
            .id(game)
        case .sets:
            let state = sets.state(game: game)
            ListStack(path: Bindable(state).path.kept(on: .sets, in: model)) {
                SetsView(state: state).phoneRootToolbar()
            }
            .id(game)
        case .allCards:
            CatalogStack(gameID: game, state: catalog.state(game: game, search: model.options.search),
                         confirmRebuild: $confirmRebuild)
                .id(game)
        case .decks:
            NavigationStack {
                DeckListView(activeDecks: activeDecks).phoneRootToolbar()
            }
            .id(game)
        case .events:
            let state = events.state(game: game)
            ListStack(path: Bindable(state).path.kept(on: .events, in: model)) {
                EventsView(state: state)
                    // The inner toolbar's items stand after the profile's picture.
                    .toolbar { ToolbarItem(placement: .topBarTrailing) { NewEventButton(gameID: game) } }
                    .phoneRootToolbar()
            }
            .id(game)
        case .deck(let id):
            let state = decks.state(game: game, deck: id)
            ListStack(path: Bindable(state).path.kept(on: .deck(id), in: model)) {
                DeckView(state: state)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        // The deck page is the Decks tab's second level: its leading button returns to the list, or to the
                        // event whose page opened it.
                        ToolbarItem(placement: .topBarLeading) {
                            Button {
                                model.screen = deckIsFromEvent ? .events : .decks
                            } label: {
                                Label(deckIsFromEvent ? "Events" : "Decks", systemImage: "chevron.backward")
                                    .labelStyle(.titleAndIcon)
                            }
                            .accessibilityIdentifier("deck-list-back")
                        }
                    }
            }
            .id("\(game)|\(id)")
        }
    }
}

/// Keeps the scene's `UndoManager` mirroring the library's newest step of the game on screen, for shake and the
/// three-finger swipe (`UndoGesture`). A view of its own, so a change does not compute the root's body again.
private struct UndoGestureKeeper: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var manager
    @State private var gesture = UndoGesture()

    /// What a sync follows. `changes` goes up at every change, undo and redo, so two steps of one name are told apart;
    /// the names also go away without one (another device's change ends the steps).
    private struct Key: Equatable {
        let manager: ObjectIdentifier?
        let game: String
        let changes: Int
        let undoName: ChangeName?
        let redoName: ChangeName?
    }

    /// No name under a sheet or a dialog: the gesture must not change what lies under it, and an action the manager
    /// runs for nothing would be used up.
    private var key: Key {
        Key(manager: manager.map(ObjectIdentifier.init), game: model.gameID, changes: model.library.changesSaid,
            undoName: model.gestureUndoName, redoName: model.gestureRedoName)
    }

    var body: some View {
        let key = key
        Color.clear
            .accessibilityHidden(true)
            .onChange(of: key, initial: true) {
                gesture.sync(manager, undoName: key.undoName, redoName: key.redoName,
                             undo: { model.undo() }, redo: { model.redo() })
            }
    }
}

extension View {
    /// The top bar of a tab's root (A54): the game menu leading, the profile's picture trailing; the title inline.
    /// `isPicking`: cards are being picked for an image, and the bar has "Cancel" and "Select All" instead.
    func phoneRootToolbar(isPicking: Bool = false) -> some View {
        modifier(PhoneRootToolbar(isPicking: isPicking))
    }
}

private struct PhoneRootToolbar: ViewModifier {
    let isPicking: Bool
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        content
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !isPicking {
                    ToolbarItem(placement: .topBarLeading) { GameMenu() }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            model.openProfile()
                        } label: {
                            Avatar(game: model.gameID, size: Theme.avatarSize)
                                .frame(width: Theme.toolHeight, height: Theme.toolHeight)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Profile")
                        .accessibilityIdentifier("profile-button")
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
            }
    }
}

/// A54: the game's name and a chevron, a menu of the followed games (G4). A control, not a selection: `Theme.text`.
struct GameMenu: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        // B8: the game shown is always one of the followed games.
        let shown = GameSelection.shown(asked: model.gameID, followed: model.followedGames.map(\.id))
        Menu {
            ForEach(model.followedGames) { game in
                Button {
                    model.gameID = game.id
                } label: {
                    if game.id == shown {
                        Label(game.name, systemImage: "checkmark")
                    } else {
                        Text(game.name)
                    }
                }
                .accessibilityIdentifier("game-menu-\(game.id)")
            }
        } label: {
            HStack(spacing: Theme.lineGap) {
                // "Magic", not "Magic: The Gathering": the whole name leaves no room for the page's title.
                Text(String((Games.game(shown)?.name ?? model.game.name).prefix { $0 != ":" }))
                    .font(Theme.sectionFont)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(Theme.labelFont)
            }
            .foregroundStyle(Theme.text)
        }
        .accessibilityIdentifier("game-menu")
    }
}

/// The status line above the tab bar: one line, only while there is something to say (`PhoneStatus.shows`). Its full
/// text is always in the profile.
private struct PhoneStatusLine: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(AppModel.self) private var model

    var body: some View {
        let downloading = model.backfillProgress != nil
        if PhoneStatus.shows(status: model.status, notice: model.statusNotice, downloading: downloading) {
            HStack(spacing: Theme.lineGap) {
                if model.statusNotice == nil && (model.status.isSyncing || downloading) {
                    ProgressView().controlSize(.small)
                }
                Text(model.statusLineText)
                    .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                    .truncationMode(.tail)
                    .accessibilityIdentifier("status-inset")
            }
            .font(Theme.labelFont)
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, Theme.lineGap * 2)
            .background(Theme.ground)
        }
    }
}

/// The Decks tab's root (D7, as the Mac's sidebar section): one row per deck of the game, in deck order (a drag changes
/// it, E6), each with its missing count trailing (an active deck that misses copies; the active decks are served in deck
/// order, E4), the line for decks this build cannot read, then "New Deck…". The counts come from the root's one join of
/// every active deck (`activeDecks`). A tap on a deck shows its page in the tab. The identifiers are the sidebar's.
struct DeckListView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let activeDecks: DeckJoin

    var body: some View {
        let library = model.library, game = model.gameID
        let read = activeDecks.read(game: game), decks = model.decksInPlay(game: game)
        let needs = DeckPage.needs(decks: decks, sharing: library.sharing(game: game), read: read)
        List {
            ForEach(decks) { deck in
                row(deck, missing: DeckPage.sidebarCount(deck, read: read,
                                                         available: DeckPage.available(to: deck, needs: needs, read: read)))
                    .phoneListRow()
            }
            // E6: a drag changes the deck order. Off while the game cannot change.
            .onMove(perform: library.canChange(game: game) ? { sources, destination in
                guard let source = sources.first, decks.indices.contains(source) else { return }
                library.moveDeck(game: game, id: decks[source].id, to: DeckPage.moveIndex(from: source, to: destination))
            } : nil)
            if let text = DeckPage.unreadableText(library.unreadableDecks(game: game)) {
                Text(text)
                    .font(Theme.panelLineFont)
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: Theme.phoneRowHeight, alignment: .leading)
                    .accessibilityIdentifier("sidebar-decks-unreadable")
                    .phoneListRow()
            }
            Button {
                model.openNewDeck(game: game)
            } label: {
                Text("New Deck…")
                    .font(Theme.panelFont)
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: Theme.phoneRowHeight, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .disabled(!library.canChange(game: game))
            .accessibilityIdentifier("sidebar-new-deck")
            .phoneListRow()
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.ground)
        .navigationTitle("Decks")
        .deckWords(GameSections.showsEvents(model.profile(of: game), game: game))
        // Review Focus 5: this game's problem, which the Mac's sidebar shows beside the Decks section.
        .safeAreaInset(edge: .top, spacing: 0) { LibraryLines(inSidebar: false) }
        // A container, so the identifier does not cover the lines' own identifiers (as `listScreen`).
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("decks-screen")
    }

    /// A deck's row: its name (one line, cut at the end) and what it misses, or that it is not active. At the accessibility
    /// text sizes the second stands under the first. A container, so the count keeps its own identifier.
    private func row(_ deck: Deck, missing: String?) -> some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                             : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Theme.columnGap))
        return layout {
            Text(deck.name)
                .foregroundStyle(Theme.body)
                .lineLimit(isLarge ? 2 : 1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            Group {
                if let missing {
                    Text("\(missing) missing")
                        .foregroundStyle(Theme.muted)
                        .accessibilityIdentifier("sidebar-deck-missing-\(deck.id)")
                } else if !deck.active {
                    Text("not active")
                        .foregroundStyle(Theme.faint)
                        .accessibilityIdentifier("sidebar-deck-inactive-\(deck.id)")
                }
            }
            .monospacedDigit()
            .fixedSize()
        }
        .font(Theme.panelFont)
        .frame(minHeight: Theme.phoneRowHeight)
        .contentShape(Rectangle())
        .onTapGesture { model.screen = .deck(deck.id) }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.screen = .deck(deck.id) }
        .accessibilityIdentifier("sidebar-deck-\(deck.id)")
    }
}

extension View {
    /// The words "Decks" and "Events" over either of them, in place of the bar's title; nothing in a game without events.
    @ViewBuilder func deckWords(_ hasEvents: Bool) -> some View {
        if hasEvents {
            toolbar(removing: .title)
                .safeAreaInset(edge: .top, spacing: 0) {
                    PhoneWords(words: [("Decks", .decks), ("Events", .events)], identifier: "events-switch")
                        .padding(.horizontal, Theme.margin)
                        .background(Theme.ground)
                }
        } else {
            self
        }
    }
}

private extension View {
    /// A row of the deck list on the page's ground: hairlines from margin to margin.
    func phoneListRow() -> some View {
        listRowBackground(Theme.ground)
            .listRowInsets(EdgeInsets(top: 0, leading: Theme.margin, bottom: 0, trailing: Theme.margin))
            .listRowSeparatorTint(Theme.rule)
            .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
            .alignmentGuide(.listRowSeparatorTrailing) { $0.width }
    }
}
#endif

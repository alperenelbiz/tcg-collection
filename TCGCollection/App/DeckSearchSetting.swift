import SwiftUI

/// The Mac's card search beside a deck: whether it shows and how wide it is, for every deck, kept on this device only
/// (preferences, as `deckViewMode`), never in the user folder. The widths are `DeckLayout`'s.
@Observable
final class DeckSearchSetting {
    static let openKey = "deckSearchOpen"
    static let widthKey = "deckSearchWidth"

    /// The search is wanted beside the deck. Open the first time.
    private(set) var isOpen: Bool
    /// Where the divider was left; nil: never moved.
    private(set) var width: CGFloat?
    /// The search was opened where there is no room beside the deck, so it lies over it. Not kept: a deck never opens hidden
    /// behind its search.
    private(set) var isOver = false
    /// What the deck's page measured last.
    private(set) var hasRoom = true
    /// A deck's two panes are on show: not under a card's page, not on another screen.
    var isOnShow = false
    /// Someone asked for the search: its field takes the keys as soon as it is there.
    var wantsFocus = false

    @ObservationIgnored private let defaults: UserDefaults
    /// The deck on show last.
    @ObservationIgnored private var deck: String?

    init(_ defaults: UserDefaults) {
        self.defaults = defaults
        isOpen = (defaults.object(forKey: Self.openKey) as? Bool) ?? true
        width = (defaults.object(forKey: Self.widthKey) as? Double).map { CGFloat($0) }
    }

    var isShown: Bool { isOver || (hasRoom && isOpen) }

    func show() {
        if hasRoom {
            setOpen(true)
        } else {
            isOver = true
        }
        wantsFocus = true
    }

    func hide() {
        // Closed over the deck, it still belongs beside it where there is room.
        if hasRoom { setOpen(false) }
        closeOver()
    }

    func toggle() { isShown ? hide() : show() }

    func closeOver() {
        isOver = false
        wantsFocus = false
    }

    /// A deck's page has come on show. The search over another one ends. (Not when that one leaves: with a card's page on it,
    /// it left before.)
    func shows(deck: String) {
        if let last = self.deck, last != deck { closeOver() }
        self.deck = deck
    }

    /// The page has measured its width. With room again, a search that lay over the deck stands beside it, and stays wanted.
    /// `keepsSearch`: with less room the search goes over the deck, not away.
    func measured(hasRoom: Bool, keepsSearch: Bool = false) {
        if !hasRoom, keepsSearch, isShown { isOver = true }
        if hasRoom, isOver {
            isOver = false
            setOpen(true)
        }
        if self.hasRoom != hasRoom { self.hasRoom = hasRoom }
    }

    func setWidth(_ width: CGFloat) {
        self.width = width
        defaults.set(Double(width), forKey: Self.widthKey)
    }

    private func setOpen(_ open: Bool) {
        isOpen = open
        defaults.set(open, forKey: Self.openKey)
    }
}

#if os(macOS)
/// View › Show Card Search. A view of its own, so a change redraws only this item.
struct DeckSearchCommand: View {
    let model: AppModel?

    var body: some View {
        Button(model?.deckSearch.isOnShow == true && model?.deckSearch.isShown == true ? "Hide Card Search" : "Show Card Search") {
            if let search = model?.deckSearch, search.isOnShow { search.toggle() }
        }
            .keyboardShortcut("f", modifiers: [.command, .option])
            // The shortcut works before a menu has opened, so the action looks for itself.
            .disabled(model?.deckSearch.isOnShow != true)
    }
}
#endif

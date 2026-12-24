import SwiftUI

/// The Mac's card search of the deck on show: whether it shows, and how wide it is. A deck always opens without it
/// (`AppModel.screen` closes it); only the width is kept, on this device (preferences, as `deckViewMode`), never in the user
/// folder. The widths are `DeckLayout`'s.
@Observable
final class DeckSearchSetting {
    static let widthKey = "deckSearchWidth"

    /// The search is wanted beside the deck.
    private(set) var isOpen = false
    /// Where the divider was left; nil: never moved.
    private(set) var width: CGFloat?
    /// The search was opened where there is no room beside the deck, so it lies over it.
    private(set) var isOver = false
    /// What the deck's page measured last.
    private(set) var hasRoom = true
    /// A deck's two panes are on show: not under a card's page, not on another screen.
    var isOnShow = false
    /// Someone asked for the search: its field takes the keys.
    var wantsFocus = false

    @ObservationIgnored private let defaults: UserDefaults

    init(_ defaults: UserDefaults) {
        self.defaults = defaults
        width = (defaults.object(forKey: Self.widthKey) as? Double).map { CGFloat($0) }
    }

    var isShown: Bool { isOver || (hasRoom && isOpen) }
    /// Not closed: it shows, or waits for room beside the deck.
    var isWanted: Bool { isOver || isOpen }

    func show() {
        if hasRoom { isOpen = true } else { isOver = true }
        wantsFocus = true
    }

    /// Also over the deck: with room again it does not come back by itself.
    func hide() {
        if isOpen { isOpen = false }
        if isOver { isOver = false }
        if wantsFocus { wantsFocus = false }
    }

    func toggle() { isShown ? hide() : show() }

    /// The page has measured its width. With room again, a search that lay over the deck stands beside it, and stays wanted.
    /// `keepsSearch`: with less room the search goes over the deck, not away.
    func measured(hasRoom: Bool, keepsSearch: Bool = false) {
        if !hasRoom, keepsSearch, isShown { isOver = true }
        if hasRoom, isOver {
            isOver = false
            isOpen = true
        }
        if self.hasRoom != hasRoom { self.hasRoom = hasRoom }
    }

    func setWidth(_ width: CGFloat) {
        self.width = width
        defaults.set(Double(width), forKey: Self.widthKey)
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

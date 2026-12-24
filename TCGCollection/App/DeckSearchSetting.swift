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
    var hasRoom = true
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
        if let last = self.deck, last != deck, isOver { closeOver() }
        self.deck = deck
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

    private var isDeck: Bool {
        if case .deck = model?.screen { true } else { false }
    }

    var body: some View {
        Button(isDeck && model?.deckSearch.isShown == true ? "Hide Card Search" : "Show Card Search") { model?.deckSearch.toggle() }
            .keyboardShortcut("f", modifiers: [.command, .option])
            .disabled(!isDeck)
    }
}
#endif

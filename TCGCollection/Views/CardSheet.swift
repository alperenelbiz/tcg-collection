#if os(iOS)
import SwiftUI

extension View {
    /// The iPhone's card sheet, on the root: one for every list, so another card changes the open sheet. `deck`: the deck
    /// of the screen shown, on its page and in its Add cards. `openPage` puts a page on the stack of the screen shown.
    func cardSheet(deck: DeckScreenState?, openPage: @escaping (CardPage) -> Void) -> some View {
        modifier(CardSheetPresenter(deck: deck, openPage: openPage))
    }
}

private struct CardSheetPresenter: ViewModifier {
    let deck: DeckScreenState?
    let openPage: (CardPage) -> Void
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        // Not `sheet(item:)`: a new item closes the sheet and opens another.
        content.sheet(isPresented: Binding(get: { model.cardSheet != nil }, set: { if !$0 { model.cardSheet = nil } }),
                      onDismiss: { model.cardSheetClosed() }) {
            CardSheet(deck: deck)
                .launchPhoneWidth(model)
                // The sheet goes first: it would lie over the page.
                .environment(\.openCardPage) { page in model.afterCardSheet(.page) { openPage(page) } }
                .environment(\.touchTarget, Theme.sheetTouchTarget)
                .environment(model)
                .preferredColorScheme(.dark)
                .onAppear { model.cardSheetOnScreen = true }
                // Beside `onDismiss`: that one never comes when another sheet was asked for under this one.
                .onDisappear { model.cardSheetClosed() }
        }
    }
}

/// The card panel over the lower half of the screen. The list above stays usable, until the sheet is dragged up.
private struct CardSheet: View {
    let deck: DeckScreenState?
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var detent = PresentationDetent.medium
    /// Shown while the sheet moves away: its card is nil by then.
    @State private var last: CardSelection?
    @State private var lastDeck: DeckScreenState?
    /// The detent's look. It follows once the finger has let go: nothing moves inside the sheet under it.
    @State private var isTall = false

    var body: some View {
        Group {
            if let selection = model.cardSheet ?? last {
                CardPanel(selection: selection, isTall: isTall) { model.cardSheet = $0 }
                    .environment(\.deckOnShow, model.cardSheet == nil ? lastDeck : deck)
                    // Another card starts at the panel's top.
                    .id("\(selection.gameID)|\(selection.id)")
            }
        }
        .onChange(of: model.cardSheet, initial: true) { _, now in
            guard let now else { return }
            last = now
            lastDeck = deck
        }
        .onChange(of: detent) { _, detent in
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { isTall = detent == .large }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height + $0.safeAreaInsets.top + $0.safeAreaInsets.bottom } action: {
            if detent == .medium { model.cardSheetHeight = $0 }
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        // A drag inside scrolls the counts; the grabber makes the sheet taller.
        .presentationContentInteraction(.scrolls)
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.surface)
    }
}

/// Ties a list's selection to the root's sheet: a selected card opens it, and no card stays selected without it. A list
/// that goes away (a page pushed over it, Back, another tab, another game) takes its sheet along.
struct CardSheetLink: ViewModifier {
    @Binding var selected: CardSelection?
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        content
            .onChange(of: selected) { _, now in
                guard let now, now != model.cardSheet else { return }
                // The same card with another printing in its cell: the open sheet follows, and nothing that waits is dropped.
                if model.cardSheet?.id == now.id { model.cardSheet = now } else { model.showCard(now) }
            }
            .onChange(of: model.cardSheet) { _, now in
                // The same card on another printing, chosen in the sheet, or no card.
                if selected != nil { selected = now?.id == selected?.id ? now : nil }
            }
            .onDisappear {
                guard selected != nil else { return }
                selected = nil
                model.cardSheet = nil
            }
    }
}

/// Room for the sheet under a list's last cards, and the selected card in sight above it.
struct RoomForCardSheet<ID: Hashable>: ViewModifier {
    /// The selected card, and its cell in the list; nil when it has none.
    let selected: String?
    let cell: ID?
    @Environment(AppModel.self) private var model
    /// The tab bar's room, which the list leaves free already.
    @State private var below: CGFloat = 0

    private struct Room: Equatable {
        let card: String?
        let height: CGFloat
    }

    func body(content: Content) -> some View {
        let room = Room(card: selected, height: selected == nil ? 0 : max(0, model.cardSheetHeight - below))
        ScrollViewReader { reader in
            content
                .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { below = $0 }
                // 0 and not nil: on iOS 27 the list came back 16 pt to the left after nil.
                .contentMargins(.bottom, room.height, for: .scrollContent)
                .onChange(of: room) { _, room in
                    guard room.height > 0, let cell else { return }
                    withAnimation { reader.scrollTo(cell, anchor: .bottom) }
                }
        }
    }
}
#endif

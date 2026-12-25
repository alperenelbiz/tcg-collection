#if os(macOS)
import SwiftUI

/// A list's cell with a control at its foot, over its count and price, which make room for it: seen with the pointer on the
/// cell or with the keyboard focus in it, and always there for VoiceOver, as in the deck's list (`DeckRow`). Nothing moves:
/// the control takes no room of its own. `cell` ends with a `CardCell`.
struct PointerControl<Cell: View, Control: View>: View {
    /// False while the game cannot change: the count and the price stay, and VoiceOver finds the control off.
    let canChange: Bool
    @ViewBuilder let cell: Cell
    @ViewBuilder let control: Control

    @State private var hovering = false
    @FocusState private var focused: Bool

    /// How far the control reaches under the cell: it is higher than the line it covers, and the name stays whole.
    private static var reach: CGFloat { Theme.pointerControlReach }

    var body: some View {
        let shows = canChange && (hovering || focused)
        cell
            .environment(\.hidesCellLine, shows)
            .padding(.bottom, Self.reach)
            .overlay(alignment: .bottom) {
                control
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .disabled(!canChange)
                    // As `DeckRow`'s: SwiftUI takes a view of no opacity from VoiceOver too.
                    .colorMultiply(shows ? .white : .black)
                    .opacity(shows ? 1 : 0.011)
            }
            .focused($focused)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .padding(.bottom, -Self.reach)
    }
}
#endif

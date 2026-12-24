import SwiftUI

/// What one gallery cell shows. The catalog passes a card ("3 printings", or "" for one printing, and the cheapest
/// price of its printings); the Collection passes a printing ("3" and that printing's price).
nonisolated struct CellContent: Sendable {
    /// The printing whose picture is shown; nil shows the neutral placeholder.
    let product: ProductRecord?
    let name: String
    /// The text left of the price; "" for none.
    let left: String
    let price: ShownPrice?
    /// `left` says how many copies the list is about: it stands out from the price. Else it is a label, in `muted`.
    var isCount = false
}

extension EnvironmentValues {
    /// The cell's count and price make room for a control over them (`PointerControl`).
    @Entry var hidesCellLine = false
}

/// One cell of a gallery (the cell rule of "The look, as rules"): the picture (59:86, radius 6), 7 pt below it the name
/// on one line, then one line with `left` and the price right-aligned. No badge, no box, no border. Hover puts
/// `surface` behind the cell with 6 pt padding. The selected card has a `text` ring around its picture. The caller makes
/// it a `SelectableCell` and gives it its identifier. `faded` (only on a set's page: a target the user lacks) draws the
/// picture and the texts at `Theme.fadedOpacity`; the hover background and the ring stay whole.
struct CardCell: View {
    let content: CellContent
    var faded = false
    var selected = false
    /// The hovered cell's ground; another one where the list itself is `surface`.
    var hoverFill = Theme.surface

    @Environment(\.hidesCellLine) private var hidesLine
    @State private var hovering = false

    /// The hover background reaches this far past the cell; with the 16 pt column gap two of them never touch.
    private static let hoverPadding: CGFloat = 6

    /// The opacity of the picture and the texts.
    nonisolated static func contentOpacity(faded: Bool) -> Double { faded ? Theme.fadedOpacity : 1 }

    var body: some View {
        let opacity = Self.contentOpacity(faded: faded)
        VStack(alignment: .leading, spacing: 0) {
            CardImage(product: content.product, size: .cell)
                .opacity(opacity)
                .overlay {
                    if selected {
                        RoundedRectangle(cornerRadius: Theme.pictureRadius + Theme.selectionRing)
                            .strokeBorder(Theme.text, lineWidth: Theme.selectionRing)
                            .padding(-Theme.selectionRing)
                    }
                }
            Text(content.name)
                .font(Theme.bodyFont.weight(.semibold))
                .foregroundStyle(Theme.body)
                .lineLimit(1)
                .truncationMode(.tail)
                .opacity(opacity)
                .padding(.top, 7)
            line
            .font(Theme.lineFont)
            .foregroundStyle(Theme.faint)
            .monospacedDigit()
            .opacity(hidesLine ? 0 : opacity)
            .padding(.top, 1)
        }
        .background {
            if hovering {
                RoundedRectangle(cornerRadius: Theme.pictureRadius + Self.hoverPadding)
                    .fill(hoverFill)
                    .padding(-Self.hoverPadding)
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }

    /// The count and the price. In one of the iPhone's three columns a long finish does not fit beside the price, and cut
    /// off two finishes look the same: the price then goes under it.
    @ViewBuilder private var line: some View {
        #if os(iOS)
        ViewThatFits(in: .horizontal) {
            oneLine
            VStack(alignment: .leading, spacing: 1) {
                left.lineLimit(2)
                Text(CardFacts.priceText(content.price)).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        #else
        oneLine
        #endif
    }

    private var left: some View {
        Text(content.left).foregroundStyle(content.isCount ? Theme.text : Theme.muted)
    }

    private var oneLine: some View {
        HStack(spacing: 4) {
            if !content.left.isEmpty { left.lineLimit(1) }
            Spacer(minLength: 0)
            Text(CardFacts.priceText(content.price))
                .lineLimit(1)
                .layoutPriority(1)
        }
    }
}

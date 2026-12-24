import SwiftUI

/// The deck summary (`DeckSummary`), for the iPhone's deck page and deck panel (the Mac has `DeckHeader`): the header, then the
/// buttons that look at a part of the deck. The caller gives it its width and margins, and fades the cards
/// (`DeckSummary.fades`).
struct DeckSummaryView: View {
    let summary: DeckSummary
    @Binding var focus: DeckFocus?
    /// Under the header, one line each. Off where the section titles stand beside their warnings.
    var showsWarnings = false

    var body: some View {
        VStack(alignment: .leading, spacing: DeckSummaryHeader.gap) {
            DeckSummaryHeader(summary: summary)
            if showsWarnings {
                ForEach(summary.warnings, id: \.self) { warning in
                    Text(warning)
                        .font(Theme.panelLineFont)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("deck-summary-warning")
                }
            }
            DeckFocusButtons(summary: summary, focus: $focus)
        }
    }
}

/// "49 of 100 · 51 to go", the price, the progress bar, and the sections of a format that counts them one by one.
/// VoiceOver reads it as one sentence.
struct DeckSummaryHeader: View {
    static let gap: CGFloat = 8
    private static let barHeight: CGFloat = 4

    let summary: DeckSummary
    /// The sections one by one; off in the iPhone's closed deck panel.
    var showsParts = true

    var body: some View {
        VStack(alignment: .leading, spacing: Self.gap) {
            // The price goes under the count where the two do not fit side by side.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Theme.deckRowGap) {
                    count.lineLimit(1).fixedSize()
                    Spacer(minLength: 0)
                    price.lineLimit(1).fixedSize()
                }
                VStack(alignment: .leading, spacing: 2) {
                    count
                    price
                }
            }
            bar
            if showsParts, !summary.parts.isEmpty {
                FlowLayout(spacing: Theme.deckRowGap, lineSpacing: Theme.lineGap) {
                    ForEach(summary.parts) { part in
                        Text("\(Text(part.name).foregroundStyle(Theme.muted)) \(Text("\(part.count)").foregroundStyle(Theme.text)) \(Text(part.text).foregroundStyle(Theme.muted))")
                    }
                }
                .font(Theme.panelLineFont)
            }
        }
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary.sentence)
        .accessibilityIdentifier("deck-summary")
    }

    private var count: some View {
        Text("\(Text("\(summary.count)").font(Theme.summaryCountFont).foregroundStyle(Theme.text)) \(Text(summary.text).font(Theme.panelFont).foregroundStyle(Theme.muted))")
    }

    private var price: some View {
        let note = summary.priceNote.map { Text(" \($0)").font(Theme.panelLineFont).foregroundStyle(Theme.muted) } ?? Text("")
        return Text("\(Text(summary.price ?? "").font(Theme.panelFont).foregroundStyle(Theme.text))\(note)")
    }

    private var bar: some View {
        Capsule()
            .fill(Theme.raised)
            .frame(height: Self.barHeight)
            .overlay {
                GeometryReader { bar in
                    Capsule()
                        .fill(Theme.text)
                        .frame(width: bar.size.width * summary.progress)
                }
            }
    }
}

/// "3 missing · $36.10", then a button per card type and section with its count. A press looks at those cards, a second
/// press ends that. The Mac wraps them; the iPhone scrolls them in one row, up to the screen's edge (`margin`).
struct DeckFocusButtons: View {
    let summary: DeckSummary
    @Binding var focus: DeckFocus?
    #if os(iOS)
    /// The caller's side margin: the row scrolls through it.
    var margin: CGFloat = Theme.margin
    #endif

    var body: some View {
        if summary.missing > 0 || !summary.buttons.isEmpty {
            #if os(iOS)
            ScrollView(.horizontal) {
                HStack(spacing: Theme.lineGap * 2) { buttons }
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, margin, for: .scrollContent)
            .padding(.horizontal, -margin)
            #else
            FlowLayout(spacing: Theme.lineGap * 2, lineSpacing: Theme.lineGap * 2) { buttons }
            #endif
        }
    }

    @ViewBuilder private var buttons: some View {
        if let text = summary.missingText {
            button(.missing, label: Text(text), spoken: text)
        }
        ForEach(summary.buttons) { button in
            self.button(button.focus, label: Text("\(button.name) \(Text("\(button.count)").foregroundStyle(isOn(button.focus) ? Theme.ground : Theme.muted))"),
                        spoken: "\(button.name), \(button.count)")
        }
    }

    private func isOn(_ focus: DeckFocus) -> Bool { summary.valid(self.focus) == focus }

    private func button(_ target: DeckFocus, label: Text, spoken: String) -> some View {
        let on = isOn(target)
        return Button { focus = on ? nil : target } label: { label.lineLimit(1) }
            .buttonStyle(FocusButtonStyle(isOn: on, isMissing: target == .missing))
            .accessibilityLabel(spoken)
            .accessibilityHint(on ? "Shows all cards alike" : "Fades the other cards")
            .accessibilityAddTraits(on ? .isSelected : [])
            .accessibilityIdentifier("deck-focus-\(target.id)")
    }
}

/// A capsule on `raised`; the pressed-in one is inverted, not in the accent. "Missing" is red.
private struct FocusButtonStyle: ButtonStyle {
    let isOn: Bool
    let isMissing: Bool

    func makeBody(configuration: Configuration) -> some View {
        let color = isMissing ? Theme.riskText : Theme.text
        configuration.label
            .font(Theme.panelLineFont)
            .monospacedDigit()
            .foregroundStyle(isOn ? Theme.ground : color)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(isOn ? color : Theme.raised, in: Capsule())
            .opacity(configuration.isPressed ? 0.6 : 1)
            #if os(iOS)
            .frame(minHeight: CountControl.height)
            #endif
            .contentShape(Rectangle())
            .fixedSize()
    }
}

/// Lays its views out in lines, as words of a text. A view wider than the line gets the line's width.
struct FlowLayout: Layout {
    let spacing: CGFloat
    let lineSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = frames(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, frames(subviews, width: bounds.width)) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func frames(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        var x: CGFloat = 0, y: CGFloat = 0, height: CGFloat = 0
        return subviews.map { view in
            var size = view.sizeThatFits(.unspecified)
            if size.width > width { size = view.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            // Half a point: a width that went through the layout may come back rounded.
            if x > 0, x + size.width > width + 0.5 {
                x = 0
                y += height + lineSpacing
                height = 0
            }
            defer {
                x += size.width + spacing
                height = max(height, size.height)
            }
            return CGRect(origin: CGPoint(x: x, y: y), size: size)
        }
    }
}

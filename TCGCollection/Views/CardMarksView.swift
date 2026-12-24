import SwiftUI

/// A card's marks in a row. Hidden from VoiceOver: the row's label says what they show.
struct CardMarksView: View {
    let marks: [CardMark]

    var body: some View {
        HStack(spacing: Theme.markSpacing) {
            ForEach(marks.indices, id: \.self) { index in
                mark(marks[index])
            }
        }
        .fixedSize()
        .accessibilityHidden(true)
    }

    @ViewBuilder private func mark(_ mark: CardMark) -> some View {
        switch mark {
        case .note(let text):
            Text(text)
                .font(Theme.lineFont)
                .foregroundStyle(Theme.muted)
                .padding(.trailing, Theme.markSpacing)
        case .number(let text, let tint):
            circle(tint) { Text(text).font(Theme.markNumberFont) }
        case .domain(let domain):
            circle(domain.tint) { Image(systemName: domain.symbol).font(Theme.markSymbolFont) }
        case .frame(let tint):
            RoundedRectangle(cornerRadius: Theme.markFrameRadius)
                .fill(Theme.mark(tint))
                .frame(width: Theme.markFrameWidth, height: Theme.markFrameHeight)
        }
    }

    private func circle(_ tint: MarkTint, @ViewBuilder content: () -> some View) -> some View {
        content()
            .foregroundStyle(Theme.markInk(tint))
            .frame(width: Theme.markSize, height: Theme.markSize)
            .background(Theme.mark(tint), in: Circle())
    }
}

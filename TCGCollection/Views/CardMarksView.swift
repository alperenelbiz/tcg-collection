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
            circle(domain.tint) { Color.clear }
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

/// A legend's domains before its name in the events and the profile: smaller than a card's marks. Hidden from VoiceOver.
struct DomainDots: View {
    let domains: [Domain]

    var body: some View {
        HStack(spacing: Theme.dotSpacing) {
            ForEach(domains.indices, id: \.self) { index in
                Circle().fill(Theme.mark(domains[index].tint)).frame(width: Theme.dotSize, height: Theme.dotSize)
            }
        }
        .fixedSize()
        .accessibilityHidden(true)
    }
}

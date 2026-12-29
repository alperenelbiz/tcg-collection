import SwiftUI

/// "**Rounds**  2 of 3      Swiss, best of 1", on a line.
struct SectionHeading<Trailing: View>: View {
    let title: String
    var count: String?
    @ViewBuilder let trailing: Trailing

    var body: some View {
        let title = Text("\(Text(title).fontWeight(.semibold).foregroundStyle(Theme.text))  \(Text(count ?? "").foregroundStyle(Theme.faint))")
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.deckRowSpacing) {
                title.lineLimit(1)
                Spacer(minLength: 0)
                trailing.fixedSize()
            }
            VStack(alignment: .leading, spacing: 0) {
                title
                trailing
            }
        }
        .font(Theme.panelFont)
        .monospacedDigit()
        .frame(maxWidth: .infinity, minHeight: Theme.sectionHeadingHeight, alignment: .leading)
        .overlay(alignment: .bottom) { Theme.ruleStrong.frame(height: 1) }
        .modifier(OneHeader(applies: Trailing.self == Text?.self))
        .padding(.top, Theme.sectionHeadingGap)
    }
}

extension SectionHeading where Trailing == Text? {
    init(title: String, count: String? = nil, trailing: String? = nil) {
        self.init(title: title, count: count) { trailing.map { Text($0).foregroundStyle(Theme.muted) } }
    }
}

/// A heading of texts is read as one; a tool in it stays a control of its own.
private struct OneHeader: ViewModifier {
    let applies: Bool

    func body(content: Content) -> some View {
        if applies {
            content.accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
        } else {
            content.accessibilityElement(children: .contain)
        }
    }
}

/// "Store   Sample Game Shop" on a hairline; at the accessibility text sizes the value stands under its label.
struct LabelledRow<Value: View>: View {
    let label: String
    /// On a hairline; not a row whose value has an edge of its own.
    var isRuled = true
    @ViewBuilder let value: Value
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var width = Theme.formLabelWidth

    var body: some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Theme.deckRowSpacing))
        layout {
            Text(label)
                .foregroundStyle(Theme.muted)
                .frame(width: isLarge ? nil : width, alignment: .leading)
                .padding(.top, isLarge ? 8 : 0)
            value.frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(Theme.panelFont)
        .frame(maxWidth: .infinity, minHeight: Theme.formRowHeight, alignment: .leading)
        .overlay(alignment: .bottom) { if isRuled { Theme.rule.frame(height: 1).accessibilityHidden(true) } }
    }
}

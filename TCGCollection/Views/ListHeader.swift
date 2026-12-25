#if os(macOS)
import SwiftUI

/// The top of a list's page on the Mac, up to the window's top edge, as a deck's (`DeckHeader`): the list's name and one line
/// of facts.
struct ListHeader: View {
    let name: String
    /// Empty until the list is read, and for a list without cards.
    let facts: [ListFact]
    /// The missing ones are on show alone.
    var showsMissing = false
    /// A press on what is missing. Nil: that fact is a text.
    var onMissing: (() -> Void)?
    /// Pushed on a list: the name leaves room for the system's Back; the facts stand under it.
    var isPushed = false

    /// The window's buttons and the sidebar's stand at the left end while the sidebar is hidden.
    private static let windowButtonsWidth: CGFloat = 150

    var body: some View {
        GeometryReader { geometry in
            let leading = max(Theme.deckMargin, Self.windowButtonsWidth - geometry.frame(in: .global).minX)
            let room = max(geometry.size.width - leading - Theme.deckMargin, 0)
            let back = isPushed ? Theme.backWidth : 0
            VStack(alignment: .leading, spacing: 0) {
                Text(name)
                    .font(Theme.deckTitleFont)
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(name)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("list-header-name")
                    .frame(maxWidth: max(room - back, 0), alignment: .leading)
                    .padding(.leading, back)
                if !facts.isEmpty {
                    ListFactsLine(facts: facts, showsMissing: showsMissing, onMissing: onMissing)
                        // One line or two, about the same middle.
                        .frame(maxWidth: room, minHeight: 44, alignment: .leading)
                }
            }
            .padding(.leading, leading)
            .padding(.top, 16)
        }
        .frame(height: Theme.deckHeaderHeight)
        .background(Theme.ground)
        .overlay(alignment: .bottom) { Theme.rule.frame(height: 1).accessibilityHidden(true) }
        .contentShape(Rectangle())
        // It stands where a title bar would.
        .gesture(WindowDragGesture())
        .allowsWindowActivationEvents(true)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("list-header")
    }
}

/// "1,284 cards   906 printings", "187 owned   225 missing $1,240.50".
private struct ListFactsLine: View {
    let facts: [ListFact]
    let showsMissing: Bool
    let onMissing: (() -> Void)?

    var body: some View {
        // Closer together, then on two lines, before anything is cut.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 22) { parts(spacing: 22) }
            HStack(spacing: 10) { parts(spacing: 10) }
            FlowLayout(spacing: 10, lineSpacing: 0) { parts(spacing: 10) }
        }
        .font(Theme.bodyFont)
        .monospacedDigit()
        .lineLimit(1)
    }

    @ViewBuilder private func parts(spacing: CGFloat) -> some View {
        let missing = facts.first(where: \.isMissing), others = facts.filter { !$0.isMissing }
        // One element for VoiceOver: a missing part that can be pressed is one of its own.
        let read = onMissing == nil ? facts : others
        HStack(spacing: spacing) {
            ForEach(Array(others.enumerated()), id: \.offset) { _, fact in
                Text(text(fact))
                    // "906 printings found" is read as one.
                    .padding(.leading, fact.word == "found" ? 4 - spacing : 0)
                    .help(fact.note.map { "\([fact.number, fact.word].filter { !$0.isEmpty }.joined(separator: " ")) + \($0)" } ?? "")
            }
            if let missing, onMissing == nil { missingText(missing) }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ListFacts.text(read))
        .accessibilityAddTraits(.isStaticText)
        .accessibilityIdentifier("list-header-facts")
        if let missing, let onMissing { missingButton(missing, press: onMissing) }
    }

    private func text(_ fact: ListFact) -> AttributedString {
        var number = AttributedString(fact.number), word = AttributedString(fact.word)
        number.font = Theme.bodyFont.weight(.semibold)
        number.foregroundColor = Theme.text
        word.foregroundColor = Theme.muted
        return fact.number.isEmpty || fact.word.isEmpty ? number + word : number + AttributedString(" ") + word
    }

    private func missingText(_ fact: ListFact) -> some View {
        Text("\(Text("\(fact.number) \(fact.word)").fontWeight(.semibold))\(fact.cost.map { " \($0)" } ?? "")")
            .foregroundStyle(Theme.riskText)
            .help(fact.note.map { "+ \($0)" } ?? "")
    }

    private func missingButton(_ fact: ListFact, press: @escaping () -> Void) -> some View {
        Button(action: press) {
            missingText(fact)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(showsMissing ? Theme.raised : .clear, in: RoundedRectangle(cornerRadius: Theme.pictureRadius))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        // The fill reaches past the text, which stands where the other facts do.
        .padding(.horizontal, -6)
        .padding(.vertical, -2)
        .accessibilityLabel(ListFacts.text([fact]))
        .accessibilityHint(showsMissing ? "Shows all cards" : "Shows only the missing cards")
        .accessibilityAddTraits(showsMissing ? .isSelected : [])
        .accessibilityIdentifier("set-missing")
    }
}

extension View {
    /// The page under a list's header, which draws under the title bar. The window keeps its buttons, its toolbar and its
    /// title (Mission Control, the Window menu), without the bar's own ground and text. No header: an ordinary page.
    /// Beside it the panel begins at the window's top too: `reachesWindowTop`, outside the page's `cardInspector`.
    func listPage(_ header: ListHeader?) -> some View {
        VStack(spacing: 0) {
            if let header { header }
            self
        }
        .environment(\.pageMargin, header == nil ? Theme.margin : Theme.deckMargin)
        .ignoresSafeArea(.container, edges: header == nil ? [] : .top)
        .toolbar(removing: header == nil ? nil : .title)
        .toolbarBackgroundVisibility(header == nil ? .automatic : .hidden, for: .windowToolbar)
    }
}
#endif

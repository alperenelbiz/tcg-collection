#if os(iOS)
import SwiftUI

extension View {
    /// The top of a list on the iPhone, above its cells: what the list holds (`<list>-totals`) and its tools. In the Collection
    /// tab the words "Collection" and "For sale" stand over them (`isInCollectionTab`).
    ///
    /// While the card sheet or the keyboard is up, only the facts stay: the cells need the room. `keepsTools`: except on the
    /// search tab, whose filters belong to the typing. `clear` stays beside the facts then. A tap on what is missing calls `onMissing`.
    func phoneListHeader<Tools: View>(facts: [ListFact], identifier: String, isInCollectionTab: Bool = false, keepsTools: Bool = false,
                                      clear: PhoneClearButton? = nil, showsMissing: Bool = false, onMissing: (() -> Void)? = nil,
                                      @ViewBuilder tools: @escaping () -> Tools) -> some View {
        modifier(PhoneListHeader(facts: facts, identifier: identifier, isInCollectionTab: isInCollectionTab, keepsTools: keepsTools,
                                 clear: clear, showsMissing: showsMissing, onMissing: onMissing, tools: tools))
    }
}

private struct PhoneListHeader<Tools: View>: ViewModifier {
    let facts: [ListFact]
    let identifier: String
    let isInCollectionTab: Bool
    let keepsTools: Bool
    let clear: PhoneClearButton?
    let showsMissing: Bool
    let onMissing: (() -> Void)?
    @ViewBuilder let tools: () -> Tools
    @Environment(AppModel.self) private var model
    @State private var typing = false

    func body(content: Content) -> some View {
        let isSmall = typing || model.cardSheet != nil
        content
            // The first row on show stays the first when the header changes its height.
            .defaultScrollAnchor(.top, for: .sizeChanges)
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    if isInCollectionTab, !isSmall {
                        PhoneWords(words: [("Collection", .collection), ("For sale", .forSale)], identifier: "collection-switch")
                    }
                    HStack(spacing: Theme.toolGap) {
                        if !facts.isEmpty {
                            PhoneListFacts(facts: facts, identifier: identifier, showsMissing: showsMissing, onMissing: onMissing)
                                // A fact to tap has a touch target of its own beside the tools.
                                .frame(minHeight: onMissing != nil && !isSmall ? Theme.toolHeight : nil)
                                .padding(.vertical, isSmall ? Theme.lineGap : 0)
                        }
                        if isSmall, !keepsTools { clear }
                    }
                    if !isSmall || keepsTools { PhoneListTools(tools: tools) }
                }
                .padding(.horizontal, Theme.margin)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.ground)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in typing = true }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in typing = false }
    }
}

/// "**Collection**  For sale", "Decks  **Events**": the two screens of a tab, each with its own stack, and "Undo" beside them.
struct PhoneWords: View {
    let words: [(title: String, screen: Screen)]
    let identifier: String
    @Environment(AppModel.self) private var model

    var body: some View {
        // Under another tab the first one stays on.
        let shown = words.first { $0.screen == model.screen } ?? words[0]
        HStack(alignment: .top, spacing: Theme.toolGap) {
            FlowLayout(spacing: Theme.listTitleGap, lineSpacing: 0) {
                ForEach(words, id: \.screen) { word($0, isOn: $0.screen == shown.screen) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(identifier)
            Spacer(minLength: 0)
            // Not in the bar: there it pushed Quick Add's `+` into the system's overflow menu.
            UndoButton()
                .buttonStyle(.plain)
                .foregroundStyle(Theme.text)
                .font(Theme.listTitleFont.weight(.regular))
                .imageScale(.small)
                .frame(minWidth: Theme.toolHeight, minHeight: Theme.toolHeight, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func word(_ word: (title: String, screen: Screen), isOn: Bool) -> some View {
        Button { model.screen = word.screen } label: {
            Text(word.title)
                .font(Theme.listTitleFont)
                .foregroundStyle(isOn ? Theme.text : Theme.faint)
                .frame(minHeight: Theme.toolHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? [.isSelected, .isHeader] : [])
    }
}

/// The tools in one line, closer together before one of them goes to a line of its own.
private struct PhoneListTools<Tools: View>: View {
    @ViewBuilder let tools: () -> Tools

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.toolGap) { tools() }
            HStack(spacing: Theme.toolGapNarrow) { tools() }
            PhoneToolLine { tools() }
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        // As the deck page's tools: larger, they would take the cards' room.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

/// "**1,284** cards  **906** printings", "**187** owned  **225 missing** $1,240.50", on more lines where they do not fit.
struct PhoneListFacts: View {
    let facts: [ListFact]
    let identifier: String
    var showsMissing = false
    var onMissing: (() -> Void)?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.factGap) { parts }
            FlowLayout(spacing: Theme.factGap, lineSpacing: 2) { parts }
        }
        .font(Theme.panelFont)
        .monospacedDigit()
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    /// For VoiceOver the facts are one text; a missing part that can be tapped is a button beside it.
    @ViewBuilder private var parts: some View {
        ForEach(Array(facts.enumerated()), id: \.offset) { index, fact in
            if fact.isMissing, let onMissing {
                missing(fact, press: onMissing)
            } else {
                Text(text(fact))
                    .accessibilityLabel(ListFacts.text(facts))
                    .accessibilityHint(Self.notes(facts))
                    .accessibilityHidden(index > 0)
                    .accessibilityIdentifier(index == 0 ? identifier : "")
            }
        }
    }

    /// What has no place on the screen: "2 without a price".
    private static func notes(_ facts: [ListFact]) -> String { facts.compactMap(\.note).joined(separator: ", ") }

    private func text(_ fact: ListFact) -> AttributedString {
        var number = AttributedString(fact.number), word = AttributedString(fact.word)
        number.font = Theme.panelFont.weight(.semibold)
        number.foregroundColor = Theme.text
        word.foregroundColor = Theme.muted
        return fact.number.isEmpty || fact.word.isEmpty ? number + word : number + AttributedString(" ") + word
    }

    private func missing(_ fact: ListFact, press: @escaping () -> Void) -> some View {
        let text = Text("\(Text("\(fact.number) \(fact.word)").fontWeight(.semibold))\(fact.cost.map { " \($0)" } ?? "")")
        // The text alone has a place in the line; the touch target reaches past it.
        return text.hidden()
            .fixedSize()
            .accessibilityHidden(true)
            .overlay {
                Button(action: press) {
                    text
                        .foregroundStyle(Theme.riskText)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(showsMissing ? Theme.raised : .clear, in: RoundedRectangle(cornerRadius: Theme.pictureRadius))
                        .frame(minHeight: Theme.toolHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .fixedSize()
                .accessibilityLabel(ListFacts.text([fact]))
                .accessibilityHint(showsMissing ? "Shows all cards" : "Shows only the missing cards")
                .accessibilityAddTraits(showsMissing ? .isSelected : [])
                .accessibilityIdentifier("set-missing")
            }
    }
}

/// "Clear", after the filters while one is on.
struct PhoneClearButton: View {
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("Clear")
                .font(Theme.panelFont)
                .foregroundStyle(Theme.muted)
                .frame(minHeight: Theme.toolHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Clear filters")
        .accessibilityIdentifier(identifier)
    }
}

/// The round white `+` on a card's picture, and at the left how many the deck has of it (`count`, from one copy). It lies over
/// a `CardCell`: the picture is the cell's top. Without a count there is no badge.
struct PictureAddButton: View {
    var count: Int?
    let label: String
    let identifier: String
    let add: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        ZStack {
            Button(action: add) {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(isEnabled ? Theme.ground : Theme.faint)
                    .frame(width: Theme.pictureAddSize, height: Theme.pictureAddSize)
                    .background(isEnabled ? Theme.text : Theme.surface, in: Circle())
                    .frame(width: Theme.toolHeight, height: Theme.toolHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add one \(label)")
            .accessibilityValue(count.map { "\($0) in the deck" } ?? "")
            .accessibilityIdentifier(identifier)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            if let count, count > 0 {
                Text("\(count)")
                    .font(Theme.panelFont.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 6)
                    .frame(minWidth: Theme.pictureBadgeSize, minHeight: Theme.pictureBadgeSize)
                    .background(Theme.ground, in: RoundedRectangle(cornerRadius: Theme.pictureBadgeRadius))
                    .allowsHitTesting(false)
                    // The button's value says it.
                    .accessibilityHidden(true)
                    // On a line with the drawn button.
                    .padding((Theme.toolHeight - Theme.pictureAddSize) / 2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .aspectRatio(PictureSize.cell.aspectRatio, contentMode: .fit)
    }
}
#endif

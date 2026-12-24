import SwiftUI

// Quick Add's parts, shared by the Mac's inspector (`QuickAddPanel`) and the iPhone's sheet (`QuickAddSheet`).

/// The Collection's main button.
struct QuickAddButton: View {
    @Environment(AppModel.self) private var model
    #if os(macOS)
    /// In a window without the focus the system takes the accent away: a dark symbol could not be seen.
    @Environment(\.appearsActive) private var isActive
    #else
    private let isActive = true
    #endif

    var body: some View {
        Button { model.openQuickAdd() } label: {
            Label("Quick Add", systemImage: "plus")
                .fontWeight(.semibold)
                .foregroundStyle(isActive ? Theme.ground : Theme.text)
        }
        .buttonStyle(.glassProminent)
        .tint(Theme.text)
        .help("Quick Add")
        .accessibilityIdentifier("quick-add-open")
    }
}

/// The chosen set, as a button that opens the search for another one.
struct QuickAddSetButton: View {
    let quickAdd: QuickAddModel
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.lineGap) {
                Text(quickAdd.set?.name ?? "Choose a set")
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
                #if os(iOS)
                Image(systemName: "chevron.down")
                    .imageScale(.small)
                    .foregroundStyle(Theme.muted)
                    .accessibilityHidden(true)
                #endif
            }
        }
        #if os(iOS)
        .buttonStyle(FieldButtonStyle(font: Theme.panelFont, fills: true))
        #else
        .buttonStyle(QuickAddChoiceStyle(fills: true))
        #endif
        .accessibilityLabel(quickAdd.set.map { "Set, \($0.name)" } ?? "Choose a set")
        .accessibilityIdentifier("quick-add-set")
    }
}

/// The search for a set: a field, and the sets under it, the ones used last first. Enter takes the marked one.
struct QuickAddSetSearch: View {
    let quickAdd: QuickAddModel
    /// A set was chosen, or none.
    let done: () -> Void

    @State private var text = ""
    @State private var marked = 0
    @FocusState private var focused: Bool

    var body: some View {
        let sets = quickAdd.sets(matching: text)
        VStack(alignment: .leading, spacing: Theme.lineGap * 2) {
            HStack(spacing: Theme.lineGap * 2) {
                TextField("Search a set", text: $text)
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                    .focused($focused)
                    .onSubmit { if sets.indices.contains(marked) { take(sets[marked]) } }
                    .onKeyPress(.downArrow) { move(1, sets.count) }
                    .onKeyPress(.upArrow) { move(-1, sets.count) }
                    .onKeyPress(.escape) {
                        done()
                        return .handled
                    }
                    .padding(.horizontal, 10)
                    #if os(iOS)
                    .frame(minHeight: CountControl.height)
                    .background(Theme.ground, in: RoundedRectangle(cornerRadius: Theme.pictureRadius))
                    #else
                    .frame(minHeight: Theme.quickAddChoiceHeight)
                    .background(Theme.field, in: RoundedRectangle(cornerRadius: Theme.quickAddRadius))
                    .overlay(RoundedRectangle(cornerRadius: Theme.quickAddRadius).strokeBorder(Theme.ruleStrong))
                    #endif
                    .accessibilityIdentifier("quick-add-set-field")
                Button("Cancel", action: done)
                    #if os(iOS)
                    .buttonStyle(FieldButtonStyle(font: Theme.panelFont))
                    #else
                    .buttonStyle(QuickAddChoiceStyle())
                    #endif
                    .accessibilityIdentifier("quick-add-set-cancel")
            }
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(sets.enumerated()), id: \.element.groupID) { index, set in
                            row(set, isMarked: index == marked)
                        }
                        if sets.isEmpty {
                            Text("No set matches \"\(text)\".")
                                .foregroundStyle(Theme.muted)
                                .accessibilityIdentifier("quick-add-no-set")
                        }
                    }
                }
                .onChange(of: marked) { _, marked in
                    if sets.indices.contains(marked) { reader.scrollTo(sets[marked].groupID) }
                }
            }
        }
        .font(Theme.panelFont)
        .foregroundStyle(Theme.text)
        .onChange(of: text) { marked = 0 }
        // In a turn of its own: in this one the field is not in the Mac's window yet, and the keys went nowhere.
        .onAppear { Task { focused = true } }
    }

    private func row(_ set: SetRecord, isMarked: Bool) -> some View {
        Button { take(set) } label: {
            HStack(spacing: Theme.lineGap * 2) {
                Text(set.name)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Text(set.abbreviation)
                    .foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, Theme.lineGap)
            .frame(maxWidth: .infinity, minHeight: Theme.quickAddSetRow, alignment: .leading)
            .background(isMarked ? Theme.selectedRow : .clear, in: RoundedRectangle(cornerRadius: Theme.pictureRadius))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isMarked ? .isSelected : [])
        .accessibilityIdentifier("quick-add-set-\(set.groupID)")
    }

    private func take(_ set: SetRecord) {
        quickAdd.choose(set: set.groupID)
        done()
    }

    private func move(_ step: Int, _ count: Int) -> KeyPress.Result {
        guard count > 0 else { return .ignored }
        marked = min(max(marked + step, 0), count - 1)
        return .handled
    }
}

/// The finish for the next cards; nothing where the set's cards come in one.
struct QuickAddFinishPicker: View {
    let quickAdd: QuickAddModel
    /// The Mac: under the set, over the panel's width.
    var fills = false

    var body: some View {
        let finishes = quickAdd.finishes
        if finishes.count > 1 {
            #if os(iOS)
            // As segments where their names fit, else a menu.
            ViewThatFits(in: .horizontal) {
                segments(finishes)
                picker(finishes).pickerStyle(.menu)
                    .frame(maxWidth: .infinity, minHeight: CountControl.height)
            }
            .labelsHidden()
            .buttonSizing(.flexible)
            .tint(Theme.faint)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("quick-add-finish")
            #else
            Menu {
                picker(finishes).pickerStyle(.inline).labelsHidden()
            } label: {
                Text(quickAdd.finish).lineLimit(1)
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(QuickAddChoiceStyle(fills: fills))
            .fixedSize(horizontal: !fills, vertical: true)
            .accessibilityLabel("Finish, \(quickAdd.finish)")
            .accessibilityIdentifier("quick-add-finish")
            #endif
        }
    }

    #if os(iOS)
    /// The system's segments are 32 pt tall, whatever room they get.
    private func segments(_ finishes: [String]) -> some View {
        HStack(spacing: 0) {
            ForEach(finishes, id: \.self) { finish in
                let isChosen = finish == quickAdd.finish
                Button { quickAdd.chosenFinish = finish } label: {
                    Text(finish)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, Theme.lineGap * 2)
                        .frame(maxWidth: .infinity, minHeight: CountControl.height)
                        .background(isChosen ? Theme.faint.opacity(0.45) : .clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isChosen ? .isSelected : [])
                .accessibilityIdentifier("quick-add-finish-\(finish)")
            }
        }
        .background(Theme.raised, in: Capsule())
    }
    #endif

    private func picker(_ finishes: [String]) -> some View {
        Picker("Finish", selection: Binding(get: { quickAdd.finish }, set: { quickAdd.chosenFinish = $0 })) {
            ForEach(finishes, id: \.self) { Text($0).tag($0) }
        }
    }
}

/// What Quick Add found, or one line that says why there is nothing.
struct QuickAddMatches: View {
    let quickAdd: QuickAddModel

    var body: some View {
        let answer = quickAdd.answer
        LazyVStack(alignment: .leading, spacing: Theme.lineGap) {
            if let message = quickAdd.off ?? message(answer) {
                Text(message)
                    .font(Theme.panelLineFont)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier(quickAdd.off == nil ? "quick-add-message" : "quick-add-off")
            }
            if quickAdd.canRetry {
                Button("Try again") { Task { await quickAdd.retry() } }
                    .buttonStyle(FieldButtonStyle(font: Theme.panelFont))
                    .accessibilityIdentifier("quick-add-retry")
            }
            if quickAdd.off == nil, let answer {
                let marked = quickAdd.marked
                ForEach(answer.matches) { match in
                    QuickAddMatchRow(quickAdd: quickAdd, match: match, isMarked: match.id == marked,
                                     isAlone: answer.matches.count == 1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: quickAdd.chosen) { _, id in
            // The keys stay in the field, so VoiceOver does not go to the row.
            guard let id, let match = quickAdd.answer?.matches.first(where: { $0.id == id }) else { return }
            AccessibilityNotification.Announcement(QuickAddMatchRow.spoken(match, quickAdd)).post()
        }
    }

    private func message(_ answer: QuickAddAnswer?) -> String? {
        guard let answer else { return "Searching…" }
        if let message = answer.message { return message }
        guard answer.needsChoice, quickAdd.chosen == nil else { return nil }
        #if os(iOS)
        return "Choose a card, then Add."
        #else
        return "Enter goes to the cards, Enter again adds."
        #endif
    }
}

/// A card found: a press marks it, Enter or Add adds it.
struct QuickAddMatchRow: View {
    let quickAdd: QuickAddModel
    let match: QuickAddMatch
    let isMarked: Bool
    /// The only match: the iPhone shows it larger.
    let isAlone: Bool

    var body: some View {
        let finish = quickAdd.finish(of: match)
        HStack(alignment: .top, spacing: Theme.lineGap * 2) {
            Button { quickAdd.choose(match.id) } label: {
                HStack(alignment: .top, spacing: Theme.deckRowGap) {
                    CardImage(product: match.product, size: isLarge ? .cell : .row)
                        .frame(width: isLarge ? Self.largeWidth : Theme.quickAddPictureWidth)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(match.product.name)
                            .font(isLarge ? Self.largeFont : Theme.panelFont.weight(Self.nameWeight))
                            .foregroundStyle(Theme.text)
                            .lineLimit(isLarge ? 3 : 2)
                        Group {
                            Text(Self.place(match, quickAdd))
                            if let finish { Text(Self.finish(match, finish, quickAdd)) }
                            Text("\(ownWord) \(quickAdd.owned(match.product.productID))")
                            if let finish, !match.wantsFoil, finish != quickAdd.finish {
                                Text("No \(quickAdd.finish): \(finish) is added.")
                                    .foregroundStyle(Theme.text)
                            }
                        }
                        .font(Theme.panelLineFont)
                        .foregroundStyle(Theme.muted)
                        .monospacedDigit()
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(isMarked ? [.isButton, .isSelected] : .isButton)
            .accessibilityLabel(Self.spoken(match, quickAdd))
            .accessibilityAction { quickAdd.choose(match.id) }
            .accessibilityIdentifier("quick-add-match-\(match.id)")
            if !match.printings.isEmpty { printings }
        }
        #if os(iOS)
        .padding(Theme.lineGap * 2)
        .background(isMarked ? Theme.selectedRow : .clear, in: RoundedRectangle(cornerRadius: Theme.pictureRadius))
        #else
        .padding(10)
        .background(isMarked ? Theme.raised : .clear, in: RoundedRectangle(cornerRadius: Theme.quickAddRadius))
        #endif
    }

    private var isLarge: Bool { isAlone }

    #if os(iOS)
    private static let largeWidth = Theme.panelPictureWidth
    private static let largeFont = Theme.panelTitleFont
    private static let nameWeight = Font.Weight.regular
    private var ownWord: String { isLarge ? "You own" : "own" }
    #else
    private static let largeWidth = Theme.quickAddFoundWidth
    private static let largeFont = Theme.deckSectionFont
    private static let nameWeight = Font.Weight.semibold
    private var ownWord: String { "own" }
    #endif

    private var printings: some View {
        Menu {
            Picker("Printing", selection: Binding(get: { match.product.productID }, set: { id in
                if let printing = match.printings.first(where: { $0.productID == id }) { quickAdd.pick(printing, for: match.id) }
            })) {
                ForEach(match.printings, id: \.productID) { printing in
                    Text("\(quickAdd.place(of: printing)) · \(printing.rarity)").tag(printing.productID)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            Text("\(match.printings.count)")
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        #if os(iOS)
        .buttonStyle(FieldButtonStyle(font: Theme.panelLineFont))
        #else
        // On the marked card's `raised` block it needs another fill.
        .buttonStyle(QuickAddChoiceStyle(fill: isMarked ? Theme.surface : Theme.raised))
        #endif
        .fixedSize()
        .help("Printings")
        .accessibilityLabel("\(match.printings.count) printings of \(match.product.cardName)")
        .accessibilityIdentifier("quick-add-printings-\(match.id)")
    }

    static func place(_ match: QuickAddMatch, _ quickAdd: QuickAddModel) -> String {
        [quickAdd.place(of: match.product), match.product.rarity].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// `3 × Foil · $9.50`.
    static func finish(_ match: QuickAddMatch, _ finish: String, _ quickAdd: QuickAddModel) -> String {
        let price = CardFacts.priceText(quickAdd.price(match.product.productID, finish: finish))
        return (quickAdd.copies > 1 ? "\(quickAdd.copies) × " : "") + "\(finish) · \(price)"
    }

    static func spoken(_ match: QuickAddMatch, _ quickAdd: QuickAddModel) -> String {
        [match.product.name, place(match, quickAdd), quickAdd.finish(of: match).map { finish(match, $0, quickAdd) },
         "\(quickAdd.owned(match.product.productID)) owned"].compactMap { $0 }.joined(separator: ", ")
    }
}

/// The cards added since Quick Add was opened, newest first, each with its count.
struct QuickAddedList: View {
    let quickAdd: QuickAddModel
    #if os(iOS)
    @Environment(\.dynamicTypeSize) private var typeSize
    #endif

    static func title(_ added: [QuickAddModel.Added]) -> String {
        let copies = added.reduce(0) { $0 + $1.copies }
        return "\(copies) card\(copies == 1 ? "" : "s") added"
    }

    #if os(iOS)
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.lineGap * 2) {
            ForEach(quickAdd.added) { card in
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.lineGap))
                                                          : AnyLayout(HStackLayout(spacing: Theme.lineGap * 2))
                layout {
                    HStack(spacing: Theme.lineGap * 2) {
                        CardImage(product: card.product, size: .row)
                            .frame(width: Theme.quickAddPictureWidth)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(card.product.name)
                                .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                            Text(quickAdd.place(of: card.product) + (card.id.finish == "Normal" ? "" : " · \(card.id.finish)"))
                                .font(Theme.panelLineFont)
                                .foregroundStyle(Theme.muted)
                                .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                        }
                        Spacer(minLength: 0)
                    }
                    CountControl(count: card.copies, label: "\(card.product.name), \(card.id.finish)", prefix: "added",
                                 key: "\(card.id.productID)-\(card.id.finish)", font: Theme.panelFont) {
                        quickAdd.change(card, by: $0 - card.copies)
                    }
                    .disabled(quickAdd.off != nil)
                }
            }
        }
        .font(Theme.panelFont)
        .foregroundStyle(Theme.text)
    }
    #else
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(quickAdd.added) { card in
                HStack(spacing: Theme.lineGap * 2) {
                    CardImage(product: card.product, size: .row)
                        .frame(width: Theme.quickAddPictureWidth)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(card.product.name)
                            .font(Theme.panelFont.weight(.semibold))
                            .foregroundStyle(Theme.body)
                            .lineLimit(1)
                        Text(quickAdd.place(of: card.product) + (card.id.finish == "Normal" ? "" : " · \(card.id.finish)"))
                            .font(Theme.panelLineFont)
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    QuickAddStepper(card: card) { quickAdd.change(card, by: $0) }
                        .disabled(quickAdd.off != nil)
                }
                .padding(.vertical, 5)
                Theme.rule.frame(height: 1)
                    .accessibilityHidden(true)
            }
        }
        .font(Theme.panelFont)
        .foregroundStyle(Theme.text)
    }
    #endif
}

#if os(macOS)
/// `−`, the copies added, `+`: the buttons apart, the number on the panel's ground.
private struct QuickAddStepper: View {
    let card: QuickAddModel.Added
    let change: (Int) -> Void

    var body: some View {
        let key = "\(card.id.productID)-\(card.id.finish)", label = "\(card.product.name), \(card.id.finish)"
        HStack(spacing: 0) {
            step("−", by: -1)
                .disabled(card.copies == 0)
                .accessibilityLabel("Remove one \(label)")
                .accessibilityIdentifier("added-minus-\(key)")
            Text("\(card.copies)")
                .fontWeight(.semibold)
                .monospacedDigit()
                .frame(minWidth: Theme.quickAddStepWidth)
                .accessibilityIdentifier("added-value-\(key)")
            step("+", by: 1)
                .accessibilityLabel("Add one \(label)")
                .accessibilityIdentifier("added-plus-\(key)")
        }
        .fixedSize()
    }

    private func step(_ symbol: String, by step: Int) -> some View {
        Button { change(step) } label: {
            Text(symbol).frame(width: Theme.quickAddStepWidth)
        }
        .buttonStyle(QuickAddChoiceStyle(height: Theme.quickAddStepHeight, padding: 0))
    }
}

/// Quick Add's buttons on the Mac: flat `raised` fields, dimmed while pressed or off.
struct QuickAddChoiceStyle: ButtonStyle {
    var fills = false
    var fill = Theme.raised
    var height = Theme.quickAddChoiceHeight
    var padding: CGFloat = 12
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.panelFont)
            .foregroundStyle(Theme.text)
            .padding(.horizontal, padding)
            .frame(maxWidth: fills ? .infinity : nil)
            .frame(height: height)
            .background(fill, in: RoundedRectangle(cornerRadius: Theme.quickAddRadius))
            .opacity(isEnabled ? configuration.isPressed ? 0.6 : 1 : 0.4)
            .contentShape(RoundedRectangle(cornerRadius: Theme.quickAddRadius))
    }
}
#endif

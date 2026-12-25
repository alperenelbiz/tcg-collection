#if os(macOS)
import SwiftUI

/// Quick Add in the Mac's inspector: the field at the top keeps the keys after every add; the cards found and the cards
/// added scroll under it.
struct QuickAddPanel: View {
    @Environment(AppModel.self) private var model
    @State private var choosesSet = false
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var quickAdd = model.quickAdd
        // The field stays on, so it keeps the keys while Quick Add is off for a moment; Enter does nothing then.
        let off = quickAdd.off != nil
        VStack(alignment: .leading, spacing: Theme.quickAddSpacing) {
            if choosesSet {
                QuickAddSetSearch(quickAdd: quickAdd) {
                    choosesSet = false
                    takeFocus()
                }
                .closesOnEscape {
                    choosesSet = false
                    takeFocus()
                    return .closed
                }
            } else {
                choices.disabled(off)
                field(off)
                lists
            }
        }
        .font(Theme.panelFont)
        .foregroundStyle(Theme.text)
        .padding(.horizontal, Theme.quickAddMargin)
        .padding(.bottom, Theme.quickAddMargin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("quick-add")
        .task(id: quickAdd.key(game: model.gameID)) { await quickAdd.read(game: model.gameID) }
        .onChange(of: model.quickAddAsked, initial: true) {
            if focused { model.quickAddServed = model.quickAddAsked }
            if model.quickAddAsked > model.quickAddServed { takeFocus() }
        }
        // Only a field that has the keys has answered: the panel of a list that is just leaving gets none.
        .onChange(of: focused) { _, focused in if focused { model.quickAddServed = model.quickAddAsked } }
    }

    /// The return key adds a card only where one is marked.
    static func saysReturnAdds(_ quickAdd: QuickAddModel) -> Bool { quickAdd.off == nil && quickAdd.marked != nil }

    /// The set and the finish on one line; a long finish goes under the set.
    private var choices: some View {
        let set = QuickAddSetButton(quickAdd: model.quickAdd) { choosesSet = true }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.lineGap * 2) {
                set.frame(minWidth: Theme.quickAddSetMinWidth, idealWidth: Theme.quickAddSetMinWidth, maxWidth: .infinity)
                QuickAddFinishPicker(quickAdd: model.quickAdd)
            }
            VStack(spacing: Theme.lineGap * 2) {
                set
                QuickAddFinishPicker(quickAdd: model.quickAdd, fills: true)
            }
        }
    }

    private func field(_ off: Bool) -> some View {
        @Bindable var quickAdd = model.quickAdd
        let shape = RoundedRectangle(cornerRadius: Theme.quickAddRadius)
        return HStack(spacing: Theme.lineGap * 2) {
            // The title stays the field's name; the placeholder is drawn smaller below, where it fits.
            TextField("Number or name", text: $quickAdd.text, prompt: Text(verbatim: ""))
                .textFieldStyle(.plain)
                .font(Theme.quickAddFieldFont)
                .autocorrectionDisabled()
                .focused($focused)
                .onSubmit {
                    // Enter held down must not go into the cards and add in one press.
                    if NSApp.currentEvent?.type != .keyDown || NSApp.currentEvent?.isARepeat == false { quickAdd.enter() }
                    takeFocus()
                }
                .onKeyPress(.downArrow) { quickAdd.move(by: 1) ? .handled : .ignored }
                .onKeyPress(.upArrow) { quickAdd.move(by: -1) ? .handled : .ignored }
                // Without a text it closes the panel (`CardPanelEvents`).
                .onKeyPress(.escape) {
                    guard !quickAdd.text.isEmpty else { return .ignored }
                    quickAdd.text = ""
                    return .handled
                }
                .accessibilityIdentifier("quick-add-field")
                // Over the field, not beside it: the typed text has the whole width, and nothing moves with the hint.
                .overlay { if Self.saysReturnAdds(quickAdd) { QuickAddReturnHint(text: quickAdd.text) } }
                .overlay(alignment: .leading) {
                    if quickAdd.text.isEmpty {
                        Text("Number or name")
                            .font(Theme.sheetTitleFont)
                            .foregroundStyle(Theme.faint)
                            .fixedSize()
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
            let addIsOff = off || quickAdd.answer?.matches.isEmpty != false
            Button {
                quickAdd.enter()
                takeFocus()
            } label: {
                Label("Add", systemImage: "return")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(addIsOff ? Theme.faint : Theme.text)
                    .opacity(addIsOff ? Theme.quickAddOffOpacity : 1)
                    .frame(width: Theme.quickAddStepWidth, height: Theme.quickAddStepHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(addIsOff)
            .help("Add")
            .accessibilityIdentifier("quick-add-add")
        }
        .padding(.leading, Theme.quickAddFieldInset)
        .padding(.trailing, Theme.lineGap * 2)
        .frame(height: Theme.quickAddFieldHeight)
        .background(shape.fill(Theme.field).onTapGesture { focused = true })
        .overlay(shape.strokeBorder(focused ? Theme.accent : Theme.ruleStrong, lineWidth: focused ? 2 : 1).allowsHitTesting(false))
    }

    private var lists: some View {
        let quickAdd = model.quickAdd, added = quickAdd.added
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                QuickAddMatches(quickAdd: quickAdd)
                if !added.isEmpty {
                    HStack {
                        Text(QuickAddedList.title(added))
                            .font(Theme.sectionFont)
                            .fixedSize()
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("quick-add-count")
                        Spacer(minLength: 0)
                        let step = model.library.undoName(game: quickAdd.game)
                        Button { model.undo() } label: { Text(quickAdd.undoTitle).lineLimit(1).truncationMode(.middle) }
                            .buttonStyle(.plain)
                            .foregroundStyle(quickAdd.canUndo ? Theme.body : Theme.faint)
                            .disabled(!quickAdd.canUndo)
                            .help(step.map { "Undo \($0.menu)" } ?? "Undo")
                            .accessibilityLabel(step.map { "Undo \($0.menu)" } ?? "Undo")
                            .accessibilityIdentifier("quick-add-undo")
                    }
                    .padding(.top, Theme.quickAddSpacing)
                    .padding(.bottom, Theme.lineGap)
                    QuickAddedList(quickAdd: quickAdd)
                }
            }
        }
    }

    /// In a turn of its own: the field may have come into the window in this one, and Enter ends the editing after its action.
    private func takeFocus() {
        Task { focused = true }
    }
}

/// "return adds it" at the field's end, only where it stands beside the whole typed text.
struct QuickAddReturnHint: View {
    let text: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                Text(text).font(Theme.quickAddFieldFont).lineLimit(1).fixedSize().hidden()
                Spacer(minLength: Theme.quickAddHintGap)
                Text("return adds it")
                    .font(Theme.panelLineFont)
                    .foregroundStyle(Theme.faint)
                    .fixedSize()
            }
            Color.clear
        }
        .allowsHitTesting(false)
    }
}
#endif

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
        VStack(alignment: .leading, spacing: Theme.lineGap * 2) {
            if choosesSet {
                QuickAddSetSearch(quickAdd: quickAdd) {
                    choosesSet = false
                    takeFocus()
                }
            } else {
                Group {
                    QuickAddSetButton(quickAdd: quickAdd) { choosesSet = true }
                    QuickAddFinishPicker(quickAdd: quickAdd)
                }
                .disabled(off)
                HStack(spacing: Theme.lineGap * 2) {
                    TextField("Number or name", text: $quickAdd.text)
                        .textFieldStyle(.plain)
                        .font(Theme.sheetTitleFont)
                        .autocorrectionDisabled()
                        .focused($focused)
                        .onSubmit {
                            // Enter held down must not go into the cards and add in one press.
                            if NSApp.currentEvent?.type != .keyDown || NSApp.currentEvent?.isARepeat == false { quickAdd.enter() }
                            takeFocus()
                        }
                        .onKeyPress(.downArrow) { quickAdd.move(by: 1) ? .handled : .ignored }
                        .onKeyPress(.upArrow) { quickAdd.move(by: -1) ? .handled : .ignored }
                        .padding(.horizontal, 10)
                        .frame(height: Theme.quickAddFieldHeight)
                        .background(Theme.ground, in: RoundedRectangle(cornerRadius: Theme.pictureRadius))
                        .accessibilityIdentifier("quick-add-field")
                    Button("Add") {
                        quickAdd.enter()
                        takeFocus()
                    }
                    .buttonStyle(FieldButtonStyle(font: Theme.panelFont))
                    .disabled(off || quickAdd.answer?.matches.isEmpty != false)
                    .accessibilityIdentifier("quick-add-add")
                }
                lists
            }
        }
        .font(Theme.panelFont)
        .foregroundStyle(Theme.text)
        .padding(.horizontal, Theme.margin)
        .padding(.bottom, Theme.margin)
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

    private var lists: some View {
        let quickAdd = model.quickAdd, added = quickAdd.added
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                QuickAddMatches(quickAdd: quickAdd)
                if !added.isEmpty {
                    RuleLine()
                    HStack {
                        Text(QuickAddedList.title(added))
                            .font(Theme.sectionFont)
                            .fixedSize()
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("quick-add-count")
                        Spacer(minLength: 0)
                        let step = model.library.undoName(game: quickAdd.game)
                        Button { model.undo() } label: { Text(quickAdd.undoTitle).lineLimit(1).truncationMode(.middle) }
                            .buttonStyle(FieldButtonStyle(font: Theme.panelFont))
                            .disabled(!quickAdd.canUndo)
                            .help(step.map { "Undo \($0.menu)" } ?? "Undo")
                            .accessibilityLabel(step.map { "Undo \($0.menu)" } ?? "Undo")
                            .accessibilityIdentifier("quick-add-undo")
                    }
                    .padding(.bottom, Theme.lineGap * 2)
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
#endif

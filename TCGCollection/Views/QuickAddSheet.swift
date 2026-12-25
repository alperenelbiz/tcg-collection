#if os(iOS)
import SwiftUI

extension View {
    /// The iPhone's Quick Add, on the root. It waits for a card's sheet to go (`AppModel.afterCardSheet`), as every sheet.
    func quickAddSheet() -> some View { modifier(QuickAddPresenter()) }
}

private struct QuickAddPresenter: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        content.sheet(isPresented: Bindable(model).showsQuickAdd, onDismiss: { model.quickAddClosed() }) {
            QuickAddSheet()
                .launchPhoneWidth(model)
                .environment(model)
                .preferredColorScheme(.dark)
                .presentationDetents([.large])
                .presentationBackground(Theme.surface)
                .onAppear { model.quickAddOnScreen = true }
                .onDisappear { model.quickAddClosed() }
        }
    }
}

/// Numbers are typed on its own pad, which stays; "ABC" brings the keyboard, for names and for numbers with letters.
private struct QuickAddSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var choosesSet = false
    @State private var letters = false
    @FocusState private var focused: Bool

    var body: some View {
        let quickAdd = model.quickAdd, off = quickAdd.off != nil
        VStack(spacing: Theme.lineGap * 3) {
            header
            if choosesSet {
                QuickAddSetSearch(quickAdd: quickAdd) {
                    choosesSet = false
                    if letters { focused = true }
                }
            } else {
                if !typeSize.isAccessibilitySize { choices.disabled(off) }
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.lineGap * 4) {
                        // Beside the pad they would leave the cards no room.
                        if typeSize.isAccessibilitySize { choices.disabled(off) }
                        let matches = QuickAddMatches(quickAdd: quickAdd)
                        if !matches.isEmpty { matches }
                        QuickAddedList(quickAdd: quickAdd)
                    }
                }
                .scrollDismissesKeyboard(.never)
                Group {
                    // The field stays on: the keyboard would go while Quick Add is off for a moment.
                    if letters { keyboardField(off) } else { pad.disabled(off) }
                }
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            }
        }
        .font(Theme.panelFont)
        .foregroundStyle(Theme.text)
        .padding(.horizontal, Theme.margin)
        .padding(.top, Theme.margin)
        .padding(.bottom, Theme.lineGap * 2)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("quick-add")
        .task(id: quickAdd.key(game: model.gameID)) { await quickAdd.read(game: model.gameID) }
    }

    private var header: some View {
        let quickAdd = model.quickAdd, added = quickAdd.added
        let step = quickAdd.canUndo ? model.library.undoName(game: quickAdd.game) : nil
        return HStack {
            Button(step.map { "Undo \($0.menu)" } ?? "Undo", systemImage: "arrow.uturn.backward") { model.undo() }
                .buttonStyle(RoundButtonStyle())
                .disabled(step == nil)
                .accessibilityIdentifier("quick-add-undo")
            Text(added.isEmpty ? "Quick Add" : QuickAddedList.title(added))
                .font(Theme.panelTitleFont)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("quick-add-count")
            Button("Done", systemImage: "checkmark") { model.showsQuickAdd = false }
                .buttonStyle(RoundButtonStyle(isMain: true))
                .accessibilityIdentifier("quick-add-done")
        }
    }

    @ViewBuilder private var choices: some View {
        let set = QuickAddSetButton(quickAdd: model.quickAdd) { choosesSet = true }
        let finish = QuickAddFinishPicker(quickAdd: model.quickAdd)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.controlGap) {
                set.frame(minWidth: Theme.quickAddSetMinWidth, idealWidth: Theme.quickAddSetMinWidth, maxWidth: .infinity)
                finish.fixedSize(horizontal: true, vertical: false)
            }
            VStack(spacing: Theme.controlGap) {
                set
                finish
            }
        }
    }

    // MARK: The pad

    private var pad: some View {
        let quickAdd = model.quickAdd, typed = quickAdd.text
        return VStack(spacing: Theme.lineGap * 2) {
            Text(typed.isEmpty ? "Number" : typed.replacing("x", with: "×"))
                .font(typed.isEmpty ? Theme.panelTitleFont : Theme.quickAddNumberFont)
                .foregroundStyle(typed.isEmpty ? Theme.muted : Theme.text)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityIdentifier("quick-add-typed")
                .padding(.horizontal, Theme.controlPadding)
                .frame(maxWidth: .infinity, minHeight: Theme.quickAddNumberHeight, alignment: .leading)
                .textBox()
            Grid(horizontalSpacing: Theme.lineGap * 2, verticalSpacing: Theme.lineGap * 2) {
                GridRow {
                    digit(1)
                    digit(2)
                    digit(3)
                    key("Delete", "delete") { quickAdd.text = String(quickAdd.text.dropLast()) }
                        .buttonRepeatBehavior(.enabled)
                }
                GridRow {
                    digit(4)
                    digit(5)
                    digit(6)
                    copies(2)
                }
                GridRow {
                    digit(7)
                    digit(8)
                    digit(9)
                    copies(3)
                }
                GridRow {
                    key("ABC", "abc") {
                        letters = true
                        focused = true
                    }
                    .accessibilityLabel("Letters")
                    digit(0)
                    add().gridCellColumns(2)
                }
            }
        }
    }

    private func key(_ title: String, _ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title) }
            .buttonStyle(PadKeyStyle())
            .accessibilityIdentifier("quick-add-key-\(name)")
    }

    private func digit(_ digit: Int) -> some View {
        Button { model.quickAdd.text += String(digit) } label: { Text(String(digit)).font(.title2) }
            .buttonStyle(PadKeyStyle())
            .accessibilityIdentifier("quick-add-key-\(digit)")
    }

    private func copies(_ count: Int) -> some View {
        key("×\(count)", "x\(count)") {
            model.quickAdd.text = QuickAddEntry.setting(copies: count, in: model.quickAdd.text)
        }
        .accessibilityLabel("\(count) copies")
    }

    /// `isKey` false: beside the keyboard's field, as tall as that.
    private func add(isKey: Bool = true) -> some View {
        Button { model.quickAdd.enter() } label: { Text("Add").fontWeight(.semibold) }
            .buttonStyle(PadKeyStyle(isMain: true, isKey: isKey))
            .accessibilityIdentifier("quick-add-add")
    }

    // MARK: The keyboard

    private func keyboardField(_ off: Bool) -> some View {
        @Bindable var quickAdd = model.quickAdd
        return HStack(spacing: Theme.lineGap * 2) {
            Button("123") { letters = false }
                .buttonStyle(FieldButtonStyle.quickAdd())
                .accessibilityLabel("Number pad")
                .accessibilityIdentifier("quick-add-key-123")
            TextField("Number or name", text: $quickAdd.text)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.return)
                .focused($focused)
                .onSubmit {
                    quickAdd.enter()
                    // Return would send the keyboard away.
                    focused = true
                }
                .padding(.horizontal, Theme.controlPadding)
                .frame(minHeight: CountControl.height)
                .textBox(focused: focused) { focused = true }
                .accessibilityIdentifier("quick-add-field")
            add(isKey: false).frame(width: 84).disabled(off)
        }
        .onAppear { focused = true }
    }
}

private struct PadKeyStyle: ButtonStyle {
    var isMain = false
    var isKey = true
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: isKey ? Theme.largePictureRadius : Theme.controlRadius)
        configuration.label
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(!isEnabled ? Theme.faint : isMain ? Theme.ground : Theme.text)
            .frame(maxWidth: .infinity, minHeight: isKey ? Theme.quickAddKeyHeight : Theme.controlHeight)
            .background(isMain && isEnabled ? Theme.text : Theme.raised, in: shape)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(shape)
    }
}
#endif

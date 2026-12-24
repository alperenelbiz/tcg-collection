import SwiftUI

extension View {
    /// The card panel of a list's selected card: on the Mac an inspector beside the list, on the iPhone the root's sheet
    /// (`CardSheetLink`).
    ///
    /// The Mac: on the list, inside its navigation stack, so a card page pushed on the stack takes the column's place and Back
    /// brings it back (macOS 27, probed 2026-12-23). After the list's insets and its identifier: the panel is beside them.
    /// `several`: the selected cards when they are more than one (the Mac's Collection).
    @ViewBuilder func cardInspector(_ selected: Binding<CardSelection?>, several: SelectedCards? = nil) -> some View {
        #if os(macOS)
        modifier(CardInspector(selected: selected, several: several))
        #else
        modifier(CardSheetLink(selected: selected))
        #endif
    }

    /// A page without an inspector over a list that has one (`AppModel.pagesShown`).
    func coversInspector() -> some View { modifier(CoversInspector()) }
}

private struct CoversInspector: ViewModifier {
    @Environment(AppModel.self) private var model
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear { model.pagesShown.insert(id) }
            .onDisappear { model.pagesShown.remove(id) }
    }
}

#if os(macOS)
private struct CardInspector: ViewModifier {
    @Binding var selected: CardSelection?
    let several: SelectedCards?
    @Environment(AppModel.self) private var model
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content.inspector(isPresented: Bindable(model).inspectorOpen) {
            VStack(spacing: 0) {
                Picker("Panel", selection: Binding(get: { model.inspectorTab }, set: { tab in
                    model.inspectorTab = tab
                    if tab == .quickAdd { model.quickAddAsked += 1 }
                })) {
                    Text("Card").tag(InspectorTab.card)
                    Text("Quick Add").tag(InspectorTab.quickAdd)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .buttonSizing(.flexible)
                .tint(Theme.faint)
                .padding(.horizontal, Theme.margin)
                .padding(.vertical, Theme.lineGap * 2)
                .accessibilityIdentifier("inspector-tab")
                if model.inspectorTab == .quickAdd {
                    QuickAddPanel()
                } else if let several {
                    SeveralCardsPanel(cards: several)
                } else if let selected {
                    CardPanel(selection: selected) { self.selected = $0 }
                        // Another card starts at the panel's top.
                        .id("\(selected.gameID)|\(selected.id)")
                } else {
                    EmptyMessage(sentence: "Select a card to see and change its counts.", identifier: "card-panel-empty") { EmptyView() }
                }
            }
            .background { Theme.surface.ignoresSafeArea() }
            .inspectorColumnWidth(min: Theme.inspectorMinWidth, ideal: Theme.inspectorWidth, max: Theme.inspectorMaxWidth)
        }
        // Another card, not the same one with another printing or finish in its cell.
        .onChange(of: selected?.id) { _, id in if id != nil { model.inspectorTab = .card } }
        // A Cmd-click that leaves the card touched last as it is.
        .onChange(of: several?.entries.map(\.id)) { _, ids in if ids != nil { model.inspectorTab = .card } }
        .onAppear { model.inspectorsShown.insert(id) }
        .onDisappear { model.inspectorsShown.remove(id) }
    }
}

/// The last item of a list's toolbar.
struct InspectorToggle: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button("Card Panel", systemImage: "sidebar.trailing") { model.inspectorOpen.toggle() }
            .help("Show or Hide the Card Panel")
            .accessibilityIdentifier("inspector-toggle")
    }
}

/// View › Show Card Panel. A view of its own, so a change redraws only this item.
struct InspectorCommand: View {
    let model: AppModel?

    var body: some View {
        Button(model?.inspectorOpen == false ? "Show Card Panel" : "Hide Card Panel") { model?.inspectorOpen.toggle() }
            .keyboardShortcut("i", modifiers: [.command, .control])
            .disabled(model == nil)
    }
}
#endif

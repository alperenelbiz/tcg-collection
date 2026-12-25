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
        modifier(CardInspector(selected: { selected.wrappedValue }, select: { selected.wrappedValue = $0 }, several: several))
        #else
        modifier(CardSheetLink(selected: selected))
        #endif
    }

    /// A list that comes on show again does not keep a card selected that has left it meanwhile (a deck set not active, a card
    /// sold elsewhere). While the list is on show a card counted down to 0 stays in the panel, for `+`.
    /// `isRead`: the list says what it holds now. The iPhone's lists drop their card when they go away (`CardSheetLink`).
    @ViewBuilder func dropsLostCard(_ selected: Binding<CardSelection?>, isRead: Bool, holds: @escaping (CardSelection) -> Bool) -> some View {
        #if os(macOS)
        modifier(DropsLostCard(selected: selected, isRead: isRead, holds: holds))
        #else
        self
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
            #if os(macOS)
            // The panel is not in sight.
            .closesOnEscape { .keeps }
            #endif
    }
}

#if os(macOS)
private struct DropsLostCard: ViewModifier {
    @Binding var selected: CardSelection?
    let isRead: Bool
    let holds: (CardSelection) -> Bool
    /// The sidebar makes a list's view anew at each visit, so once per visit. A card page over the list and Back are one visit.
    @State private var isChecked = false

    func body(content: Content) -> some View {
        content.onChange(of: isRead, initial: true) { _, isRead in
            guard isRead, !isChecked else { return }
            isChecked = true
            if let card = selected, !holds(card) { selected = nil }
        }
    }
}

extension EnvironmentValues {
    /// The list's page has a header under the title bar (`listPage`). Set outside its `cardInspector`; a deck's page needs
    /// it not (`deckOnShow`).
    @Entry var reachesWindowTop = false
}

private struct CardInspector: ViewModifier {
    /// Not a `Binding`, which counts as changed at every update: while a window opened, this body ran again after each pass of
    /// its layout and changed the toolbar, which asked for the next pass. On a busy Mac that did not end, and AppKit throws
    /// after as many passes as the window has views. Read in the body, so a new selection draws the panel and not the list.
    let selected: () -> CardSelection?
    let select: (CardSelection?) -> Void
    let several: SelectedCards?
    @Environment(AppModel.self) private var model
    @Environment(\.deckOnShow) private var deckOnShow
    @Environment(\.reachesWindowTop) private var reachesWindowTop
    @State private var id = UUID()

    func body(content: Content) -> some View {
        let reachesTop = reachesWindowTop || deckOnShow != nil
        content.inspector(isPresented: Bindable(model).inspectorOpen) {
            VStack(spacing: 0) {
                InspectorTabs(reachesTop: reachesTop)
                if model.inspectorTab == .quickAdd {
                    QuickAddPanel()
                } else if let several {
                    SeveralCardsPanel(cards: several)
                } else if let selected = selected() {
                    CardPanel(selection: selected, choose: select)
                        // Another card starts at the panel's top.
                        .id("\(selected.gameID)|\(selected.id)")
                } else {
                    EmptyMessage(sentence: "Select a card to see and change its counts.", identifier: "card-panel-empty") { EmptyView() }
                }
            }
            // Beside a page with a header under the title bar the panel begins at the window's top, as the header does.
            .ignoresSafeArea(.container, edges: reachesTop ? .top : [])
            .background { Theme.surface.ignoresSafeArea() }
            .inspectorColumnWidth(min: Theme.inspectorMinWidth, ideal: Theme.inspectorWidth, max: Theme.inspectorMaxWidth)
        }
        .background { CardPanelEvents(model: model).accessibilityHidden(true) }
        // Card opens where a person selects (`SelectableCell`, `ListKeys`, `CollectionTable`), not at every change of the
        // selection: a card added again, an undo or a filter changes it too, while someone types in Quick Add.
        .onAppear { model.inspectorsShown.insert(id) }
        .onDisappear { model.inspectorsShown.remove(id) }
    }
}

/// Card and Quick Add, then "esc" and the X that closes the panel.
private struct InspectorTabs: View {
    /// It stands where a title bar would.
    let reachesTop: Bool
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 0) {
                tab("Card", .card, identifier: "inspector-tab-card")
                tab("Quick Add", .quickAdd, identifier: "inspector-tab-quick-add")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("inspector-tab")
            Spacer(minLength: Theme.lineGap)
            EscapeButton(help: "Close the Card Panel (Esc)", label: "Close the card panel") { model.closePanel() }
                .accessibilityIdentifier("inspector-close")
        }
        .padding(.horizontal, Theme.panelMargin)
        .frame(height: reachesTop ? Theme.panelTopTabsHeight : Theme.panelTabsHeight)
        .contentShape(Rectangle())
        .gesture(WindowDragGesture(), isEnabled: reachesTop)
    }

    private func tab(_ title: String, _ tab: InspectorTab, identifier: String) -> some View {
        let isOn = model.inspectorTab == tab
        return Button {
            model.inspectorTab = tab
            if tab == .quickAdd { model.quickAddAsked += 1 }
        } label: {
            Text(title)
                .font(isOn ? Theme.sectionFont : Theme.panelFont)
                .lineLimit(1)
                .padding(.horizontal, Theme.panelTabPadding)
                .frame(height: Theme.panelTabHeight)
        }
        .buttonStyle(PanelTabStyle(isOn: isOn))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}

/// "esc" and the X that does the same.
struct EscapeButton: View {
    let help: String
    let label: String
    let action: () -> Void

    var body: some View {
        HStack(spacing: Theme.tableRowSpacing) {
            Text("esc")
                .font(Theme.labelFont)
                .foregroundStyle(Theme.muted)
                .accessibilityHidden(true)
            Button(action: action) {
                Image(systemName: "xmark")
                    .font(Theme.sectionFont)
                    .frame(width: Theme.panelTabHeight, height: Theme.panelTabHeight)
            }
            .buttonStyle(PanelTabStyle(isOn: true))
            .help(help)
            .accessibilityLabel(label)
        }
        .fixedSize()
    }
}

/// On a `raised` field, or only its label, which lights up under the pointer.
private struct PanelTabStyle: ButtonStyle {
    let isOn: Bool
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.pictureRadius)
        configuration.label
            .foregroundStyle(isOn || hovering ? Theme.text : Theme.muted)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .background(isOn ? Theme.raised : .clear, in: shape)
            .contentShape(shape)
            .onHover { hovering = $0 }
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

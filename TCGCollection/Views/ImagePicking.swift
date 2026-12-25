import SwiftUI

/// A list whose cards can be picked for one picture (Wanted, For Sale).
protocol PicksForImage: AnyObject, Observable {
    associatedtype PickID: Hashable & Sendable
    /// Nil while none are being picked.
    var picks: ImagePicks<PickID>? { get set }
    /// The sheet with the finished picture.
    var imageExport: ImageExport? { get set }
    var selected: CardSelection? { get set }
}

extension PicksForImage {
    func pick(_ id: PickID, extends: Bool, shown: [some Identifiable<PickID>]) {
        if extends { picks?.extend(to: id, shown: shown.map(\.id)) } else { picks?.toggle(id) }
    }

    /// Cmd or Shift with a click in the list: picking starts with the selected card (`selected`, by `selectionID`) and this one.
    func startPicking<Item: Identifiable>(_ pick: CardPick, _ id: PickID, from selected: String?, shown: [Item],
                                          selectionID: (Item) -> String?) where Item.ID == PickID {
        guard pick != .only, picks == nil else { return }
        let first = selected.flatMap { selected in shown.first { selectionID($0) == selected }?.id }
        var new = ImagePicks([first].compactMap { $0 })
        if pick == .range { new.extend(to: id, shown: shown.map(\.id)) } else if first != id { new.toggle(id) }
        self.selected = nil
        picks = new
    }

    func endPicking() {
        picks = nil
        imageExport = nil
    }

    /// The list's header while cards are being picked: "6 selected".
    func pickedFacts<Item: Identifiable>(in all: [Item]) -> [ListFact]? where Item.ID == PickID {
        picks.map { [ListFact(number: "\($0.picked(in: all).count)", word: "selected")] }
    }
}

/// "Export Image…" in "…": then the cards are picked.
struct PickForImageButton<State: PicksForImage>: View {
    let state: State
    let identifier: String
    let enabled: Bool
    @Environment(AppModel.self) private var model

    var body: some View {
        if state.picks == nil {
            Button {
                model.afterCardSheet {
                    state.selected = nil
                    state.picks = ImagePicks()
                }
            } label: {
                Text("Export Image…")
                #if os(iOS)
                Text("Only the cards you pick")
                #endif
            }
            .disabled(!enabled)
            .accessibilityIdentifier(identifier)
        }
    }
}

/// A card while cards are being picked: a press picks it or takes it away, with Shift the cards up to it.
struct PickCell: View {
    let isPicked: Bool
    let label: String
    let identifier: String
    let content: CellContent
    let press: (_ extends: Bool) -> Void

    var body: some View {
        Button {
            #if os(macOS)
            press(NSApp.currentEvent?.modifierFlags.contains(.shift) == true)
            #else
            press(false)
            #endif
        } label: {
            CardCell(content: content, selected: isPicked)
                .overlay(alignment: .topTrailing) { mark.padding(7) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }

    private var mark: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(isPicked ? Theme.ground : .clear)
            .frame(width: 24, height: 24)
            .background { Circle().fill(isPicked ? Theme.accent : Theme.ground.opacity(0.55)) }
            .overlay { Circle().strokeBorder(isPicked ? Theme.accent : Theme.text, lineWidth: 1.5) }
            .accessibilityHidden(true)
    }
}

extension View {
    /// Around a list's gallery: the buttons of picking under it, and the sheet with the picture. `job` is asked with the picked
    /// cards in the order on show; what a search hides comes after them.
    func picksForImage<State: PicksForImage, Item: Identifiable>(_ state: State, all: [Item], shown: [Item],
                                                                 job: @escaping ([Item]) -> ImageJob?) -> some View where Item.ID == State.PickID {
        modifier(PicksForImageModifier(state: state, all: all, shown: shown, job: job))
    }
}

private struct PicksForImageModifier<State: PicksForImage, Item: Identifiable>: ViewModifier where Item.ID == State.PickID {
    let state: State
    let all: [Item]
    let shown: [Item]
    let job: ([Item]) -> ImageJob?
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let picks = state.picks { bar(picks) }
            }
            .sheet(item: Binding(get: { state.imageExport }, set: { state.imageExport = $0 })) { export in
                ImageExportSheet(export: export) { state.endPicking() }
                    .launchPhoneWidth(model)
                    .environment(model)
                    .preferredColorScheme(.dark)
            }
            .coversUndo(state.imageExport != nil)
            // Another screen, another game: picking does not wait there.
            .onDisappear { state.endPicking() }
    }

    private func picked(_ picks: ImagePicks<State.PickID>) -> [Item] {
        let hidden = Set(all.map(\.id)).subtracting(shown.map(\.id))
        return picks.picked(in: shown) + picks.picked(in: all.filter { hidden.contains($0.id) })
    }

    private func bar(_ picks: ImagePicks<State.PickID>) -> some View {
        let picked = picked(picks)
        return HStack(spacing: Theme.controlGap) {
            #if os(macOS)
            Button(picks.hasAll(shown.map(\.id)) ? "Select None" : "Select All") { state.picks?.toggleAll(shown.map(\.id)) }
                .buttonStyle(.sheet)
                .accessibilityIdentifier("image-pick-all")
            Spacer(minLength: 0)
            Button("Cancel") { state.endPicking() }
                .buttonStyle(.sheet)
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("image-pick-cancel")
            #endif
            Button { state.imageExport = job(picked).map { ImageExport($0) } } label: {
                Text("Export Image…")
                    #if os(iOS)
                    .frame(maxWidth: .infinity)
                    #endif
            }
            .sheetDefaultButton(onReturn: false)
            .disabled(picked.isEmpty)
            .accessibilityIdentifier("image-pick-export")
        }
        .lineLimit(1)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, Theme.margin)
        .padding(.vertical, 12)
        .background(Theme.ground)
        .overlay(alignment: .top) { Theme.rule.frame(height: 1).accessibilityHidden(true) }
    }
}

#if os(iOS)
extension View {
    /// The bar of a list, and while cards are being picked "Cancel" and "Select All" alone; the tabs go for that time.
    func pickingToolbar<State: PicksForImage, Item: Identifiable, Tools: ToolbarContent>(
        _ state: State, shown: [Item], @ToolbarContentBuilder tools: () -> Tools
    ) -> some View where Item.ID == State.PickID {
        let picks = state.picks, ids = picks == nil ? [] : shown.map(\.id)
        return toolbar {
            if let picks {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { state.endPicking() }
                        .accessibilityIdentifier("image-pick-cancel")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(picks.hasAll(ids) ? "Select None" : "Select All") { state.picks?.toggleAll(ids) }
                        .accessibilityIdentifier("image-pick-all")
                }
            } else {
                tools()
            }
        }
        .toolbarVisibility(picks == nil ? .automatic : .hidden, for: .tabBar)
    }
}
#endif

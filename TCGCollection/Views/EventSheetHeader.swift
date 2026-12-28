import SwiftUI

/// "Cancel", the sheet's title in the middle, and "Save" where the sheet has it up here. The Mac's is the title alone: its buttons
/// stand at the foot (`EventSheetFooter`).
struct EventSheetHeader: View {
    let title: String
    var save: (() -> Void)?
    var canSave = true
    let cancel: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    #if os(macOS)
    var body: some View {
        Text(title)
            .font(Theme.panelTitleFont)
            .foregroundStyle(Theme.text)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("event-sheet-title")
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.eventSheetMargin)
            .padding(.top, Theme.sheetPadding)
            .padding(.bottom, Theme.sheetSpacing)
    }
    #else
    var body: some View {
        let button = Button("Cancel", action: cancel)
            .buttonStyle(.messageLink)
            .accessibilityIdentifier("event-sheet-cancel")
        let saving = save.map { save in
            Button(action: save) { Text("Save").fontWeight(.semibold).foregroundStyle(canSave ? Theme.text : Theme.faint) }
                .buttonStyle(.messageLink)
                .disabled(!canSave)
                .accessibilityIdentifier("event-sheet-save")
        }
        let name = Text(title).font(Theme.panelTitleFont).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 0) {
                        button
                        Spacer(minLength: 0)
                        saving
                    }
                    name
                }
            } else {
                name.frame(maxWidth: .infinity).overlay(alignment: .leading) { button }.overlay(alignment: .trailing) { saving }
            }
        }
        .frame(maxWidth: .infinity, minHeight: Theme.controlHeight, alignment: .leading)
        .padding(.horizontal, Theme.margin)
        .padding(.top, Theme.sheetTop)
        .padding(.bottom, Theme.controlGap)
    }
    #endif
}

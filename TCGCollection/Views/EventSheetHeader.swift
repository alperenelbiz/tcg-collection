import SwiftUI

/// "Cancel", and the sheet's title in the middle.
struct EventSheetHeader: View {
    let title: String
    let cancel: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let button = Button("Cancel", action: cancel)
            .buttonStyle(.messageLink)
            .accessibilityIdentifier("event-sheet-cancel")
        let name = Text(title).font(Theme.panelTitleFont).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) {
                    button
                    name
                }
            } else {
                name.frame(maxWidth: .infinity).overlay(alignment: .leading) { button }
            }
        }
        .frame(maxWidth: .infinity, minHeight: Theme.controlHeight, alignment: .leading)
        .padding(.horizontal, Theme.margin)
        .padding(.top, Theme.sheetTop)
        .padding(.bottom, Theme.controlGap)
    }
}

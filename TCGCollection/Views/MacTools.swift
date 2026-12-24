#if os(macOS)
import SwiftUI

struct ToolSymbol: View {
    let name: String
    @State private var hovering = false

    var body: some View {
        Image(systemName: name)
            .font(Theme.bodyFont)
            .foregroundStyle(hovering ? Theme.text : Theme.muted)
            .frame(width: 26, height: 26)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
    }
}

/// "View **List**": the choice made, its name in grey while there is room for it.
struct ToolMenu<Items: View>: View {
    let name: String
    let value: String
    let showsName: Bool
    let id: String
    @ViewBuilder let items: Items

    var body: some View {
        Menu {
            items
        } label: {
            Text("\(Text(showsName ? "\(name) " : "").foregroundStyle(Theme.muted))\(Text(value).fontWeight(.semibold).foregroundStyle(Theme.text))")
                .font(Theme.bodyFont)
                .lineLimit(1)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .toolMenu()
        .help(name)
        .accessibilityLabel(name)
        .accessibilityValue(value)
        .accessibilityIdentifier(id)
    }
}

extension View {
    /// A menu drawn as its label alone.
    func toolMenu() -> some View {
        menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
    }
}
#endif

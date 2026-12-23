import SwiftUI

extension EnvironmentValues {
    /// Opens a card's page from a list or the panel beside it. A stack gives it (`View.opensCardPages`): the page goes on
    /// that stack's kept path, as a link's would. Without a stack it does nothing.
    @Entry var openCardPage: @MainActor (CardPage) -> Void = { _ in }
}

extension View {
    /// On a navigation stack: its lists and their panels open card pages on `path`.
    func opensCardPages(on path: Binding<NavigationPath>) -> some View {
        environment(\.openCardPage) { path.wrappedValue.append($0) }
    }
}

extension NavigationPath {
    mutating func append(_ page: CardPage) {
        switch page {
        case .card(let target): append(target)
        case .unknownPrinting(let printing): append(printing)
        case .unknownCard(let card): append(card)
        }
    }
}

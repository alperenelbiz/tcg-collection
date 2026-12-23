import SwiftUI

extension View {
    /// Tells the model that a dialog or sheet of this view's own state is open (`AppModel.coversUndo`).
    func coversUndo(_ covering: Bool) -> some View {
        modifier(CoversUndo(covering: covering))
    }
}

private struct CoversUndo: ViewModifier {
    let covering: Bool
    @Environment(AppModel.self) private var model
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onChange(of: covering, initial: true) { _, covering in
                if covering {
                    model.coveringDialogs.insert(id)
                } else {
                    model.coveringDialogs.remove(id)
                }
            }
            // The view can go with its dialog (Delete Deck leaves the page) before it sees the dialog closed.
            .onDisappear { model.coveringDialogs.remove(id) }
    }
}

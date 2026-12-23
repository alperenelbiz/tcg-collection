import SwiftUI

/// What the last change did, and "Undo", for a few seconds at the bottom of the screen (`AppModel.changeMessage`):
/// flat `raised` with a thin outline, no glass, no shadow. It lies over the content and takes clicks only inside its own
/// shape, and none right after a change (`AppModel.messageTakesClicks`).
struct ChangeMessageView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let message = model.changeMessage
        ZStack {
            if let message {
                capsule(message)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        // A newer change replaces the text in place: only coming and going moves.
        .animation(.easeOut(duration: 0.2), value: message != nil)
        .padding(.horizontal, Theme.margin)
        .padding(.bottom, Theme.messageGap)
    }

    private func capsule(_ message: LibraryChange) -> some View {
        HStack(spacing: 0) {
            Text(message.text)
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.leading, Theme.messageHeight / 2)
                .padding(.trailing, message.canUndo ? 0 : Theme.messageHeight / 2)
            if message.canUndo {
                Button("Undo") { model.undo() }
                    .buttonStyle(MessageButtonStyle())
                    .accessibilityIdentifier("change-message-undo")
            }
        }
        .font(Theme.bodyFont)
        .foregroundStyle(Theme.text)
        .frame(height: Theme.messageHeight)
        // The outline is the rim of a capsule under an inset one: a stroked capsule showed stray lines at its two ends in
        // window pictures (2026-12-23).
        .background {
            ZStack {
                Capsule().fill(Theme.raised)
                Capsule().fill(Theme.messageOutline)
                Capsule().fill(Theme.raised).padding(1)
            }
        }
        // The whole shape takes the click, so none falls through to a card under it.
        .contentShape(Capsule())
        .allowsHitTesting(model.messageTakesClicks)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("change-message")
    }
}

/// The message's "Undo": semibold beside the message's own text, no accent; dimmed while pressed. As tall as the message
/// and up to its end.
private struct MessageButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.semibold)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .padding(.leading, Theme.messageHeight / 2)
            .padding(.trailing, Theme.messageHeight / 2)
            .frame(height: Theme.messageHeight)
            .contentShape(Rectangle())
            .fixedSize()
    }
}

import SwiftUI

/// What the last change did, and "Undo", for a few seconds (`AppModel.changeMessage`): flat `raised` with a thin outline, no
/// glass, no shadow. On the Mac it has its own room at the foot of the sidebar. On the iPhone, and with the Mac's sidebar
/// hidden, it lies over the bottom of the content and takes clicks only inside its own shape, and none right after a
/// change (`AppModel.messageTakesClicks`).
struct ChangeMessageView: View {
    /// The sidebar is narrow: the text may take two lines, and its corners are a picture's, not a capsule's.
    var inSidebar = false
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // It would lie under the iPhone's card sheet or Quick Add, which have their own Undo.
        let message = model.cardSheet == nil && !model.showsQuickAdd ? model.changeMessage : nil
        ZStack {
            if let message {
                bar(message)
                    .padding(.horizontal, inSidebar ? Theme.messageSidebarMargin : Theme.margin)
                    .padding(.bottom, inSidebar ? 0 : Theme.messageGap)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        // A newer change replaces the text in place: only coming and going moves.
        .animation(.easeOut(duration: 0.2), value: message != nil)
    }

    private var radius: CGFloat { inSidebar ? Theme.pictureRadius : Theme.messageHeight / 2 }
    private var inset: CGFloat { inSidebar ? Theme.messageSidebarMargin : Theme.messageHeight / 2 }

    private func bar(_ message: LibraryChange) -> some View {
        HStack(spacing: 0) {
            Text(message.text)
                .lineLimit(inSidebar ? 2 : 1)
                .truncationMode(.middle)
                .padding(.vertical, inSidebar ? Theme.messageSidebarMargin / 2 : 0)
                .padding(.leading, inset)
                .padding(.trailing, message.canUndo ? 0 : inset)
            if inSidebar { Spacer(minLength: 0) }
            if message.canUndo {
                Button(message.undoTitle) { model.undoChangeMessage() }
                    .buttonStyle(MessageButtonStyle(inset: inset))
                    .accessibilityIdentifier("change-message-undo")
            }
        }
        .font(Theme.bodyFont)
        .foregroundStyle(Theme.text)
        .frame(minHeight: Theme.messageHeight, maxHeight: inSidebar ? nil : Theme.messageHeight)
        .fixedSize(horizontal: false, vertical: true)
        // The outline is the rim of a capsule under an inset one: a stroked capsule showed stray lines at its two ends in
        // window pictures (2026-12-23).
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: radius).fill(Theme.raised)
                RoundedRectangle(cornerRadius: radius).fill(Theme.messageOutline)
                RoundedRectangle(cornerRadius: radius - 1).fill(Theme.raised).padding(1)
            }
        }
        // The whole shape takes the click, so none falls through to a card under it.
        .contentShape(RoundedRectangle(cornerRadius: radius))
        .allowsHitTesting(model.messageTakesClicks)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("change-message")
    }
}

/// The message's "Undo": semibold beside the message's own text, no accent; dimmed while pressed. As tall as the message
/// and up to its end.
private struct MessageButtonStyle: ButtonStyle {
    let inset: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.semibold)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .padding(.horizontal, inset)
            .frame(height: Theme.messageHeight)
            .contentShape(Rectangle())
            .fixedSize()
    }
}

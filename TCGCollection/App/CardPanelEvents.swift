import SwiftUI

extension AppModel {
    /// A press on a card shows its panel. The keys, an undo, a filter and code change a selection without it.
    func openCard() {
        inspectorTab = .card
        guard !inspectorOpen else { return }
        inspectorOpen = true
        panelOpenedByPress = true
    }

    /// The selection stays.
    func closePanel() { inspectorOpen = false }
}

#if os(macOS)
/// Behind a list with a card panel. It sees two events of its window before the views do:
///
/// - Escape, the innermost first: a sheet, a dialog and a menu get no event here; a field with text keeps it and clears
///   itself; then the views with a `closesOnEscape`; then the panel.
/// - The second click of a double-click whose first click opened the panel. The list has moved by then: under the pointer is
///   another card, or a button of the panel. It opens the page of the card the first one selected.
struct CardPanelEvents: NSViewRepresentable {
    let model: AppModel
    let openPage: () -> Void

    func makeNSView(context: Context) -> Watcher { Watcher(model: model, openPage: openPage) }
    func updateNSView(_ view: Watcher, context: Context) { view.openPage = openPage }
    static func dismantleNSView(_ view: Watcher, coordinator: ()) { view.stop() }

    final class Watcher: NSView {
        private let model: AppModel
        fileprivate var openPage: () -> Void
        private var monitor: Any?
        /// The second click was taken: its end is too.
        private var takesMouseUp = false

        init(model: AppModel, openPage: @escaping () -> Void) {
            self.model = model
            self.openPage = openPage
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { fatalError("not from a nib") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .leftMouseUp]) { [weak self] event in
                self?.takes(event) == true ? nil : event
            }
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        private func takes(_ event: NSEvent) -> Bool {
            // The first click of another double-click, in any window.
            if event.type == .leftMouseDown, event.clickCount == 1 { model.panelOpenedByPress = false }
            guard let window, event.window === window, window.attachedSheet == nil else { return false }
            switch event.type {
            case .keyDown:
                return takesEscape(event, in: window)
            case .leftMouseDown:
                takesMouseUp = event.clickCount == 2 && model.panelOpenedByPress
                if takesMouseUp { model.panelOpenedByPress = false }
                return takesMouseUp
            case .leftMouseUp:
                guard takesMouseUp else { return false }
                takesMouseUp = false
                // With Command or Shift a double-click opens nothing.
                if event.modifierFlags.isDisjoint(with: [.command, .shift]) { openPage() }
                return true
            default:
                return false
            }
        }

        private func takesEscape(_ event: NSEvent, in window: NSWindow) -> Bool {
            guard event.keyCode == 53, event.modifierFlags.isDisjoint(with: [.command, .control, .option, .shift]),
                  !event.isARepeat, !model.menuIsOpen else { return false }
            if let text = window.firstResponder as? NSTextView, text.isEditable, text.hasMarkedText() || !text.string.isEmpty { return false }
            for stop in EscapeStop.all(in: window) {
                switch stop.close() {
                case .closed: return true
                case .keeps: return false
                case .passes: continue
                }
            }
            guard model.inspectorOpen else { return false }
            model.closePanel()
            return true
        }
    }
}

/// What a view does with an Escape that no text needed.
enum EscapeAnswer {
    case closed
    /// Nothing to close here: the next one.
    case passes
    /// The key goes its ordinary way, and closes nothing behind this view.
    case keeps
}

extension View {
    /// Asked before the card panel closes, the view that came last first.
    func closesOnEscape(_ close: @escaping () -> EscapeAnswer) -> some View {
        background { EscapeStop(close: close).accessibilityHidden(true) }
    }
}

struct EscapeStop: NSViewRepresentable {
    let close: () -> EscapeAnswer

    private static var stops: [Weak] = []
    private struct Weak { weak var stop: Stop? }

    static func all(in window: NSWindow) -> [Stop] {
        stops.reversed().compactMap(\.stop).filter { $0.window === window }
    }

    func makeNSView(context: Context) -> Stop { Stop(close: close) }
    func updateNSView(_ stop: Stop, context: Context) { stop.close = close }

    final class Stop: NSView {
        fileprivate(set) var close: () -> EscapeAnswer

        init(close: @escaping () -> EscapeAnswer) {
            self.close = close
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { fatalError("not from a nib") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            EscapeStop.stops.removeAll { $0.stop == nil || $0.stop === self }
            if window != nil { EscapeStop.stops.append(Weak(stop: self)) }
        }
    }
}
#endif

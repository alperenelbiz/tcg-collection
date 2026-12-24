import SwiftUI

#if os(macOS)
extension AppModel {
    /// A press on a card shows its panel. The keys, an undo, a filter and code change a selection without it.
    /// `secondClick`: what the list does with the second click of a double-click on this card.
    func openCard(_ card: CardSelection?, secondClick: @escaping (NSEvent.ModifierFlags) -> Void) {
        inspectorTab = .card
        guard !inspectorOpen else { return }
        // First: the lists look at it when the panel opens.
        panelOpener = card
        self.secondClick = secondClick
        inspectorOpen = true
    }

    /// The selection stays.
    func closePanel() { inspectorOpen = false }
}

/// Behind a list with a card panel. It sees two events of its window before the views do:
///
/// - Escape, the innermost first: a sheet, a dialog and a menu get no event here; a field with text keeps it and clears
///   itself; then the views with a `closesOnEscape`; then the panel.
/// - The second click of a double-click whose first click opened the panel. The list has moved by then: under the pointer is
///   another card, or a button of the panel. It does what it would have done on the first one's card, and the rest of the
///   clicks at that place do nothing.
struct CardPanelEvents: NSViewRepresentable {
    let model: AppModel

    func makeNSView(context: Context) -> Watcher { Watcher(model: model) }
    func updateNSView(_ view: Watcher, context: Context) {}
    static func dismantleNSView(_ view: Watcher, coordinator: ()) { view.stop() }

    final class Watcher: NSView {
        private let model: AppModel
        private var monitor: Any?
        /// The second click was taken; so are the ones that follow it, up to the next first click.
        private var takesClicks = false
        private var action: ((NSEvent.ModifierFlags) -> Void)?

        init(model: AppModel) {
            self.model = model
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { fatalError("not from a nib") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
                self?.takes(event) == true ? nil : event
            }
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        private static var further: Any?

        /// From the third click on, also when the card's page has come and this view went with the list.
        private static func takeFurtherClicks() {
            guard further == nil else { return }
            further = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { event in
                if event.clickCount > 2 { return nil }
                if event.type == .leftMouseDown, event.clickCount == 1 {
                    if let further { NSEvent.removeMonitor(further) }
                    further = nil
                }
                return event
            }
        }

        private func takes(_ event: NSEvent) -> Bool {
            // The first click of another double-click, in any window.
            if event.type == .leftMouseDown, event.clickCount == 1 {
                model.secondClick = nil
                takesClicks = false
            }
            guard let window, event.window === window, window.attachedSheet == nil else { return false }
            switch event.type {
            case .keyDown:
                return takesEscape(event, in: window)
            case .leftMouseDown:
                if let second = model.secondClick, event.clickCount == 2 {
                    model.secondClick = nil
                    action = second
                    takesClicks = true
                    Self.takeFurtherClicks()
                }
                return takesClicks
            case .leftMouseUp:
                action?(event.modifierFlags)
                action = nil
                return takesClicks
            case .leftMouseDragged:
                return takesClicks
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

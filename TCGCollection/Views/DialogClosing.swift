#if os(macOS)
import AppKit

/// A system dialog (`confirmationDialog`, `alert`) that the app closes itself, not a click in it. SwiftUI ends its sheet in
/// the layout that follows the change, and AppKit then runs the main loop until the sheet has slid away. That layout is
/// mostly a step of AppKit's update cycle; when it is the cycle's last one (idle work, which a window with a ScrollView
/// has), the loop inside starts the finished cycle again and the app crashes at address 0 (macOS 27, 2026-12-28). So such
/// a change is drawn at once, in a turn of the main loop of its own: from a `Task`, or the action of a control
/// (Settings), never from `onChange` or a body.
/// SwiftUI closes its own sheets (`.sheet`) outside the cycle.
extension NSWindow {
    func drawNow() {
        contentView?.needsLayout = true
        layoutIfNeeded()
    }
}

extension WindowPlace {
    /// Makes a change that closes a dialog of this window; the dialog is gone when this returns.
    func drawnNow(_ change: () -> Void) {
        change()
        window?.drawNow()
    }
}
#endif

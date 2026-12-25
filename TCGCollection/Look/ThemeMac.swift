#if os(macOS)
import SwiftUI

/// The Mac's own sizes and fonts.
extension Theme {
    /// The window's buttons and the sidebar's stand there while the sidebar is hidden: a page's title begins after them.
    static let windowButtonsWidth: CGFloat = 150
    /// A narrower field says "Find" alone.
    static let listPromptMinWidth: CGFloat = 160
    /// `bodyFont`, for AppKit's field.
    static let listFieldFont = NSFont.systemFont(ofSize: 13)
    static let tableHeadingFont = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
    /// A row of the Collection's table, and what brings its first column under the page's title: the table keeps 16 pt of its own.
    static let tableRowHeight: CGFloat = 28
    static let tableMargin: CGFloat = deckMargin - 16
    /// How far a cell's control reaches under it (`PointerControl`).
    static let pointerControlReach: CGFloat = 5
}
#endif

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
    /// A set in the Sets list, and its columns, right-aligned and fixed, so that the numbers of all rows stand under each other:
    /// "1,234 owned", "1,234 missing", "$12,345.67 to complete". In a list narrower than `setRowWideWidth` the price goes under "missing".
    static let setRowHeight: CGFloat = 44
    static let setOwnedWidth: CGFloat = 84
    static let setMissingWidth: CGFloat = 92
    static let setPriceWidth: CGFloat = 158
    static let setRowWideWidth: CGFloat = 534
    /// A price of seven figures is set smaller instead of cut.
    static let setPriceScale: CGFloat = 0.8
    /// What the title of a page pushed on a list leaves for the system's Back.
    static let backWidth: CGFloat = 32
    /// How far a cell's control reaches under it (`PointerControl`).
    static let pointerControlReach: CGFloat = 5
    /// The card page's picture, how far it shrinks for the details beside it, and from where a row of theirs is one line.
    static let pagePictureWidth: CGFloat = 280
    static let pagePictureMinWidth: CGFloat = 160
    static let pageDetailsMinWidth: CGFloat = 290
    static let pageWideWidth: CGFloat = 500
}
#endif

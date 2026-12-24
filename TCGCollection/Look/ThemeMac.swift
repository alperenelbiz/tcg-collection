#if os(macOS)
import SwiftUI

/// The Mac's own sizes and fonts.
extension Theme {
    /// A row of the Collection's table, and what brings its first column under the page's title: the table keeps 16 pt of its own.
    static let tableRowHeight: CGFloat = 28
    static let tableMargin: CGFloat = deckMargin - 16
}
#endif

#if os(macOS)
import SwiftUI

/// The Mac's own sizes and fonts.
extension Theme {
    /// The card page's picture, how far it shrinks for the details beside it, and from where a row of theirs is one line.
    static let pagePictureWidth: CGFloat = 280
    static let pagePictureMinWidth: CGFloat = 160
    static let pageDetailsMinWidth: CGFloat = 290
    static let pageWideWidth: CGFloat = 500
}
#endif

#if os(iOS)
import SwiftUI

/// The iPhone's own sizes and fonts.
extension Theme {
    /// The card sheet: at half height the picture left of the name; the field of a `−` or `+`, less high than its touch
    /// target, so that the fields of two rows stand apart; the corners of its buttons.
    static let sheetPictureWidth: CGFloat = 120
    static let sheetStepWidth: CGFloat = 44
    static let sheetStepHeight: CGFloat = 36
    static let sheetButtonRadius: CGFloat = 8
    /// Above its first line: the grabber's room.
    static let sheetTop: CGFloat = 14
    /// Under its buttons, also on a phone without a home indicator.
    static let sheetBottom: CGFloat = 12
}
#endif

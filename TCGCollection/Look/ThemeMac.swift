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
    /// A page's `SectionHeading`, and the space above it.
    static let sectionHeadingHeight: CGFloat = 32
    static let sectionHeadingGap: CGFloat = 14
    /// The events: a row of the list, its columns of fixed width and the space between two; with less than `eventRowWideWidth`
    /// the deck and the store stand under the name.
    static let eventRowHeight: CGFloat = 44
    static let eventDateWidth: CGFloat = 46
    static let eventPlaceWidth: CGFloat = 78
    static let eventRecordWidth: CGFloat = 44
    static let eventColumnGap: CGFloat = 14
    nonisolated static let eventRowWideWidth: CGFloat = 560
    static let eventDayFont = Font.system(size: 14, weight: .bold)
    /// An event's page: from this width on it has two columns, the first one's part of the width, the space between them; the
    /// deck's card with its picture, a round.
    nonisolated static let eventPageWideWidth: CGFloat = 560
    nonisolated static let eventPagePart: CGFloat = 0.575
    nonisolated static let eventPageGap: CGFloat = 36
    static let eventCardHeight: CGFloat = 68
    static let eventCardRadius: CGFloat = 10
    static let eventCardPadding: CGFloat = 10
    static let eventPictureWidth: CGFloat = 36
    static let eventRoundHeight: CGFloat = 38
    static let eventNumberWidth: CGFloat = 12
    /// What a page's name leaves at its right for "…", and the profile's for "Edit".
    static let eventMoreWidth: CGFloat = 44
    static let profileEditWidth: CGFloat = 64
    /// The profile: from this width of the page on it has two columns; an event's row there with the day under the month; the
    /// row at the sidebar's foot with his picture; the columns of a matchup's rounds: the day, the event's part of what is left
    /// and the note's, the result.
    nonisolated static let profileWideWidth: CGFloat = 700
    static let eventDateColumnWidth: CGFloat = 34
    static let eventDateGap: CGFloat = 14
    static let eventDateRowHeight: CGFloat = 62
    static let eventDateDayFont = Font.system(size: 19, weight: .bold)
    static let sidebarProfileHeight: CGFloat = 42
    static let avatarSize: CGFloat = 26
    static let matchupDayWidth: CGFloat = 66
    static let matchupParts: [CGFloat] = [0.38, 0.62]
    static let matchupResultWidth: CGFloat = 72
    /// "Edit profile": the picture, the cards to choose from in a row and how high they are before they scroll.
    static let profileEditPicture: CGFloat = 80
    static let profileCardColumns = 6
    static let profileCardGap: CGFloat = 8
    static let profileCardsMaxHeight: CGFloat = 208
    /// The events' sheets, and a labelled row in them and on the page.
    static let eventSheetWidth: CGFloat = 460
    static let eventSheetMargin = sheetPadding
    static let formLabelWidth: CGFloat = 88
    static let formRowHeight: CGFloat = 34
    /// The list of decks in "Change deck…", and a note, before they scroll.
    static let eventDecksMaxHeight: CGFloat = 400
    static let roundNoteMaxHeight: CGFloat = 150
    /// A round between its sheet's title and its buttons.
    static let roundMaxHeight: CGFloat = 460
}
#endif

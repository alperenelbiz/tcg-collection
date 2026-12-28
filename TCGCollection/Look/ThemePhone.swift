#if os(iOS)
import SwiftUI

/// The iPhone's own sizes and fonts.
extension Theme {
    /// A switch that is on. The accent is white here, and so is the switch's knob.
    static let switchOn = faint

    /// The deck page's header: the art free of text above the deck's name (little of it at the accessibility text sizes, where
    /// the cards need the room), and the name's size at the standard text size.
    static let deckHeaderArt: CGFloat = 56
    static let deckHeaderArtLargeText: CGFloat = 8
    static let deckNameSize: CGFloat = 24
    /// How much ground lies over the art: on all of it, behind the clock and the bar's buttons, behind the texts. No less: on
    /// white art the clock and the facts then read at 4.5:1, just.
    static let deckArtShade: Double = 0.3
    static let deckArtBarShade: Double = 0.5
    static let deckArtTextShade: Double = 0.82

    /// Lines of tools and rows of cards: touch targets.
    static let toolHeight: CGFloat = 44
    static let toolGap: CGFloat = 22
    static let toolFieldRadius: CGFloat = 8
    static let phoneRowHeight: CGFloat = 44
    static let phoneHeadingGap: CGFloat = 14
    /// A page's `SectionHeading`, and the space above it.
    static let sectionHeadingHeight = phoneRowHeight
    static let sectionHeadingGap = phoneHeadingGap
    /// The column of the count, at the standard text size (a heading's arrow is as wide), and the space between two parts of a row.
    static let deckRowCountWidth: CGFloat = 20
    static let deckRowSpacing: CGFloat = 8
    /// How far a selected row's fill goes past its texts.
    static let deckRowInset: CGFloat = 8

    /// The deck's gallery: what is seen of a covered card, a touch target; the rest as on the Mac.
    static let deckPileMinStrip: CGFloat = 44
    nonisolated static func deckCardRadius(width: CGFloat) -> CGFloat { (width * 0.045).rounded() }
    static let missingShade: Double = 0.45
    static let deckLabelRadius: CGFloat = 4
    static let deckLabelPadding = EdgeInsets(top: 1.5, leading: 5, bottom: 1.5, trailing: 5)
    static let deckLabelInset: CGFloat = 5
    static let deckLabelFont = Font.caption.weight(.semibold)

    /// A list's header: the two words of the Collection tab, the space between its facts, and between tools that are tight.
    static let listTitleFont = Font.title2.bold()
    static let listTitleGap: CGFloat = 18
    static let factGap: CGFloat = 14
    static let toolGapNarrow: CGFloat = 12
    /// The round `+` on a picture as it is drawn (it takes touches as far as `toolHeight`), and the badge with the count.
    static let pictureAddSize: CGFloat = 30
    static let pictureBadgeSize: CGFloat = 24
    static let pictureBadgeRadius: CGFloat = 6

    /// The card sheet: at half height the picture left of the name; the field of a `−` or `+`, less high than its touch
    /// target, so that the fields of two rows stand apart; the corners of its buttons.
    static let sheetPictureWidth: CGFloat = 120
    static let sheetStepWidth: CGFloat = 44
    static let sheetStepHeight: CGFloat = 36
    static let sheetButtonRadius: CGFloat = 8

    /// iOS draws a switch this much wider than its frame, on each side.
    static let switchOverhang: CGFloat = 2

    /// Events: a row's date column at the standard text size and the space after it, the row's height; the deck card's corners,
    /// inside it, and its picture; a round's number; a row of a played deck.
    static let eventDateColumnWidth: CGFloat = 34
    static let eventDateGap: CGFloat = 14
    static let eventDateRowHeight: CGFloat = 66
    static let eventCardHeight = eventDateRowHeight
    static let eventRoundHeight = phoneRowHeight
    /// The sides of an event's sheet.
    static let eventSheetMargin = margin
    static let eventCardRadius: CGFloat = 12
    static let eventCardPadding: CGFloat = 11
    static let eventPictureWidth: CGFloat = 38
    static let eventNumberWidth: CGFloat = 16
    static let eventDeckRowHeight: CGFloat = 36
    static let eventDateDayFont = Font.headline
    /// A row "Store   Sample Game Shop": the label's column at the standard text size, and the row's height in the form.
    static let formLabelWidth: CGFloat = 106
    static let formRowHeight: CGFloat = 50

    /// The profile: his picture in the bar, in "Edit", and the person where there is none.
    static let avatarSize: CGFloat = 34
    static let profileEditPicture: CGFloat = 96
    static let profilePersonSize: CGFloat = 72

    /// Quick Add: the typed number's field, the set button beside the finish (with less the finish goes under it), the found
    /// card's picture and the room around it, and above and below an added card's row.
    static let quickAddNumberHeight: CGFloat = 52
    static let quickAddNumberFont = Font.title.weight(.semibold)
    static let quickAddSetMinWidth: CGFloat = 150
    static let quickAddFoundWidth: CGFloat = 84
    static let quickAddCardPadding: CGFloat = 10
    static let quickAddRowPadding: CGFloat = 5
}
#endif

import SwiftUI

/// The look (the dark redesign spec, section 3): flat colours on a dark ground, card pictures as the lead, a blue accent
/// for the keyboard focus, red only for risk. One gradient, over the art in
/// the deck page's header (`DeckHeader`); no shadow at rest, no custom glass: the glass is the system's (toolbar,
/// sidebar). Every view takes its colours, sizes and type from here; a view has no literal colour of its own.
nonisolated enum Theme {
    // MARK: Colours
    // Every text colour reads at 4.5:1 or more on every surface it stands on (`ThemeTests.everyTextReadsOnItsSurface`).

    /// Every content background: gallery, card page, sheets' content.
    static let ground = Color(hex: "#1B1B1C")
    /// The Mac's sidebar.
    static let sidebar = Color(hex: "#151516")
    /// The card panel, the search pane, sheets; a hovered cell, a picture placeholder.
    static let surface = Color(hex: "#222224")
    /// Buttons, steppers, a pressed state, the selected sidebar row.
    static let raised = Color(hex: "#3A3A3D")
    /// A round picture without art on `raised`: the profile's row in the sidebar while it is selected.
    static let raisedMark = Color(hex: "#5C5C61")
    /// Text fields.
    static let field = Color(hex: "#111112")
    /// A selected list row: its texts keep their colours on it.
    static let selectedRow = Color(hex: "#303034")
    /// Hairlines between rows and groups; never a box around a card.
    static let rule = Color(hex: "#29292B")
    /// Under a heading, around a field.
    static let ruleStrong = Color(hex: "#3B3B3E")
    /// Names that matter, numbers. The fill of a sheet's default button (its label in `ground`) and the selection ring.
    static let text = Color(hex: "#FFFFFF")
    /// Card names in rows.
    static let body = Color(hex: "#E6E6E6")
    /// Labels, set · rarity · number lines.
    static let muted = Color(hex: "#A5A5A8")
    /// Counts and prices in rows, meta, placeholders, the status line. Not on `raised`.
    static let faint = Color(hex: "#98989B")
    /// The keyboard focus only (also the `AccentColor` asset).
    static let accent = Color(hex: "#8FB8FF")
    /// Only on a fact at risk: "missing", a row the import would remove, "Remove from collection". Never on a normal row.
    static let riskText = Color(hex: "#FF7D6E")
    /// The 1 pt outline of the message after a change: it may lie over a control of the same `raised` surface.
    static let messageOutline = faint.opacity(0.35)
    /// The 1 pt edge of a card without its picture: with its `raised` fill it is seen on every surface, `raised` too.
    static let pictureEdge = faint.opacity(0.35)

    // MARK: The marks of a card (`CardMarksView`)

    static func markHex(_ tint: MarkTint) -> String {
        switch tint {
        case .neutral: "#DCDCDC"
        case .red: "#CF362E"
        case .yellow: "#EBCB22"
        case .paleYellow: "#E6D48F"
        case .green: "#32BC68"
        case .cyan: "#2DB3DF"
        case .blue: "#3A70B8"
        case .periwinkle: "#7C9BE0"
        case .orange: "#CC8240"
        case .teal: "#2A9D8F"
        case .pink: "#C95B93"
        case .purple: "#8A55AC"
        case .white: "#F0F0F0"
        case .gray: "#5C5C60"
        }
    }
    /// The digit or symbol on a mark: white on the deep tints, dark on the others.
    static func markInkHex(_ tint: MarkTint) -> String {
        switch tint {
        case .red, .blue, .purple, .gray: "#FFFFFF"
        default: "#141414"
        }
    }
    static func mark(_ tint: MarkTint) -> Color { Color(hex: markHex(tint)) }
    static func markInk(_ tint: MarkTint) -> Color { Color(hex: markInkHex(tint)) }
    /// The circle of a number or a domain, the small card of a Yu-Gi-Oh! frame, and the space between two marks.
    static let markSize: CGFloat = 17
    static let markFrameWidth: CGFloat = 10
    static let markFrameHeight: CGFloat = 14
    static let markFrameRadius: CGFloat = 2
    static let markSpacing: CGFloat = 3
    /// A domain before a legend's name (`DomainDots`).
    static let dotSize: CGFloat = 10
    static let dotSpacing: CGFloat = 4
    static let markNumberFont = Font.system(size: 11, weight: .bold, design: .serif)
    static let markSymbolFont = Font.system(size: 9, weight: .bold)

    // MARK: Sizes (points)

    /// The gallery: adaptive columns of at least this width. The iPhone: a count control (116 pt) fits under the cell, and
    /// three columns a 402 pt wide screen; where no control is, three columns fit every iPhone (`plainCellMinWidth`). At the
    /// accessibility text sizes two (`largeTextCellMinWidth`).
    #if os(iOS)
    static let cellMinWidth: CGFloat = 116
    static let plainCellMinWidth: CGFloat = 100
    static let largeTextCellMinWidth: CGFloat = 150
    #else
    static let cellMinWidth: CGFloat = 150
    /// Where the page would have one column only.
    static let tightCellMinWidth: CGFloat = 130
    static let plainCellMinWidth = cellMinWidth
    #endif
    /// Between two gallery columns.
    #if os(iOS)
    static let columnGap: CGFloat = 10
    #else
    static let columnGap: CGFloat = 16
    #endif
    static let rowGap: CGFloat = 18
    /// The gallery's outer margin, and the card page's sides on the iPhone (16 pt there).
    #if os(iOS)
    static let margin: CGFloat = 16
    #else
    static let margin: CGFloat = 18
    #endif
    /// A picture in the gallery (59:86).
    static let pictureRadius: CGFloat = 6
    /// The large picture of the card page.
    static let largePictureRadius: CGFloat = 12
    /// Above and below a 1 px rule between groups.
    static let ruleSpacing: CGFloat = 14
    /// The height of a gap between two groups of the sidebar's rows.
    static let sidebarGap: CGFloat = 6
    /// The corners of the selected row's fill.
    static let sidebarRowRadius: CGFloat = 9
    /// The padding of a sheet's content.
    static let sheetPadding: CGFloat = 24
    /// The import sheet at its smallest, and the size it opens at.
    static let importSheetMinWidth: CGFloat = 640
    static let importSheetMinHeight: CGFloat = 520
    static let importSheetIdealWidth: CGFloat = 720
    static let importSheetIdealHeight: CGFloat = 600
    /// The sharing sheet's height (its width is the import sheet's): a short table, so it fits the 450 pt test window.
    static let sharingSheetMinHeight: CGFloat = 300
    static let sharingSheetIdealHeight: CGFloat = 380
    /// A table in a sheet: the finish column, the number column (right-aligned) and the choice column.
    static let tableFinishWidth: CGFloat = 120
    static let tableNumberWidth: CGFloat = 72
    static let tableChoiceWidth: CGFloat = 88
    /// The games-and-roles view (phase 4B): the fixed column of "Player" and of "Collector" (a 13 pt checkbox with its
    /// title), and the Settings window's width.
    static let profileRoleWidth: CGFloat = 88
    static let settingsWidth: CGFloat = 460
    /// A set page's missing target (spec 5.7): its cell's picture and texts are drawn at this opacity. Only there.
    static let fadedOpacity: Double = 0.35
    /// Between two rows of a table.
    static let tableRowSpacing: CGFloat = 6
    /// Between a heading and the line under it (a sheet's title and its summary, a game and why it is not imported).
    static let lineGap: CGFloat = 4
    /// The card page's price chart (phase 5A): the plot's height, its line's width (also a day alone, drawn as a dot), and
    /// the dot on the line under the pointer.
    /// The iPhone's plot is 180 pt tall: the column is the screen's width.
    #if os(iOS)
    static let chartHeight: CGFloat = 180
    #else
    static let chartHeight: CGFloat = 132
    #endif
    /// The Mac's deck list: a card's line and a heading, each with the hairline under it, and the space above a heading
    /// that is not a column's first (`DeckLayout.runs`).
    static let deckRowHeight: CGFloat = 26
    static let deckHeadingHeight: CGFloat = 30
    static let deckHeadingGap: CGFloat = 16
    /// The deck's gallery: above and under it and between two rows; a heading with the space under it; between two piles of a
    /// column, two columns of piles, two cards of a row, and two headings beside each other.
    static let deckGalleryGap: CGFloat = 14
    static let deckGalleryHeading: CGFloat = 28
    static let deckPileGap: CGFloat = 20
    static let deckPileColumnGap: CGFloat = 12
    static let deckTileGap: CGFloat = 10
    static let deckTileHeadingGap: CGFloat = 22
    /// The deck page's list. The Mac: the column of the count (a heading's arrow is as wide), the space between two parts of a row, how far a selected row's fill goes past its texts, and the least of a name a row's marks
    /// leave it. Then, on both, a row's picture's corner radius and the gap between two parts of a row.
    #if os(macOS)
    static let deckRowCountWidth: CGFloat = 16
    static let deckRowSpacing: CGFloat = 6
    static let deckRowInset: CGFloat = 7
    static let deckRowNameWidth: CGFloat = 110
    /// Between the tools and the list.
    static let deckListTop: CGFloat = 10
    /// The deck page's header, and the side margin of its texts and of the tools.
    static let deckHeaderHeight: CGFloat = 92
    static let deckMargin: CGFloat = 24
    static let deckFieldMinWidth: CGFloat = 110
    static let deckFieldMaxWidth: CGFloat = 372
    /// In the header: above the name; the art's part of the width, and the part the texts have beside it (their end lies on
    /// the art's faded side); the window's buttons and the sidebar's while the sidebar is hidden; the facts' lines, the space
    /// between two facts (less when it is narrow), and the fill of the pressed one around its text.
    static let deckHeaderTop: CGFloat = 16
    static let deckHeaderArtPart: CGFloat = 0.6
    static let deckHeaderTextPart: CGFloat = 0.56
    static let deckFactsHeight: CGFloat = 44
    static let deckFactSpacing: CGFloat = 22
    static let deckFactNarrowSpacing: CGFloat = 10
    static let deckFactPadding = EdgeInsets(top: 2, leading: 6, bottom: 2, trailing: 6)
    /// The line of tools: above it, between two tools (less in a narrow page), between its symbols, and a symbol's square;
    /// then above the rule warnings.
    static let deckToolsTop: CGFloat = 10
    static let deckToolSpacing: CGFloat = 22
    static let deckToolNarrowSpacing: CGFloat = 14
    static let deckSymbolSpacing: CGFloat = 6
    static let deckWarningsTop: CGFloat = 8
    /// In the card search beside a deck: between the field and its X, around the filters, under the warnings.
    static let deckSearchPadding: CGFloat = 10
    /// The corners of a card there, and how far a missing card sinks into the ground.
    nonisolated static func deckCardRadius(width: CGFloat) -> CGFloat { (width * 0.045).rounded() }
    static let missingShade: Double = 0.45
    /// "×3" and "missing" on a card: the label's corners, its padding, and its distance from the card's edge.
    static let deckLabelRadius: CGFloat = 4
    static let deckLabelPadding = EdgeInsets(top: 1.5, leading: 5, bottom: 1.5, trailing: 5)
    static let deckLabelInset: CGFloat = 5
    /// The deck's card search: narrower cells than the gallery's, so its smallest pane has two columns; the round `+` on a
    /// picture and the badge with the deck's copies.
    static let deckSearchCellMinWidth: CGFloat = 112
    /// Where the pane would have one column only (a mouse's scroll bar takes 17 pt of it).
    static let deckSearchTightCellMinWidth: CGFloat = 100
    static let deckSearchGap: CGFloat = 12
    static let deckSearchButton: CGFloat = 28
    static let deckSearchBadge: CGFloat = 22
    /// The ring around the result that Return adds, half of the gap away from it.
    static let deckSearchRing: CGFloat = 2
    static let deckSearchFieldHeight: CGFloat = 32
    #endif
    /// A selected row's fill in the Mac's Collection table ends this far from the table's sides, as the system's does.
    static let tableRowInset: CGFloat = 10
    /// The picture in a row of the Mac's Collection table.
    static let tablePictureHeight: CGFloat = 24
    /// The iPhone's Collection list: a row's picture, and its height: a line of text and the count control under it.
    #if os(iOS)
    static let listPictureHeight: CGFloat = 64
    static let listRowHeight: CGFloat = 66
    #endif
    static let deckRowPictureRadius: CGFloat = 3
    static let deckRowGap: CGFloat = 12
    /// The message after a change (`ChangeMessageView`): its height (a touch target on the iPhone; its corners are half of
    /// it) and its distance from the bottom of the content.
    #if os(iOS)
    static let messageHeight: CGFloat = 48
    #else
    static let messageHeight: CGFloat = 36
    #endif
    static let messageGap: CGFloat = 16
    /// Beside the message and inside it, at the foot of the Mac's sidebar.
    static let messageSidebarMargin: CGFloat = 10
    /// The selected card: a ring of this width around its picture.
    static let selectionRing: CGFloat = 3
    /// The Mac's inspector as it opens first, and how far it can be dragged. At 304 pt a 900 pt window with the sidebar
    /// keeps its width and two gallery columns.
    static let inspectorWidth: CGFloat = 304
    static let inspectorMinWidth: CGFloat = 260
    static let inspectorMaxWidth: CGFloat = 420
    /// The card panel on the Mac: its sides, the line of tabs with the X (at the window's top beside a deck), and its rows.
    #if os(iOS)
    /// A touch target in the card sheet: 44 pt on the screen, also on a 375 pt wide iPhone (`touchTarget`).
    static let sheetTouchTarget: CGFloat = 46
    #else
    static let panelMargin: CGFloat = 16
    static let panelTabHeight: CGFloat = 27
    static let panelTabsHeight: CGFloat = 44
    static let panelTopTabsHeight: CGFloat = 54
    static let panelTabPadding: CGFloat = 11
    static let panelRowHeight: CGFloat = 36
    /// Under the picture in a low window: a name of two lines, the set with the price, two rows.
    static let panelUnderPicture: CGFloat = 164
    static let panelPictureMinHeight: CGFloat = 120
    #endif
    /// Quick Add: a small picture, a set's row, a key of the iPhone's pad. The Mac's panel: its sides and the gap between
    /// its parts, the set and finish buttons, the number field, the found card's picture and the steppers.
    #if os(iOS)
    static let quickAddPictureWidth: CGFloat = 34
    static let quickAddSetRow: CGFloat = 44
    static let quickAddKeyHeight: CGFloat = 52
    #else
    static let quickAddPictureWidth: CGFloat = 32
    static let quickAddSetRow: CGFloat = 26
    static let quickAddMargin: CGFloat = 16
    static let quickAddSpacing: CGFloat = 12
    static let quickAddRadius: CGFloat = 8
    static let quickAddChoiceHeight: CGFloat = 32
    static let quickAddButtonPadding: CGFloat = 12
    /// The set button beside the finish; with less than this left for it, the finish goes under it.
    static let quickAddSetMinWidth: CGFloat = 120
    static let quickAddFieldHeight: CGFloat = 52
    static let quickAddFieldFont = Font.system(size: 26, weight: .semibold)
    static let quickAddFoundWidth: CGFloat = 72
    static let quickAddStepWidth: CGFloat = 30
    static let quickAddStepHeight: CGFloat = 28
    /// Inside the field before the text, the least room between the text and its hint, and the `return` button while off.
    static let quickAddFieldInset: CGFloat = 14
    static let quickAddHintGap: CGFloat = 12
    static let quickAddOffOpacity: Double = 0.5
    /// Inside a found card's block, and above and below an added card's row.
    static let quickAddCardPadding: CGFloat = 10
    static let quickAddRowPadding: CGFloat = 5
    #endif
    /// The card page: its sides, its top, between two groups, a heading, a row with a count control, under a heading or beside a
    /// label, a row of "Printings" and how far its fill goes past its texts.
    #if os(iOS)
    static let pageMargin: CGFloat = margin
    static let pageHeadingHeight: CGFloat = 36
    static let pageRowHeight: CGFloat = 52
    static let pagePrintingHeight: CGFloat = 52
    /// How much of the link's touch target lies over the space around it.
    static let pageLinkOverlap: CGFloat = 10
    #else
    static let pageMargin: CGFloat = 24
    static let pageHeadingHeight: CGFloat = 30
    static let pageRowHeight: CGFloat = 40
    static let pagePrintingHeight: CGFloat = 30
    #endif
    static let pageTop: CGFloat = 12
    static let pageGroupGap: CGFloat = 24
    static let pageHeadingGap: CGFloat = 8
    static let pageRowInset: CGFloat = 8
    static let pageTextLineSpacing: CGFloat = 3
    static let pageDetailsMaxWidth: CGFloat = 640
    /// The profile: a row, between its parts, the label of the player's ID, a deck's picture and the space over and under it; between two facts under the name;
    /// a round's square in a matchup.
    #if os(iOS)
    static let profileRowHeight: CGFloat = 48
    static let profileDeckPadding: CGFloat = 2
    #else
    static let profileRowHeight: CGFloat = 36
    static let profileDeckPadding: CGFloat = 9
    #endif
    static let profileRowGap: CGFloat = 12
    static let profileLabelWidth: CGFloat = 90
    static let profileDeckPicture: CGFloat = 34
    static let profileFactGap: CGFloat = 18
    static let resultSquare: CGFloat = 10
    static let resultSquareRadius: CGFloat = 2
    static let resultSquareGap: CGFloat = 4
    static let chartLineWidth: CGFloat = 2
    static let chartDot: CGFloat = 6

    // MARK: Type (the system face only; the window title is the system's)
    // The iPhone (phase 6A, "The look on the iPhone") reads at arm's length: `sectionFont`, `bodyFont`, `lineFont` and
    // `labelFont` are larger there (`sectionFont` and `bodyFont` 2 pt, `lineFont` and `labelFont` 1 pt); nothing is under
    // 12 pt. There they are text styles, which follow Dynamic Type. The other fonts are the same.

    /// A card's name on its page.
    #if os(iOS)
    static let pageNameFont = Font.title2.weight(.semibold)
    #else
    static let pageNameFont = deckTitleFont
    #endif
    static let pageTitleFont = Font.system(size: 22, weight: .semibold)
    /// A sheet's title.
    static let sheetTitleFont = Font.system(size: 17, weight: .semibold)
    /// A section's title on a deck page ("Main Deck"); a game's name over its groups in the import sheet.
    static let deckSectionFont = Font.system(size: 15, weight: .semibold)
    #if os(iOS)
    /// A heading over a table's rows; a sheet's button.
    static let sectionFont = Font.subheadline.weight(.semibold)
    /// A card name in the gallery, values, sentences.
    static let bodyFont = Font.subheadline
    /// The line under a card name; a screen's totals line.
    static let lineFont = Font.footnote
    /// Labels over values, the status line. Nothing is smaller.
    static let labelFont = Font.caption
    static let toolChevronFont = Font.caption2.weight(.semibold)
    /// The card sheet and the other sheets.
    static let panelTitleFont = Font.headline
    static let panelFont = Font.subheadline
    static let panelLineFont = Font.footnote
    #else
    /// "×3" and "missing" on a card of the deck's gallery.
    static let deckLabelFont = Font.system(size: 12, weight: .semibold)
    /// The deck's name in its page's header.
    static let deckTitleFont = Font.system(size: 25, weight: .bold)
    /// A heading over a table's rows; a sheet's button.
    static let sectionFont = Font.system(size: 13, weight: .semibold)
    /// A card name in the gallery, values, sentences.
    static let bodyFont = Font.system(size: bodySize)
    static let bodySize: CGFloat = 13
    /// The line under a card name; a screen's totals line.
    static let lineFont = Font.system(size: 12)
    /// Labels over values, the status line. Nothing is smaller.
    static let labelFont = Font.system(size: 11)
    static let toolChevronFont = Font.system(size: 8, weight: .bold)
    /// The inspector.
    static let panelTitleFont = sheetTitleFont
    static let panelFont = bodyFont
    static let panelLineFont = lineFont
    #endif

    // MARK: Colour arithmetic

    /// `#RRGGBB` or `RRGGBB` as sRGB components from 0 to 1; nil for any other text.
    static func rgb(hex: String) -> (red: Double, green: Double, blue: Double)? {
        let digits = hex.hasPrefix("#") ? hex.dropFirst() : Substring(hex)
        guard digits.count == 6, digits.allSatisfy(\.isHexDigit), let value = Int(digits, radix: 16) else { return nil }
        return (Double(value >> 16 & 0xFF) / 255, Double(value >> 8 & 0xFF) / 255, Double(value & 0xFF) / 255)
    }

    /// The WCAG 2 contrast ratio of two sRGB colours, from 1 to 21.
    static func contrast(_ a: (red: Double, green: Double, blue: Double),
                         _ b: (red: Double, green: Double, blue: Double)) -> Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        func luminance(_ c: (red: Double, green: Double, blue: Double)) -> Double {
            0.2126 * linear(c.red) + 0.7152 * linear(c.green) + 0.0722 * linear(c.blue)
        }
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }
}

nonisolated extension Color {
    /// A flat sRGB colour from `#RRGGBB`. Only for the literal tokens of `Theme`: a wrong literal stops the app at once.
    init(hex: String) {
        guard let c = Theme.rgb(hex: hex) else { preconditionFailure("not a #RRGGBB colour: \(hex)") }
        self.init(.sRGB, red: c.red, green: c.green, blue: c.blue, opacity: 1)
    }
}

extension View {
    /// The default button of a sheet (Return): a flat `text` button with a `ground` label. The system's default button
    /// draws its own accent fill, and on macOS 27 it ignores a label colour.
    /// `onReturn` false: the look without the Return key, for a sheet whose text editor takes Return for a new line.
    func sheetDefaultButton(onReturn: Bool = true) -> some View {
        keyboardShortcut(onReturn ? .defaultAction : nil)
            .buttonStyle(DefaultButtonStyle())
    }
}

/// A sheet's button (`ButtonStyle.sheet`) in white: `text` fill, `ground` label. Only for the default button of a sheet
/// (`sheetDefaultButton`) and the first button of an empty screen (`EmptyMessage`).
private struct DefaultButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        DefaultButton(label: configuration.label, isPressed: configuration.isPressed)
    }
}

/// The states of `DefaultButtonStyle`: hovered 0.9 and pressed 0.8 opacity of the fill; in an inactive window it looks as
/// `ButtonStyle.sheet`, as a system default button loses its colour there; disabled it is `raised` with a `faint` label, as
/// `FieldButtonStyle`.
private struct DefaultButton: View {
    let label: ButtonStyleConfiguration.Label
    let isPressed: Bool
    @Environment(\.isEnabled) private var isEnabled
    #if os(macOS)
    @Environment(\.controlActiveState) private var activeState
    #endif
    @State private var hovering = false

    private static let shape = RoundedRectangle(cornerRadius: Theme.controlRadius)

    private var windowIsActive: Bool {
        #if os(macOS)
        activeState != .inactive
        #else
        true
        #endif
    }

    var body: some View {
        label
            .font(Theme.sheetHeadingFont)
            .foregroundStyle(!isEnabled ? Theme.faint : windowIsActive ? Theme.ground : Theme.text)
            .padding(.horizontal, Theme.controlPadding)
            .frame(minHeight: Theme.controlHeight)
            .background((isEnabled && windowIsActive ? Theme.text : Theme.raised).opacity(isPressed ? 0.8 : hovering && isEnabled ? 0.9 : 1),
                        in: Self.shape)
            // Clicks, hover and the keyboard focus ring follow the rounded fill, not a rectangle around it.
            .contentShape(Self.shape)
            .onHover { hovering = $0 }
    }
}

/// A 1 px `rule` between two groups, with `ruleSpacing` above and below. Rules instead of boxes.
struct RuleLine: View {
    var body: some View {
        Theme.rule
            .frame(height: 1)
            .padding(.vertical, Theme.ruleSpacing)
            .accessibilityHidden(true)
    }
}

/// An empty or failed screen: the title and toolbar stay; in the middle one sentence in `muted` and at most two
/// buttons (`actions`), the first one white, the second in `.sheet`; a third action stands under them, a `.messageLink`.
/// No picture, no icon in a circle.
/// `identifier` goes on the sentence: a screen's own container (`listScreen`) takes the identifier of a container around
/// the message, so the sentence is what a UI test can find.
struct EmptyMessage<Actions: View>: View {
    let sentence: String
    var identifier: String?
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: 12) {
            Text(sentence)
                .font(Theme.panelFont)
                .foregroundStyle(Theme.muted)
                .accessibilityIdentifier(identifier ?? "", isEnabled: identifier != nil)
            // The style stands around the buttons: one put on a subview does not reach the button in it.
            Group(subviews: actions.buttonStyle(DefaultButtonStyle())) { actions in
                if !actions.isEmpty {
                    HStack(spacing: Theme.controlGap) { ForEach(actions.prefix(2)) { $0 } }
                    ForEach(actions.dropFirst(2)) { $0 }
                }
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 420)
        .padding(Theme.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A text link under an empty screen's buttons.
struct MessageLinkStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.bodyFont)
            .foregroundStyle(hovering ? Theme.text : Theme.muted)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .frame(minHeight: Theme.controlHeight)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
    }
}

extension ButtonStyle where Self == MessageLinkStyle {
    static var messageLink: MessageLinkStyle { MessageLinkStyle() }
}

extension EmptyMessage where Actions == EmptyView {
    init(sentence: String) {
        self.init(sentence: sentence) { EmptyView() }
    }
}

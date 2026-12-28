#if os(macOS)
import SwiftUI

/// The top of an event's page, of its deck's, of the profile and of a matchup, as a deck's (`DeckHeader`): the name beside the
/// system's Back, a line of facts under it, and the art of a card (the deck's cover, the user's picture). In a narrow page the art goes, then the
/// facts take two lines.
struct EventHeader<Facts: View>: View {
    let name: String
    var cover: ProductRecord?
    /// Of its parts: `<identifier>-header`, `-header-name`.
    let identifier: String
    /// Room at the right for "…" or "Edit".
    var trailing: CGFloat = 0
    /// Pushed on a list: room for Back.
    var hasBack = true
    /// Beside the name.
    var domains: [Domain] = []
    var press: () -> Void = {}
    @ViewBuilder let facts: Facts
    @Environment(AppModel.self) private var model
    @State private var factsWidth: CGFloat = 0

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let leading = max(Theme.deckMargin, Theme.windowButtonsWidth - geometry.frame(in: .global).minX) + (hasBack ? Theme.backWidth : 0)
            let room = max(width - leading - Theme.deckMargin, 0)
            let besideArt = width * Theme.deckHeaderTextPart - leading
            let showsArt = cover != nil && factsWidth <= besideArt
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: Theme.deckRowGap) {
                    Text(name)
                        .font(Theme.deckTitleFont)
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help(name)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("\(identifier)-header-name")
                    if !domains.isEmpty { DomainDots(domains: domains) }
                }
                .frame(maxWidth: max(showsArt ? besideArt : room - trailing, 0), alignment: .leading)
                // On two lines before anything is cut.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Theme.deckFactSpacing) { facts }
                    FlowLayout(spacing: Theme.deckFactNarrowSpacing, lineSpacing: 0) { facts }
                }
                .font(Theme.bodyFont)
                .foregroundStyle(Theme.muted)
                .monospacedDigit()
                .lineLimit(1)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { factsWidth = $0 }
                .frame(maxWidth: room, minHeight: Theme.deckFactsHeight, alignment: .leading)
            }
            .padding(.leading, leading)
            .padding(.top, Theme.deckHeaderTop)
            .frame(width: width, height: Theme.deckHeaderHeight, alignment: .topLeading)
            .background(alignment: .trailing) {
                if showsArt, let cover {
                    CoverArt(product: cover, band: CGSize(width: width * Theme.deckHeaderArtPart, height: Theme.deckHeaderHeight))
                        .id(CardImage.url(for: cover, model: model))
                }
            }
        }
        .frame(height: Theme.deckHeaderHeight)
        .background(Theme.ground)
        .overlay(alignment: .bottom) { Theme.rule.frame(height: 1).accessibilityHidden(true) }
        .contentShape(Rectangle())
        // It stands where a title bar would.
        .gesture(WindowDragGesture())
        .simultaneousGesture(TapGesture().onEnded(press))
        .allowsWindowActivationEvents(true)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("\(identifier)-header")
    }
}

extension View {
    /// The page under its header, as `listPage`.
    func eventPage<Facts: View>(_ header: EventHeader<Facts>?) -> some View {
        VStack(spacing: 0) {
            if let header { header }
            self
        }
        .environment(\.pageMargin, Theme.deckMargin)
        .ignoresSafeArea(.container, edges: header == nil ? [] : .top)
        .toolbar(removing: header == nil ? nil : .title)
        .toolbarBackgroundVisibility(header == nil ? .automatic : .hidden, for: .windowToolbar)
    }
}

/// An event's page: its rounds and notes at the left, its deck over the details at the right; in a narrow page all under each
/// other, the deck first. One layout for both, so a note being typed keeps its field when the window changes.
/// Its views: the deck, the rounds with the notes, the details.
struct EventColumns: Layout {
    /// Of the page, not of what a scroll bar leaves.
    let isWide: Bool

    private func widths(_ width: CGFloat) -> (left: CGFloat, right: CGFloat) {
        guard isWide else { return (width, width) }
        let left = ((width - Theme.eventPageGap) * Theme.eventPagePart).rounded()
        return (left, width - Theme.eventPageGap - left)
    }

    private func heights(_ subviews: Subviews, _ width: CGFloat) -> [CGFloat] {
        let (left, right) = widths(width)
        return zip(subviews, [right, left, right]).map { $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? Theme.eventPageWideWidth, heights = heights(subviews, width)
        guard heights.count == 3 else { return .zero }
        return CGSize(width: width, height: isWide ? max(heights[1], heights[0] + heights[2]) : heights.reduce(0, +))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (left, right) = widths(bounds.width), heights = heights(subviews, bounds.width)
        guard heights.count == 3 else { return }
        let x = isWide ? bounds.maxX - right : bounds.minX
        func place(_ index: Int, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat) {
            subviews[index].place(at: CGPoint(x: x, y: bounds.minY + y), proposal: ProposedViewSize(width: width, height: heights[index]))
        }
        place(0, x, 0, right)
        place(1, bounds.minX, isWide ? 0 : heights[0], left)
        place(2, x, isWide ? heights[0] : heights[0] + heights[1], right)
    }
}

/// A text of several lines, as high as they are: Return makes a new one, where a `TextField` of the Mac would end.
struct NoteEditor: View {
    let label: String
    var prompt = ""
    @Binding var text: String
    @Environment(\.undoManager) private var undoManager
    @State private var typed: String?
    /// The editor keeps this much beside its text.
    private static let inset: CGFloat = 5

    var body: some View {
        TextEditor(text: Binding(get: { text }, set: { new in
            typed = new
            text = new
        }))
            .scrollContentBackground(.hidden)
            .scrollDisabled(true)
            .padding(.horizontal, -Self.inset)
            .accessibilityLabel(label)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(alignment: .topLeading) {
                if text.isEmpty { Text(prompt).foregroundStyle(Theme.faint).allowsHitTesting(false).accessibilityHidden(true) }
            }
            .modifier(AsHighAs(text: text))
            // Another text came in (an undo of the change, another device): AppKit's steps are ranges of the old one, and taking
            // one back would throw.
            .onChange(of: text) { if text != typed { undoManager?.removeAllActions() } }
    }

    private struct AsHighAs: ViewModifier {
        let text: String

        func body(content: Content) -> some View {
            // An empty last line has its height too.
            Text(text.isEmpty || text.hasSuffix("\n") ? text + " " : text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .hidden()
                .accessibilityHidden(true)
                .overlay { content }
        }
    }
}

/// Takes the keys where no field should have them. Beside the fields, not around them: around them it takes their presses.
struct KeysRest: View {
    var body: some View { Color.clear.frame(width: 1, height: 1).focusable().focusEffectDisabled().accessibilityHidden(true) }
}

/// "Cancel" and the white button at the foot of an event's sheet.
struct EventSheetFooter<Confirm: View>: View {
    let cancel: () -> Void
    @ViewBuilder let confirm: Confirm

    var body: some View {
        HStack(spacing: Theme.controlGap) {
            Spacer(minLength: 0)
            Button("Cancel", action: cancel)
                .buttonStyle(.sheet)
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("event-sheet-cancel")
            confirm
        }
        .padding(.horizontal, Theme.eventSheetMargin)
        .padding(.vertical, Theme.sheetPadding)
    }
}
#endif

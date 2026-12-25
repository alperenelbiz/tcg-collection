import SwiftUI

// What the card's page and the pages of a card that left the catalog share.

extension EnvironmentValues {
    /// A card page's rows stand on one line each; else what they hold is on two.
    @Entry var pageIsWide = false
}

/// The scrolling column of a card's page. `content` gets its width.
struct CardPageScroll<Content: View>: View {
    @ViewBuilder let content: (CGFloat) -> Content

    var body: some View {
        #if os(macOS)
        GeometryReader { page in scroll(width: max(page.size.width - 2 * Theme.pageMargin, 0)) }
        #else
        scroll(width: 0)
        #endif
    }

    private func scroll(width: CGFloat) -> some View {
        ScrollView {
            content(width)
                .padding(.horizontal, Theme.pageMargin)
                .padding(.top, Theme.pageTop)
                .padding(.bottom, Theme.pageMargin)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        #if os(macOS)
        // The bar has no ground of its own, so that the sidebar's reaches the window's top. What scrolls ends under it.
        .safeAreaInset(edge: .top, spacing: 0) {
            Color.clear.frame(height: 1).background(Theme.ground, ignoresSafeAreaEdges: .top)
        }
        #endif
    }
}

/// The page of a card or a printing that left the catalog: its saved name, one sentence, and the counts it still has.
struct GoneCardPage<Counts: View>: View {
    let name: String
    let sentence: String
    @ViewBuilder let counts: Counts

    var body: some View {
        CardPageScroll { width in
            VStack(alignment: .leading, spacing: Theme.pageGroupGap) {
                VStack(alignment: .leading, spacing: Theme.lineGap) {
                    CardPageTitle(name: name)
                    Text(sentence)
                        .font(Theme.bodyFont)
                        .foregroundStyle(Theme.muted)
                }
                counts
            }
            .frame(maxWidth: Theme.pageDetailsMaxWidth, alignment: .leading)
            #if os(macOS)
            .environment(\.pageIsWide, width >= Theme.pageWideWidth)
            #endif
        }
        .cardPageBar(name)
    }
}

struct CardPageTitle: View {
    let name: String

    var body: some View {
        Text(name)
            .font(Theme.pageNameFont)
            .foregroundStyle(Theme.text)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            // A selectable text is no heading for VoiceOver by itself.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(name)
            .accessibilityAddTraits([.isStaticText, .isHeader])
            .accessibilityIdentifier("card-title")
    }
}

extension View {
    /// A card page's ground and its bar: Back alone. The title stays the window's (Mission Control, the Window menu).
    func cardPageBar(_ title: String) -> some View {
        background { Theme.ground.ignoresSafeArea() }
            .navigationTitle(title)
            .toolbar(removing: .title)
            #if os(macOS)
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
            #else
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.ground, for: .navigationBar)
            .toolbarBackgroundVisibility(.visible, for: .navigationBar)
            #endif
    }

    /// The heading of a card page's group, on a hairline. `isHeader` false: only a part of it is the heading's text.
    @ViewBuilder func pageHeading(isHeader: Bool = true) -> some View {
        // Not with empty traits: those give a control in the row the whole row's frame, so VoiceOver's click misses it.
        if isHeader { accessibilityAddTraits(.isHeader).pageHeadingLook() } else { pageHeadingLook() }
    }

    private func pageHeadingLook() -> some View {
        font(Theme.sectionFont)
            .foregroundStyle(Theme.text)
            .frame(maxWidth: .infinity, minHeight: Theme.pageHeadingHeight, alignment: .leading)
            .overlay(alignment: .bottom) { Theme.ruleStrong.frame(height: 1).accessibilityHidden(true) }
    }
}

extension FieldButtonStyle {
    /// A button in a card page's row: as high as the steppers beside it.
    static var cardPage: FieldButtonStyle {
        #if os(macOS)
        .quickAdd(height: Theme.quickAddStepHeight)
        #else
        FieldButtonStyle()
        #endif
    }
}

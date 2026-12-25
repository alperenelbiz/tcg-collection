import SwiftUI
import Testing
@testable import TCGCollection2

struct ThemeTests {
    @Test func hexColours() {
        // `242.0`, not `242`: inside `#expect` a literal division is typed on its own, as Int (242 / 255 == 0).
        let amber = Theme.rgb(hex: "#F2B33D")!, ground = Theme.rgb(hex: "0F0F10")!
        #expect(amber.red == 242.0 / 255); #expect(amber.green == 179.0 / 255); #expect(amber.blue == 61.0 / 255)
        #expect(ground.red == 15.0 / 255); #expect(ground.green == 15.0 / 255); #expect(ground.blue == 16.0 / 255)
        #expect(Theme.rgb(hex: "#12") == nil); #expect(Theme.rgb(hex: "#GGGGGG") == nil)
    }

    /// 4.5:1, the house floor, for every text colour on every surface it stands on (spec section 3).
    @Test func everyTextReadsOnItsSurface() throws {
        let surfaces = [("ground", Theme.ground), ("sidebar", Theme.sidebar), ("surface", Theme.surface),
                        ("selectedRow", Theme.selectedRow)]
        let texts = [("text", Theme.text), ("body", Theme.body), ("muted", Theme.muted), ("faint", Theme.faint),
                     ("riskText", Theme.riskText)]
        var pairs = surfaces.flatMap { surface in texts.map { ($0, surface) } }
        pairs += [("text", Theme.text), ("muted", Theme.muted), ("riskText", Theme.riskText)]
            .map { ($0, ("raised", Theme.raised)) }
        // A default button's label.
        pairs.append((("ground", Theme.ground), ("text", Theme.text)))
        for (text, surface) in pairs {
            let ratio = Theme.contrast(try components(text.1), try components(surface.1))
            #expect(ratio >= 4.5, "\(text.0) on \(surface.0): \(ratio)")
        }
    }

    private func components(_ color: Color) throws -> (red: Double, green: Double, blue: Double) {
        #if os(macOS)
        let c = try #require(NSColor(color).usingColorSpace(.sRGB))
        return (c.redComponent, c.greenComponent, c.blueComponent)
        #else
        var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        try #require(UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a))
        return (r, g, b)
        #endif
    }

    /// The token table of "The look, as rules", value by value: a token is never softened by accident.
    @Test func theTokensAreTheTable() {
        #expect(Theme.ground == Color(hex: "#1B1B1C")); #expect(Theme.sidebar == Color(hex: "#151516"))
        #expect(Theme.surface == Color(hex: "#222224")); #expect(Theme.raised == Color(hex: "#3A3A3D"))
        #expect(Theme.field == Color(hex: "#111112")); #expect(Theme.selectedRow == Color(hex: "#303034"))
        #expect(Theme.rule == Color(hex: "#29292B")); #expect(Theme.ruleStrong == Color(hex: "#3B3B3E"))
        #expect(Theme.text == Color(hex: "#FFFFFF")); #expect(Theme.body == Color(hex: "#E6E6E6"))
        #expect(Theme.muted == Color(hex: "#A5A5A8")); #expect(Theme.faint == Color(hex: "#98989B"))
        #expect(Theme.accent == Color(hex: "#8FB8FF"))
        #expect(Theme.riskText == Color(hex: "#FF7D6E"))
        #expect(Theme.ground != Theme.surface)                                  // Color equality compares values
        #expect(Theme.cellMinWidth == 150); #expect(Theme.rowGap == 18)
        #expect(Theme.pictureRadius == 6); #expect(Theme.largePictureRadius == 12)
        #expect(Theme.ruleSpacing == 14)
        #expect(Theme.pageTitleFont == .system(size: 22, weight: .semibold))
        #if os(macOS)
        // The iPhone's values of these tokens: `thePhoneSizes` (phase 6A).
        #expect(Theme.columnGap == 16); #expect(Theme.margin == 18)
        #expect(Theme.bodyFont == .system(size: 13))
        #expect(Theme.lineFont == .system(size: 12)); #expect(Theme.labelFont == .system(size: 11))
        #endif
        #expect(Theme.sheetTitleFont == .system(size: 17, weight: .semibold))
        #expect(Theme.sheetTitleFont != Theme.pageTitleFont)                    // Font equality compares values
    }

    /// The price chart's tokens (phase 5A, "The look of the new part").
    @Test func theChartTokens() {
        #expect(Theme.chartLineWidth == 2); #expect(Theme.chartDot == 6)
        #if os(macOS)
        #expect(Theme.chartHeight == 132)                                       // the iPhone's: 180, `thePhoneSizes`
        #endif
    }

    #if os(macOS)
    /// Phase 6A task 6: the phone's sizes are iOS values; the Mac's stay as they were.
    @MainActor @Test func theMacSizesDoNotChange() {
        #expect(Theme.margin == 18); #expect(Theme.columnGap == 16); #expect(CountControl.height == 22)
        #expect(Theme.chartHeight == 132); #expect(Theme.controlHeight == 28)
        #expect(Theme.bodyFont == .system(size: 13)); #expect(Theme.lineFont == .system(size: 12))
        #expect(Theme.labelFont == .system(size: 11)); #expect(Theme.sectionFont == .system(size: 13, weight: .semibold))
    }
    #endif

    #if os(iOS)
    /// Phase 6A task 6 ("The look on the iPhone"): 16 pt margins, a 12 pt gap, larger type, 44 pt touch targets and a
    /// 180 pt plot. The unit tests run on the Mac: this one compiles in the iPhone build (the phone UI tests check the
    /// 44 pt and 180 pt on screen).
    @MainActor @Test func thePhoneSizes() {
        #expect(Theme.margin == 16); #expect(Theme.columnGap == 12); #expect(CountControl.height == 44)
        #expect(Theme.chartHeight == 180); #expect(Theme.controlHeight == 44)
        #expect(Theme.bodyFont == .system(size: 15)); #expect(Theme.lineFont == .system(size: 13))
        #expect(Theme.labelFont == .system(size: 12)); #expect(Theme.sectionFont == .system(size: 15, weight: .semibold))
    }
    #endif

    #if os(macOS)
    /// The app's `AccentColor` asset (the system's focus and selection colours) is the accent token.
    @Test func theAccentAssetIsTheAccentToken() throws {
        let asset = try #require(NSColor(named: "AccentColor")?.usingColorSpace(.sRGB))
        let token = try #require(Theme.rgb(hex: "#8FB8FF"))
        #expect(abs(asset.redComponent - token.red) < 0.002)
        #expect(abs(asset.greenComponent - token.green) < 0.002)
        #expect(abs(asset.blueComponent - token.blue) < 0.002)
    }
    #endif
}

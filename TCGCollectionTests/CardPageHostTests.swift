#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TCGCollection2

/// The card page in a window off the screen (`HostTesting`). `TEST_RUNNER_TCG_LOOK_DIR=<dir>` writes pictures of it.
@MainActor @Suite(.serialized, .oneWindow) struct CardPageHostTests: HostTesting {
    private static let panther = "swiftwind panther warrior", superRare = 719834, starlight = 719835
    private static let finishes = ["1st Edition", "Unlimited", "1st Edition Holofoil"]

    /// Wanted, for sale, pinned to the other printing, in two decks; one deck has a name longer than its line.
    private static let user = """
        {"version":1,"collection":[{"productID":719834,"finish":"Unlimited","count":2,"condition":"","name":"Swiftwind Panther Warrior"}],
         "forSale":[{"productID":719834,"finish":"Unlimited","count":1,"name":"Swiftwind Panther Warrior"}],
         "wanted":[{"cardKey":"\(panther)","name":"Swiftwind Panther Warrior","count":1,"pinProductID":719835,"pinFinish":"1st Edition"}],
         "decks":[{"id":"a","name":"Wind","format":"standard","active":true,"cards":
           [{"cardKey":"\(panther)","name":"Swiftwind Panther Warrior","section":"main","count":3,"productID":719834}]},
          {"id":"b","name":"Panther Warriors of the Long Night Decks","format":"standard","active":true,"cards":
           [{"cardKey":"\(panther)","name":"Swiftwind Panther Warrior","section":"side","count":2}]}]}
        """

    private func price(_ market: Double?) -> Price { Price(market: market, low: nil, mid: 50, high: nil) }

    /// Three finishes, the longest one without a price.
    private func pageModel() async throws -> AppModel {
        let model = try await model("yu-gi-oh", category: 2, screen: "all-cards", user: Self.user)
        let prices = GamePrices(day: "2099-12-31", finishes: Self.finishes, rows: [
            Self.superRare: [0: price(14.5), 1: price(9), 2: price(nil)], Self.starlight: [0: price(3.1)],
        ])
        try model.prices.replace("yu-gi-oh", with: prices, paths: model.paths)
        return model
    }

    private func page(_ model: AppModel, width: CGFloat, _ name: String = "card-page") async throws -> Host {
        try await page(CardTarget(gameID: "yu-gi-oh", cardKey: Self.panther, startProductID: Self.superRare), model, width: width, name)
    }

    private func page(_ target: some Hashable, _ model: AppModel, width: CGFloat, _ name: String) async throws -> Host {
        var path = NavigationPath()
        path.append(target)
        let state = CatalogScreenState(gameID: "yu-gi-oh", search: "")
        state.path = path
        let host = Host(stack(Bindable(state).path, on: .allCards) { Theme.ground }, model: model, height: 1500)
        host.window.setFrame(CGRect(x: -3000, y: -3000, width: width, height: 1500), display: true)
        #expect(await soon { host.accessible("card-title") != nil })
        try await Task.sleep(for: .milliseconds(700))
        host.look("\(name)-\(Int(width))")
        return host
    }

    /// On the screen, whose y runs upwards.
    private func frame(_ identifier: String, _ host: Host) throws -> CGRect {
        let element = try #require(host.accessible(identifier), "no \(identifier)")
        return try #require(element.value(forKey: "accessibilityFrame") as? CGRect)
    }

    /// 580: a 900 pt window with its sidebar at its widest; 670: at its usual width.
    @Test(arguments: [580, 670, 900, 1200]) func everyControlIsInThePage(width: CGFloat) async throws {
        let model = try await pageModel()
        let host = try await page(model, width: width)
        defer { host.window.close() }
        #expect(host.window.frame.width == width, "the content widened the window")
        let window = host.window.frame, right = try frame("wanted-plus", host).maxX
        for finish in Self.finishes {
            let name = try frame("card-finish-\(finish)", host)
            #expect(name.minX >= window.minX && name.maxX <= window.maxX)
            let steps = try ["count-minus-", "count-plus-", "sale-minus-", "sale-plus-"].map { try frame($0 + finish, host) }
            for (step, next) in zip(steps, steps.dropFirst()) { #expect(step.maxX < next.minX, "\(finish): the steppers touch") }
            #expect(steps[0].minX >= window.minX)
            #expect(steps[0].width >= Theme.quickAddStepWidth - 1, "the steppers are not the panel's: \(steps[0])")
            // One right edge for every row.
            #expect(abs(steps[3].maxX - right) < 1, "\(finish) ends at \(steps[3].maxX), Wanted at \(right)")
        }
        for id in ["deck-line-plus-a-main", "deck-line-plus-b-side"] { #expect(abs(try frame(id, host).maxX - right) < 1, "\(id)") }
        for id in ["wanted-pin", "wanted-unpin", "deck-line-printing-b-side", "card-sharing-buy", "card-add-to-deck", "open-tcgplayer",
                   "printing-row-\(Self.starlight)"] {
            let frame = try frame(id, host)
            #expect(frame.minX >= window.minX && frame.maxX <= window.maxX, "\(id): \(frame)")
        }
        // The page's two-line form: a long deck name has the column but for its section's name.
        if width < 900 { #expect(try frame("deck-line-name-b-side", host).minY >= frame("deck-line-plus-b-side", host).maxY - 1) }
    }

    /// A file this app must not read shows no count, and nothing can change.
    @Test func aRefusedFileLocksThePage() async throws {
        let model = try await model("yu-gi-oh", category: 2, screen: "all-cards", user: #"{"version":99}"#)
        let host = try await page(model, width: 900, "card-page-locked")
        defer { host.window.close() }
        func says(_ identifier: String) throws -> String {
            let element = try #require(host.accessible(identifier), "no \(identifier)")
            let texts = ["accessibilityValue", "accessibilityLabel"].compactMap { element.value(forKey: $0) as? String }
            return texts.first { !$0.isEmpty } ?? ""
        }
        #expect(try says("card-owned") == "In your collection: —")
        for value in ["count-value-Normal", "sale-value-Normal", "wanted-value"] { #expect(try says(value) == "—", "\(value)") }
        #expect(try says("card-counts-locked").hasPrefix("The counts cannot change: "))
        for control in ["count-minus-Normal", "count-plus-Normal", "sale-plus-Normal", "wanted-plus", "card-add-to-deck"] {
            let element = try #require(host.accessible(control), "no \(control)")
            #expect(element.value(forKey: "accessibilityEnabled") as? Bool == false, "\(control) is on")
        }
    }

    /// The pages of a printing and of a card that left the catalog: their rows are one line where they fit.
    @Test func theGonePages() async throws {
        let model = try await pageModel()
        for width in [CGFloat(580), 900] {
            let printing = try await page(UnknownPrinting(gameID: "yu-gi-oh", key: PrintingKey(productID: 1, finish: "Unlimited"),
                                                          name: "A Printing That Left"), model, width: width, "gone-printing")
            let name = try frame("card-finish-Unlimited", printing), plus = try frame("count-plus-Unlimited", printing)
            #expect(abs(name.midY - plus.midY) < 2, "\(width): not one line")
            #expect(try frame("sale-plus-Unlimited", printing).maxX <= printing.window.frame.maxX)
            printing.window.close()
            let card = try await page(UnknownCard(gameID: "yu-gi-oh", cardKey: "gone", name: "A Card That Left"), model, width: width, "gone-card")
            #expect(card.accessible("wanted-plus") != nil)
            card.window.close()
        }
    }

    /// The link stands under the bar, in the page; the window's title names the card for Mission Control.
    @Test func theLinkIsInThePage() async throws {
        let model = try await pageModel()
        let host = try await page(model, width: 900)
        defer { host.window.close() }
        #expect(try frame("open-tcgplayer", host).maxY <= frame("card-title", host).maxY)
        #expect(host.window.title == "Swiftwind Panther Warrior")
        // Headings for VoiceOver.
        for heading in ["card-title", "card-owned"] {
            #expect(host.accessible(heading)?.value(forKey: "accessibilityRole") as? String == "AXHeading", "\(heading)")
        }
    }

    @Test func aPrintingRowShowsThatPrinting() async throws {
        let model = try await pageModel()
        let host = try await page(model, width: 900)
        defer { host.window.close() }
        #expect(host.pressAccessible("printing-row-\(Self.starlight)"))
        #expect(await soon { host.accessible("count-plus-Unlimited") == nil && host.accessible("count-plus-1st Edition") != nil })
        #expect(host.pressAccessible("count-plus-1st Edition"))
        #expect(await soon { model.library.count(game: "yu-gi-oh", key: PrintingKey(productID: Self.starlight, finish: "1st Edition")) == 1 })
        host.look("card-page-other-printing")
    }

    /// In the app's own window at its test size, beside the sidebar.
    @Test func theSmallWindowKeepsItsWidth() async throws {
        let model = try await pageModel()
        let host = window(model)
        defer { host.window.close() }
        try await Task.sleep(for: .seconds(1))
        model.pendingCard = CardTarget(gameID: "yu-gi-oh", cardKey: Self.panther, startProductID: Self.superRare)
        #expect(await soon { host.accessible("card-title") != nil })
        try await Task.sleep(for: .milliseconds(700))
        host.look("card-page-window")
        // The width alone: a hosted window has no toolbar, so its height follows the bar of the page.
        #expect(host.window.frame.width == 900)
        #expect(try frame("sale-plus-1st Edition Holofoil", host).maxX <= host.window.frame.maxX)
    }
}
#endif

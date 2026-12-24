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

    private func page(_ model: AppModel, width: CGFloat) async throws -> Host {
        var path = NavigationPath()
        path.append(CardTarget(gameID: "yu-gi-oh", cardKey: Self.panther, startProductID: Self.superRare))
        let state = CatalogScreenState(gameID: "yu-gi-oh", search: "")
        state.path = path
        let host = Host(stack(Bindable(state).path, on: .allCards) { Theme.ground }, model: model, height: 1500)
        host.window.setFrame(CGRect(x: -3000, y: -3000, width: width, height: 1500), display: true)
        #expect(await soon { host.accessible("card-title") != nil })
        try await Task.sleep(for: .milliseconds(700))
        host.look("card-page-\(Int(width))")
        return host
    }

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
    }

    /// The link stands under the bar, in the page; the window's title names the card for Mission Control.
    @Test func theLinkIsInThePage() async throws {
        let model = try await pageModel()
        let host = try await page(model, width: 900)
        defer { host.window.close() }
        #expect(try frame("open-tcgplayer", host).maxY <= frame("card-title", host).maxY)
        #expect(host.window.title == "Swiftwind Panther Warrior")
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

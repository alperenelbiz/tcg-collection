import Foundation
import Testing
@testable import TCGCollection2

/// The fixture network (`-fixtures <dir>`) serves the three network protocols from the unit test bundle's Fixtures folder.
struct FixtureNetworkTests {
    @Test func catalogClientServesEveryGameFromFiles() async throws {
        let client = FileCatalogClient(directory: fixturesDirectory())
        for game in Games.all {
            let sets = try ProductParser.sets(try await client.groups(category: game.categoryID), game: game)
            #expect(!sets.isEmpty)
            let cards = try ProductParser.products(try await client.products(category: game.categoryID, group: sets[0].groupID), game: game).cards
            #expect(!cards.isEmpty)
        }
    }

    /// `-fixtureDelay`: only the products answer waits, and the wait ends when its task is cancelled.
    @Test func aDelayHoldsOnlyTheProductsAnswerAndIsCancellable() async throws {
        let client = FileCatalogClient(directory: fixturesDirectory(), productsDelay: .milliseconds(300))
        let clock = ContinuousClock()
        var start = clock.now
        _ = try await client.groups(category: 92)
        #expect(clock.now - start < .milliseconds(300))
        start = clock.now
        _ = try await client.products(category: 92, group: 24884)
        #expect(clock.now - start >= .milliseconds(300))
        let cancelled = Task { try await client.products(category: 92, group: 24884) }
        cancelled.cancel()
        await #expect(throws: CancellationError.self) { try await cancelled.value }
    }

    @Test func archiveClientAnswersAnyDayWithItsFile() async throws {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString + ".7z")
        #expect(try await FileArchiveClient(directory: fixturesDirectory()).download(day: "2030-05-05", to: file))
        var rows = 0; try PriceArchive.read(file, categories: [89, 92]) { _, _, r in rows += r.count }
        #expect(rows == 21)
    }

    /// The launch's clean-up judges a file by its date: what a fixture client serves is dated as a download, not as the
    /// fixture.
    @Test func aServedArchiveIsDatedNow() async throws {
        let folder = tempDir(), began = Date()
        let served = folder.appending(path: "prices-2030-05-05.ppmd.7z")
        #expect(try await FileArchiveClient(directory: fixturesDirectory()).download(day: "2030-05-05", to: served))
        let faked = folder.appending(path: "prices-2026-01-02.ppmd.7z")
        #expect(try await FakeArchive().download(day: "2026-01-02", to: faked))
        for file in [served, faked] { #expect(try sizeAndDate(file).date >= began) }
    }

    @Test func fetcherServesTheIndexAndAPicture() async throws {
        let fetcher = FileFetcher(directory: fixturesDirectory())
        let (index, s1) = try await fetcher.data(from: URL(string: "https://db.ygoprodeck.com/api/v7/cardinfo.php")!)
        #expect(s1 == 200); #expect(try YGOPictureIndex(cardinfo: index).pictureID(number: "JUSH-EN040", name: "") == 80181649)
        let (picture, s2) = try await fetcher.data(from: URL(string: "https://tcgplayer-cdn.tcgplayer.com/product/1_200w.jpg")!)
        #expect(s2 == 200); #expect(picture.count > 1000)
    }

    /// `…/events/<n>` is `event-<n>.html`; an event without a file is not found, as on the site.
    @Test func fetcherServesAnEventsPage() async throws {
        let fetcher = FileFetcher(directory: fixturesDirectory(), picturesDelay: .seconds(60))
        let (page, status) = try await fetcher.data(from: EventLink.url("100000000000000001"))
        #expect(status == 200)
        #expect(EventPageReader.page(page)?.name == "Nexus Night")
        let (nothing, missing) = try await fetcher.data(from: EventLink.url("1"))
        #expect(missing == 404)
        #expect(nothing.isEmpty)
    }

    @MainActor @Test func aModelOnTheFixtureNetworkFillsAllFourGames() async throws {
        let model = AppModel(options: .init(arguments: ["app", "-store", tempRoot().path, "-fixtures", fixturesDirectory().path]),
                             catalogClient: FileCatalogClient(directory: fixturesDirectory()),
                             archiveClient: FileArchiveClient(directory: fixturesDirectory()),
                             fetcher: FileFetcher(directory: fixturesDirectory()))
        let startedAt = Date()
        await model.start()
        for game in Games.all { #expect(try await model.reader.progress(game: game.id).fetched >= 1) }
        // The fixture archive (rows of 2026-01-02) answers the first day the model asks for, and the prices carry the
        // name of that day: the model's clock is not changed (two clock readings cover a start across 20:30 UTC).
        let asked = [PriceDay.wanted(now: startedAt), PriceDay.wanted(now: Date())]
        #expect(asked.contains(model.prices.day(game: "riftbound") ?? "none"))
        #expect(model.prices.prices(game: "riftbound", productID: 721334).contains { $0.finish == "Foil" })
    }
}

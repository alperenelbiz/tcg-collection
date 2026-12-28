import Foundation
import SwiftUI
import Testing
@testable import TCGCollection2

/// The fake catalog has the 14 Riftbound sets (groups-89.json) and no set for the other games.
/// The fake archive has the fixture archive as the one of 2026-01-02, and not-an-archive.7z as the one of 2026-01-03.
struct AppModelTests {
    /// On this morning (UTC) the app asks for the archive of 2026-01-02.
    static let day1 = TCGDate.date("2026-01-03T10:00:00")!
    /// On this morning it asks for the archive of 2026-01-03.
    static let day2 = TCGDate.date("2026-01-04T10:00:00")!

    let log = CallLog()
    let fakeCatalog: FakeCatalog
    let fakeArchive: FakeArchive
    let fakeFetcher: FakeFetcher

    init() throws {
        fakeCatalog = FakeCatalog(groups: try fixture("groups-89.json"), products: try fixture("products-89.json"), log: log)
        fakeArchive = FakeArchive(files: ["2026-01-02": "prices-2026-01-02.ppmd.7z", "2026-01-03": "not-an-archive.7z"], log: log)
        fakeFetcher = FakeFetcher(body: try fixture("cardinfo-sample.json"), log: log)
    }

    @MainActor private func model(_ arguments: [String], now: @escaping () -> Date = { Self.day1 }) -> AppModel {
        AppModel(options: .init(arguments: arguments), catalogClient: fakeCatalog, archiveClient: fakeArchive,
                 fetcher: fakeFetcher, now: now)
    }

    @Test func statusLines() {
        #expect(StatusText.catalog(.init(gameID: "magic-the-gathering", done: 120, total: 457, failed: 0), gameName: "Magic: The Gathering") == "Magic: The Gathering: 120 / 457 sets")
        #expect(StatusText.catalog(.init(gameID: "yu-gi-oh", done: 9, total: 659, failed: 3), gameName: "Yu-Gi-Oh!") == "Yu-Gi-Oh!: 9 / 659 sets · 3 failed")
        #expect(StatusText.done(result: .init(fetched: 2, failed: 0, newSets: [:]), priceDay: "2026-11-10") == "Catalog up to date · prices of 2026-11-10")
        #expect(StatusText.done(result: .init(fetched: 2, failed: 3, newSets: [:]), priceDay: nil) == "Catalog: 3 sets failed, they are tried again next time · no prices yet")
        #expect(StatusText.done(result: .init(fetched: 2, failed: 1, newSets: [:]), priceDay: nil) == "Catalog: 1 set failed, it is tried again next time · no prices yet")
        #expect(StatusText.done(result: .init(fetched: 2, failed: 0, newSets: [:]), priceDay: "2026-11-10", rulesPending: 0) == "Catalog up to date · prices of 2026-11-10")
        #expect(StatusText.done(result: .init(fetched: 2, failed: 0, newSets: [:]), priceDay: "2026-11-10", rulesPending: 3) == "Catalog up to date · 3 sets are updated tomorrow · prices of 2026-11-10")
        #expect(StatusText.done(result: .init(fetched: 2, failed: 0, newSets: [:]), priceDay: nil, rulesPending: 1) == "Catalog up to date · 1 set is updated tomorrow · no prices yet")
        #expect(StatusText.done(result: .init(fetched: 2, failed: 1, newSets: [:]), priceDay: nil, rulesPending: 5) == "Catalog: 1 set failed, it is tried again next time · no prices yet")
        #expect(StatusText.offline(priceDay: "2026-11-10") == "Offline · prices of 2026-11-10")
        #expect(StatusText.pricesLoaded(day: "2026-11-10") == "Loaded prices of 2026-11-10")
        #expect(StatusText.pricesLoaded(day: nil) == "No prices yet")
    }

    /// I2: the status line and the empty screen while a fresh store waits for the next UTC day.
    @Test func theLineOfAStoreThatWaitsForTheNextDay() {
        #expect(StatusText.resetWaits == "The catalog is downloaded again tomorrow: its sets were already fetched today.")
    }

    /// I2: a set list that could not be loaded is counted apart from failed sets, and named.
    @Test func statusLineNamesTheSetListsThatCouldNotBeLoaded() {
        #expect(StatusText.done(result: .init(fetched: 0, failed: 0, failedSetLists: 4, newSets: [:]), priceDay: nil) == "Catalog: the set list of 4 games could not be loaded · no prices yet")
        #expect(StatusText.done(result: .init(fetched: 3, failed: 0, failedSetLists: 1, newSets: [:]), priceDay: "2026-11-10") == "Catalog: the set list of 1 game could not be loaded · prices of 2026-11-10")
        #expect(StatusText.done(result: .init(fetched: 3, failed: 2, failedSetLists: 1, newSets: [:]), priceDay: nil) == "Catalog: the set list of 1 game could not be loaded; 2 sets failed, they are tried again next time · no prices yet")
    }

    /// I2: no network at first launch. Every set list fails; the final status is a failure that names the catalog first.
    @MainActor @Test func aStartWhoseSetListsAllFailEndsInAFailureThatNamesTheCatalog() async {
        await fakeCatalog.failGroups(true)
        let model = model(["app", "-store", tempRoot().path])
        await model.start()
        #expect(model.status == .failed("Catalog: the set list of 4 games could not be loaded · prices of 2026-01-02"))
    }

    /// A removal alone (no set fetched) refreshes the menus, the version counters and the history: the Art Series set
    /// was stored and fetched today under rules version 2.
    @MainActor @Test func aRemovalAloneRefreshesTheStoreViews() async throws {
        let magic = Games.game("magic-the-gathering")!
        let body = Data(#"{"success":true,"errors":[],"results":[{"groupId":24684,"name":"Reality Fracture","abbreviation":"RF","publishedOn":"2026-10-02T00:00:00","categoryId":1},{"groupId":24690,"name":"Art Series: The Hobbit","abbreviation":"AH","publishedOn":"2026-10-02T00:00:00","categoryId":1}]}"#.utf8)
        let catalog = FakeCatalog(groups: body, products: try fixture("products-1.json"), category: 1, log: log)
        let root = tempRoot()
        let model = AppModel(options: .init(arguments: ["app", "-store", root.path]), catalogClient: catalog,
                             archiveClient: fakeArchive, fetcher: fakeFetcher, now: { Self.day1 })
        let day = Self.day1
        try await model.store.upsertSets([SetRecord(groupID: 24690, gameID: magic.id, name: "Art Series: The Hobbit", abbreviation: "AH", publishedOn: nil)])
        try await model.store.replaceProducts(of: 24690, with: [product(id: 7, game: magic.id, groupID: 24690, name: "Smaug", number: "1", rarity: "Only Art Series", cardType: "Creature")], at: day)
        try await model.store.replaceProducts(of: 24684, with: try ProductParser.products(fixture("products-1.json"), game: magic).cards, at: day)
        try await model.store.setRulesVersion(2, game: magic.id)
        let before = (model.catalogVersion, model.filtersVersion)
        await model.start()
        #expect(await catalog.productCalls == 0)
        #expect(try await model.store.sets(game: magic.id).map(\.groupID) == [24684])
        #expect(try await model.store.search(game: magic.id, text: "", filter: .init(groupID: 24690), limit: 10).isEmpty)
        #expect(model.catalogVersion > before.0); #expect(model.filtersVersion > before.1)
        let lists = try #require(FacetLists.read(model.paths.facets(magic.id)))
        #expect(!lists.rarities.contains("Only Art Series"))
        #expect(!lists.rarities.isEmpty)
    }

    @MainActor @Test func startFillsCatalogPricesAndTheIndex() async throws {
        let model = model(["app", "-store", tempRoot().path])
        await model.start()
        #expect(try await model.store.progress(game: "riftbound").fetched == 14)
        #expect(model.reader !== model.store)                                    // the views read through their own store
        #expect(try await model.reader.progress(game: "riftbound").fetched == 14)
        #expect(model.prices.day(game: "riftbound") == "2026-01-02"); #expect(model.ygoIndex != nil)
        #expect(model.status == .idle("Catalog up to date · prices of 2026-01-02"))
        #expect(model.catalogVersion > 0)
    }

    /// Controller ruling: the game on screen gets its cards and prices first, then the other games in `Games.all` order.
    @MainActor @Test func theGameOnScreenComesFirstThenPricesThenTheOtherGames() async {
        let model = model(["app", "-store", tempRoot().path, "-game", "riftbound"])
        await model.start()
        #expect(await log.entries == ["groups 89", "archive 2026-01-02", "groups 1", "groups 2", "groups 92", "fetch cardinfo.php"])
    }

    /// I1: the sync belongs to the model, not to a window. The first window closes while the sync runs (its task is
    /// cancelled); a new window's `start()` waits for that same sync instead of starting a second one.
    @MainActor @Test(.timeLimit(.minutes(1))) func aSecondStartWhileOneRunsStartsNoSecondSync() async throws {
        let model = model(["app", "-store", tempRoot().path])
        let firstWindow = Task { await model.start() }
        while await fakeCatalog.groupCalls == 0 { try await Task.sleep(for: .milliseconds(2)) }
        firstWindow.cancel()                                                         // the window closes
        await model.start()                                                          // a new window opens
        #expect(await fakeCatalog.groupCalls == 4)                                   // one set list per game: one sync
        #expect(try await model.store.progress(game: "riftbound") == SetProgress(total: 14, fetched: 14, failed: 0))
        #expect(model.status == .idle("Catalog up to date · prices of 2026-01-02"))
    }

    /// Fix round 2, item 1: a game's catalog is settled once its catalog step of the running sync has ended, also with
    /// failed sets; before that (from launch, while due) and while it runs it is not. The price step runs between the game
    /// on screen and the other games: there the first is settled and the others are not.
    @MainActor @Test(.timeLimit(.minutes(1))) func aGamesCatalogIsSettledWhenItsStepHasEnded() async throws {
        let archive = GatedArchive()
        let model = AppModel(options: .init(arguments: ["app", "-store", tempRoot().path, "-game", "riftbound"]),
                             catalogClient: fakeCatalog, archiveClient: archive, fetcher: fakeFetcher, now: { Self.day1 })
        #expect(!model.catalogSettled(game: "riftbound"))                           // due in this run
        let run = Task { await model.start() }
        while await !archive.called { try await Task.sleep(for: .milliseconds(2)) }
        #expect(model.catalogSettled(game: "riftbound"))                            // its step ended; prices run
        #expect(!model.catalogSettled(game: "cyberpunk"))                           // still due
        await archive.release()
        await run.value
        #expect(Games.all.allSatisfy { model.catalogSettled(game: $0.id) })
    }

    @MainActor @Test func aStepWithFailedSetsEndsSettledAndOfflineIsSettled() async throws {
        await fakeCatalog.failEveryCall(after: 5)
        let model = model(["app", "-store", tempRoot().path])
        await model.start()
        #expect(try await model.store.progress(game: "riftbound").failed == 9)
        #expect(model.catalogSettled(game: "riftbound"))
        let offline = self.model(["app", "-store", tempRoot().path, "-offline", "YES"])
        #expect(offline.catalogSettled(game: "riftbound"))                          // no step in this run
    }

    /// `-exportPDF`: the screen it names takes the file once; another screen gets nothing.
    @MainActor @Test func theLaunchPDFIsTakenOnceByItsScreen() {
        let root = tempRoot()
        let file = root.appending(path: "out.pdf")
        let model = model(["app", "-store", root.path, "-offline", "YES", "-screen", "for-sale", "-exportPDF", file.path])
        #expect(model.takeLaunchPDF(for: .wanted) == nil)
        #expect(model.takeLaunchPDF(for: .forSale)?.path == file.path)
        #expect(model.takeLaunchPDF(for: .forSale) == nil)
        let outside = self.model(["app", "-store", root.path, "-offline", "YES", "-screen", "for-sale", "-exportPDF",
                                  tempRoot().appending(path: "out.pdf").path])
        #expect(outside.takeLaunchPDF(for: .forSale) == nil)
    }

    /// The save panel of a PDF ended: a failure that is not a cancel is said in the status line; a save or a cancel is not.
    @MainActor @Test func aFailedPDFSaveIsSaidInTheStatusLine() {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES"])
        model.pdfSaveEnded(.failure(CocoaError(.userCancelled)))
        #expect(model.statusNotice == nil)
        model.pdfSaveEnded(.success(URL(fileURLWithPath: "/tmp/riftbound-wanted-2026-11-13.pdf")))
        #expect(model.statusNotice == nil)
        let error = CocoaError(.fileWriteOutOfSpace)
        model.pdfSaveEnded(.failure(error))
        #expect(model.statusNotice == "The PDF could not be saved: \(error.localizedDescription)")
    }

    /// E8: the status line says it once when the count of pending cards goes up; a first value (the base after the
    /// folder's first read) says nothing.
    @Test func thePendingNoticeOnlyWhenTheCountGoesUp() {
        #expect(AppModel.pendingNotice(was: 0, now: 1) == "1 card needs a sharing decision.")
        #expect(AppModel.pendingNotice(was: 1, now: 3) == "3 cards need a sharing decision.")
        #expect(AppModel.pendingNotice(was: 3, now: 3) == nil)
        #expect(AppModel.pendingNotice(was: 3, now: 1) == nil)
        #expect(AppModel.pendingNotice(was: nil, now: 3) == nil)
        #expect(AppModel.pendingNotice(was: nil, now: 0) == nil)
    }

    /// E8 on the model: the first known count of a game is its base (cards already pending at launch say nothing); a
    /// count that goes up says it; an unknown count (no read yet) changes nothing; another game starts a new base.
    @MainActor @Test func thePendingCountOfTheGameOnScreenIsSaidWhenItGoesUp() {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES", "-game", "riftbound"])
        model.pendingCountChanged(nil, game: "riftbound")
        model.pendingCountChanged(2, game: "riftbound")
        #expect(model.statusNotice == nil)
        model.pendingCountChanged(nil, game: "riftbound")
        model.pendingCountChanged(2, game: "riftbound")
        #expect(model.statusNotice == nil)
        model.pendingCountChanged(1, game: "riftbound")
        #expect(model.statusNotice == nil)
        model.pendingCountChanged(2, game: "riftbound")
        #expect(model.statusNotice == "2 cards need a sharing decision.")
        model.gameID = "yu-gi-oh"
        model.pendingCountChanged(2, game: "riftbound")                 // a late value of the old game: not the base
        model.pendingCountChanged(4, game: "yu-gi-oh")
        #expect(model.statusNotice == "2 cards need a sharing decision.")
        model.pendingCountChanged(5, game: "yu-gi-oh")
        #expect(model.statusNotice == "5 cards need a sharing decision.")
    }

    /// Final fix A2: the pending notice never replaces the for-sale clamp notice; it waits and is said, with the count of
    /// that moment, once the clamp notice is gone.
    @MainActor @Test(.timeLimit(.minutes(1))) func thePendingNoticeWaitsBehindTheClampNotice() async throws {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES", "-game", "riftbound"])
        await model.start()
        model.noticeDuration = .milliseconds(300)
        model.pendingCountChanged(0, game: "riftbound")
        let key = PrintingKey(productID: 1, finish: "Normal")
        model.library.setCount(3, game: "riftbound", key: key, name: "A")
        model.library.setForSale(3, game: "riftbound", key: key, name: "A")
        model.library.setCount(1, game: "riftbound", key: key, name: "")
        try await until { model.statusNotice == "2 copies are no longer for sale." }
        model.pendingCountChanged(1, game: "riftbound")
        #expect(model.statusNotice == "2 copies are no longer for sale.")
        model.pendingCountChanged(2, game: "riftbound")
        #expect(model.statusNotice == "2 copies are no longer for sale.")
        try await until { model.statusNotice == "2 cards need a sharing decision." }
        try await until { model.statusNotice == nil }                            // said once
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.statusNotice == nil)
    }

    /// Final fix A2: behind an import's summary ("Imported: …") the pending notice waits, then is said.
    @MainActor @Test(.timeLimit(.minutes(1))) func thePendingNoticeWaitsBehindAnImportsSummary() async throws {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES", "-game", "riftbound"])
        await model.start()
        model.noticeDuration = .milliseconds(300)
        model.pendingCountChanged(0, game: "riftbound")
        await model.importApplied(.init(gameID: "riftbound", games: ["riftbound"], summary: "2 new"))
        #expect(model.statusNotice == "Imported: 2 new")
        model.pendingCountChanged(1, game: "riftbound")
        #expect(model.statusNotice == "Imported: 2 new")
        try await until { model.statusNotice == "1 card needs a sharing decision." }
    }

    /// Final fix A2: a pending notice that waited is not said when the count is back at or under its base by the time the
    /// other notice is gone.
    @MainActor @Test(.timeLimit(.minutes(1))) func aWaitingPendingNoticeIsDroppedWhenTheCountFallsBack() async throws {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES", "-game", "riftbound"])
        await model.start()
        model.noticeDuration = .milliseconds(300)
        model.pendingCountChanged(1, game: "riftbound")
        await model.importApplied(.init(gameID: "riftbound", games: ["riftbound"], summary: "2 new"))
        model.pendingCountChanged(3, game: "riftbound")
        model.pendingCountChanged(1, game: "riftbound")
        #expect(model.statusNotice == "Imported: 2 new")
        try await until { model.statusNotice == nil }
        try await Task.sleep(for: .milliseconds(200))
        #expect(model.statusNotice == nil)
    }

    /// Final fix A1: the sharing sheet's flag never outlives the sheet: its dismissal, and Wanted going away under it, clear
    /// the flag and the window's rows, so `showsSheet` is false again when no other sheet is open.
    @MainActor @Test func theSharingSheetsFlagEndsWithTheSheet() {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES"])
        let state = WantedScreenState(gameID: "riftbound")
        let need = CardNeed(cardKey: "x", name: "X", users: [], owned: 0, answer: nil, isBasic: false, sum: 2, need: 2,
                            inConflict: true, pending: true, fromDecks: 2)
        state.sharingNeeds = [need]
        model.showsSharing = true
        #expect(model.showsSheet)
        state.endSharing(model: model)                  // the sheet's onDismiss and Wanted's onDisappear
        #expect(!model.showsSharing && !model.showsSheet && state.sharingNeeds.isEmpty)
        // With another sheet open, `showsSheet` stays true for that one.
        state.sharingNeeds = [need]
        model.showsSharing = true
        model.showsNewDeck = true
        state.endSharing(model: model)
        #expect(!model.showsSharing && model.showsSheet && state.sharingNeeds.isEmpty)
    }

    @MainActor @Test func offlineStartTouchesNoNetwork() async {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES"])
        await model.start()
        #expect(await fakeCatalog.groupCalls == 0); #expect(await fakeArchive.calls.isEmpty); #expect(await fakeFetcher.calls == 0)
        #expect(model.status == .idle("Offline · no prices yet"))
    }

    @MainActor @Test func aBrokenArchiveKeepsTheOldPricesAndSaysSo() async throws {   // Review Focus 5
        var today = Self.day1
        let model = model(["app", "-store", tempRoot().path], now: { today })
        await model.start()
        #expect(model.prices.day(game: "riftbound") == "2026-01-02")
        today = Self.day2                                                            // the fake hands out not-an-archive.7z
        await model.refresh(rebuild: false)                                          // start() runs once per app run
        #expect(await fakeArchive.calls == ["2026-01-02", "2026-01-03"])
        #expect(model.prices.day(game: "riftbound") == "2026-01-02")
        if case .failed(let text) = model.status { #expect(text.hasPrefix("Prices:")) } else { Issue.record("no failure shown") }
    }

    /// Feedback 1: the launch cleans the picture cache once, in the background, in the folder of the run's root
    /// (`<root>/caches/pictures`): here the old small pictures go, a full-size one and the price archives stay.
    @MainActor @Test func theLaunchCleansThePictureCacheOfItsRoot() async throws {
        let root = tempRoot()
        let paths = AppPaths(root: root)
        let fm = FileManager.default
        try fm.createDirectory(at: paths.pictures, withIntermediateDirectories: true)
        try fm.createDirectory(at: paths.archives, withIntermediateDirectories: true)
        let small = paths.pictures.appending(path: "tcgplayer-cdn.tcgplayer.com-product-1_200w.jpg")
        let full = paths.pictures.appending(path: "tcgplayer-cdn.tcgplayer.com-product-1_in_1000x1000.jpg")
        let archive = paths.archives.appending(path: "prices-2026-01-02.ppmd.7z")
        for file in [small, full, archive] { try Data(repeating: 1, count: 2000).write(to: file) }
        #expect(paths.pictures == root.appending(path: "caches/pictures", directoryHint: .isDirectory))
        let model = model(["app", "-store", root.path, "-offline", "YES"])
        #expect(model.pictureCleaning == nil)                                        // not before the launch
        await model.start()
        let deleted = await model.pictureCleaning?.value
        #expect(deleted == ["tcgplayer-cdn.tcgplayer.com-product-1_200w.jpg"])
        #expect(!fm.fileExists(atPath: small.path))
        #expect(fm.fileExists(atPath: full.path) && fm.fileExists(atPath: archive.path))
    }

    /// I6: a store file that cannot be read is moved aside into `unreadable-<date>`; a fresh store at the normal path
    /// is filled by the sync.
    @MainActor @Test func anUnreadableStoreIsMovedAsideAndDownloadedAgain() async throws {
        let root = tempRoot()
        let paths = AppPaths(root: root)
        try Data("not a database".utf8).write(to: paths.catalogStore)
        let model = model(["app", "-store", root.path])
        #expect(model.status == .idle("The catalog could not be read and is downloaded again."))
        let aside = try FileManager.default.contentsOfDirectory(atPath: paths.support.path).filter { $0.hasPrefix("unreadable-") }
        let folder = try #require(aside.first)
        #expect(aside.count == 1)
        #expect(try String(contentsOf: paths.support.appending(path: "\(folder)/catalog.store"), encoding: .utf8) == "not a database")
        await model.start()
        #expect(try await model.store.progress(game: "riftbound").fetched == 14)
        #expect(model.status == .idle("Catalog up to date · prices of 2026-01-02"))
    }

    /// I6: when no fresh store can be made either (here: the support folder cannot be written), the store lives in
    /// memory, the status says so, and nothing is downloaded.
    @MainActor @Test func aStoreThatCannotBeMadeRunsInMemoryWithTheSyncOff() async throws {
        let root = tempRoot()
        let paths = AppPaths(root: root)
        try Data("not a database".utf8).write(to: paths.catalogStore)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: paths.support.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: paths.support.path) }
        let model = model(["app", "-store", root.path])
        #expect(model.canSync == false)
        await model.start()
        if case .failed(let text) = model.status { #expect(text.hasPrefix("Catalog: the store cannot be opened")) } else { Issue.record("no failure shown") }
        #expect(await fakeCatalog.groupCalls == 0)
        try await model.store.replaceProducts(of: 1, with: [product(id: 1)], at: .now)   // the store in memory works
        #expect(try await model.reader.product(1) != nil)
    }

    /// P8 (as changed by fix round 1 of task 4): only a file that is corrupt or not a database is moved aside; a failed
    /// migration keeps the file. Here the store is healthy but its folder cannot be written: the file stays, the model
    /// runs in memory with the sync off.
    @MainActor @Test func aStoreThatCannotBeOpenedForAnotherReasonIsNotMoved() async throws {
        // the support folder is made read-only after a healthy store was written; the model starts in memory,
        // the store file is still at its path, no unreadable-… folder exists, and start() makes no network call
        let root = tempRoot()
        let paths = AppPaths(root: root)
        // SQLite opens a store in a read-only folder while its -wal and -shm files exist (seen on macOS 27); without
        // them the open fails with SQLITE_READONLY_DIRECTORY. `writeClosedStore` leaves none.
        try await writeClosedStore(at: paths.catalogStore)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: paths.support.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: paths.support.path) }
        let model = model(["app", "-store", root.path])
        let inMemory = model.store.modelContainer.configurations.allSatisfy { $0.isStoredInMemoryOnly }
        #expect(inMemory)
        #expect(model.canSync == false)
        await model.start()
        if case .failed(let text) = model.status { #expect(text.hasPrefix("Catalog: the store cannot be opened")) } else { Issue.record("no failure shown") }
        #expect(FileManager.default.fileExists(atPath: paths.catalogStore.path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: paths.support.path).filter { $0.hasPrefix("unreadable-") }.isEmpty)
        #expect(await fakeCatalog.groupCalls == 0); #expect(await fakeArchive.calls.isEmpty); #expect(await fakeFetcher.calls == 0)
    }

    /// P8 where a move would work: the folder can be written, but the store file cannot be read (no permission).
    /// Phase 1 moved such a file aside and downloaded everything again.
    @MainActor @Test func aStoreFileThatCannotBeReadIsNotMoved() async throws {
        let root = tempRoot()
        let paths = AppPaths(root: root)
        try await writeClosedStore(at: paths.catalogStore)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: paths.catalogStore.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: paths.catalogStore.path) }
        let model = model(["app", "-store", root.path])
        #expect(model.canSync == false)
        await model.start()
        if case .failed(let text) = model.status { #expect(text.hasPrefix("Catalog: the store cannot be opened (")) } else { Issue.record("no failure shown") }
        #expect(FileManager.default.fileExists(atPath: paths.catalogStore.path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: paths.support.path).filter { $0.hasPrefix("unreadable-") }.isEmpty)
        #expect(await fakeCatalog.groupCalls == 0)
    }

    /// Fix round 1, item 1: a store whose schema this build does not know is a readable database (Core Data reads its
    /// metadata). It is kept: in memory, sync off, and a text that says what to do.
    @MainActor @Test func aStoreOfAnUnknownSchemaIsKept() async throws {
        let root = tempRoot()
        let paths = AppPaths(root: root)
        try ForeignSchema.writeStore(at: paths.catalogStore)
        let model = model(["app", "-store", root.path])
        #expect(model.canSync == false)
        await model.start()
        #expect(model.status == .failed("This catalog was written by a newer version of the app. Update the app, or reset the catalog."))
        #expect(FileManager.default.fileExists(atPath: paths.catalogStore.path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: paths.support.path).filter { $0.hasPrefix("unreadable-") }.isEmpty)
        #expect(await fakeCatalog.groupCalls == 0)
    }

    /// M8: a store kept for lack of disk space offers no reset: a reset frees nothing and downloads onto a full disk. A
    /// store kept for another reason offers one; a store that opens needs none.
    @MainActor @Test func aStoreKeptForLackOfSpaceOffersNoReset() async throws {
        let root = tempRoot()
        try await writePhase1Store(at: AppPaths(root: root).catalogStore)          // it needs a migration
        let full = AppModel(options: .init(arguments: ["app", "-store", root.path]), catalogClient: fakeCatalog,
                            archiveClient: fakeArchive, fetcher: fakeFetcher, now: { Self.day1 }, availableCapacity: { _ in 0 })
        #expect(full.storeFailure?.hasPrefix("Not enough free disk space to update the catalog") == true)
        #expect(full.canResetCatalog == false)

        let foreign = tempRoot()
        try ForeignSchema.writeStore(at: AppPaths(root: foreign).catalogStore)
        #expect(model(["app", "-store", foreign.path]).canResetCatalog)
        #expect(model(["app", "-store", tempRoot().path]).canResetCatalog == false)
    }

    /// A store file cut short: Core Data cannot read its metadata (SQLITE_CORRUPT). It is moved aside and downloaded again.
    @MainActor @Test func aTruncatedStoreIsMovedAsideAndDownloadedAgain() async throws {
        let root = tempRoot()
        let paths = AppPaths(root: root)
        try await writeClosedStore(at: paths.catalogStore)
        let handle = try FileHandle(forUpdating: paths.catalogStore)
        try handle.truncate(atOffset: 8192)
        try handle.close()
        let model = model(["app", "-store", root.path])
        #expect(model.status == .idle("The catalog could not be read and is downloaded again."))
        let aside = try FileManager.default.contentsOfDirectory(atPath: paths.support.path).filter { $0.hasPrefix("unreadable-") }
        #expect(aside.count == 1)
        await model.start()
        #expect(try await model.store.progress(game: "riftbound").fetched == 14)
    }

    /// Fix round 1, item 2: in the store-failure state "Reset the catalog…" sets a flag in the model's preferences. The
    /// next launch on the same root sets the store aside, opens a fresh one, clears the flag, and syncs normally.
    @MainActor @Test func aResetAskedForAfterAStoreFailureHappensAtTheNextLaunch() async throws {
        let root = tempRoot()
        let paths = AppPaths(root: root)
        try ForeignSchema.writeStore(at: paths.catalogStore)                   // kept: the model runs in memory
        let failed = model(["app", "-store", root.path])
        #expect(failed.storeFailure == StatusText.storeFromNewerVersion)
        #expect(failed.catalogResetRequested == false)
        failed.requestCatalogReset()
        #expect(failed.catalogResetRequested)
        let preferences = try #require(UserDefaults(suiteName: paths.support.appending(path: "preferences").path))
        #expect(preferences.bool(forKey: "resetCatalogOnNextLaunch"))

        let next = model(["app", "-store", root.path])                         // the next launch
        #expect(next.storeFailure == nil); #expect(next.canSync)
        #expect(next.status == .idle("The catalog was reset and is downloaded again."))
        #expect(preferences.bool(forKey: "resetCatalogOnNextLaunch") == false)
        let aside = try FileManager.default.contentsOfDirectory(atPath: paths.support.path).filter { $0.hasPrefix("unreadable-") }
        let folder = try #require(aside.first)
        #expect(aside.count == 1)
        #expect(FileManager.default.fileExists(atPath: paths.support.appending(path: "\(folder)/catalog.store").path))
        await next.start()
        #expect(try await next.store.progress(game: "riftbound").fetched == 14)
        #expect(next.status == .idle("Catalog up to date · prices of 2026-01-02"))
    }

    /// The status line and the empty screen while the catalog sync waits for the next UTC day.
    private static let waits = "The catalog is downloaded again tomorrow: its sets were already fetched today."

    /// The model's preferences of a store root (`<root>/support/preferences.plist`).
    private func preferences(_ root: URL) throws -> UserDefaults {
        try #require(UserDefaults(suiteName: AppPaths(root: root).support.appending(path: "preferences").path))
    }

    /// I2, controller ruling 2: tcgcsv's day rule outlives the store. After a reset on the UTC day of a fetch, the catalog
    /// sync waits for the next UTC day: in the launch that sets the store aside (also Refresh, Rebuild and Try again)
    /// and in every later launch that day. One UTC day later the sync runs. The price and index steps keep their own
    /// once-a-day rules: here they find the day's prices and the index on disk and ask for nothing.
    @MainActor @Test func aResetOnTheDayOfAFetchWaitsForTheNextUTCDay() async throws {
        let root = tempRoot()
        let paths = AppPaths(root: root)
        let preferences = try self.preferences(root)
        do {                                                                    // the launch that fetches, on day1
            let first = model(["app", "-store", root.path])
            await first.start()
            #expect(try await first.store.progress(game: "riftbound").fetched == 14)
            #expect(preferences.string(forKey: "lastCatalogFetchDay") == "2026-01-03")
            first.requestCatalogReset()
        }
        try await waitUntilClosed(paths.catalogStore)                           // the app has quit
        let groups = await fakeCatalog.groupCalls, products = await fakeCatalog.productCalls
        let archives = await fakeArchive.calls, fetches = await fakeFetcher.calls

        let reset = model(["app", "-store", root.path])                         // the reset launch, the same UTC day
        #expect(reset.status == .idle(Self.waits)); #expect(reset.catalogWaits) // the move alone says so, before a read
        await reset.start()
        await reset.refresh(rebuild: false)                                      // Refresh, and Try again
        await reset.refresh(rebuild: true)                                       // Rebuild
        #expect(reset.status == .idle(Self.waits)); #expect(reset.catalogWaits) // the empty screen: no Try again
        #expect(try await reset.store.progress(game: "riftbound").fetched == 0) // the fresh store
        #expect(try FileManager.default.contentsOfDirectory(atPath: paths.support.path).filter { $0.hasPrefix("unreadable-") }.count == 1)

        let later = model(["app", "-store", root.path])                         // a later launch, the same UTC day
        await later.start()
        #expect(later.catalogWaits); #expect(later.status == .idle(Self.waits))
        #expect(await fakeCatalog.groupCalls == groups); #expect(await fakeCatalog.productCalls == products)
        #expect(await fakeArchive.calls == archives); #expect(await fakeFetcher.calls == fetches)

        let tomorrow = model(["app", "-store", root.path], now: { Self.day2 })  // a launch one UTC day later
        await tomorrow.start()
        #expect(tomorrow.catalogWaits == false)
        #expect(await fakeCatalog.groupCalls == groups + 4); #expect(await fakeCatalog.productCalls == products + 14)
        #expect(try await tomorrow.store.progress(game: "riftbound").fetched == 14)
        #expect(preferences.string(forKey: "lastCatalogFetchDay") == "2026-01-04")
    }

    /// I2, the other way a store is set aside: a file that cannot be read, on the UTC day of the last fetch.
    @MainActor @Test func anUnreadableStoreOnTheDayOfAFetchWaitsForTheNextUTCDay() async throws {
        let root = tempRoot()
        try preferences(root).set("2026-01-03", forKey: "lastCatalogFetchDay")
        try Data("not a database".utf8).write(to: AppPaths(root: root).catalogStore)
        let model = model(["app", "-store", root.path])
        #expect(model.status == .idle(Self.waits))
        await model.start()
        #expect(await fakeCatalog.groupCalls == 0); #expect(await fakeCatalog.productCalls == 0)
        #expect(model.status == .idle(Self.waits))
    }

    /// I2, must not hold: a brand-new install has no `lastCatalogFetchDay`.
    @MainActor @Test func aBrandNewInstallIsNotHeld() async throws {
        let root = tempRoot()
        #expect(try preferences(root).string(forKey: "lastCatalogFetchDay") == nil)
        let model = model(["app", "-store", root.path])
        await model.start()
        #expect(model.catalogWaits == false)
        #expect(await fakeCatalog.groupCalls == 4); #expect(await fakeCatalog.productCalls == 14)
    }

    /// I2, must not hold: a first download cut short on the day it ran. The day is today, but the store has fetched
    /// sets: the next launch that day fetches the remaining sets.
    @MainActor @Test func aFirstDownloadCutShortGoesOnTheSameDay() async throws {
        let root = tempRoot()
        await fakeCatalog.failEveryCall(after: 5)                                // the network drops after 5 sets
        do {
            let first = model(["app", "-store", root.path])
            await first.start()
            #expect(try await first.store.progress(game: "riftbound").fetched == 5)
        }
        #expect(try preferences(root).string(forKey: "lastCatalogFetchDay") == "2026-01-03")
        await fakeCatalog.failEveryCall(after: nil)
        await fakeCatalog.resetCounts()
        let next = model(["app", "-store", root.path])                           // the same UTC day
        await next.start()
        #expect(next.catalogWaits == false)
        #expect(await fakeCatalog.productCalls == 9)                             // the 9 sets not fetched yet
        #expect(try await next.store.progress(game: "riftbound").fetched == 14)
    }

    /// I2, must not hold: the next UTC day. The store file is gone (deleted by hand) on the day of a fetch: the sync
    /// waits. When the clock passes midnight UTC, Refresh runs it.
    @MainActor @Test func theNextUTCDayIsNotHeld() async throws {
        let root = tempRoot()
        try preferences(root).set("2026-01-03", forKey: "lastCatalogFetchDay")
        var today = Self.day1
        let model = model(["app", "-store", root.path], now: { today })
        await model.start()
        #expect(model.catalogWaits); #expect(await fakeCatalog.groupCalls == 0)
        // Not held: this root has no prices and no index yet, so the price and index steps fetch them once.
        #expect(await fakeArchive.calls == ["2026-01-02"]); #expect(await fakeFetcher.calls == 1)
        #expect(model.status == .idle(Self.waits))
        today = Self.day2
        await model.refresh(rebuild: false)
        #expect(model.catalogWaits == false)
        #expect(await fakeCatalog.groupCalls == 4); #expect(await fakeCatalog.productCalls == 14)
    }

    @MainActor @Test func theChosenGameIsRemembered() {
        let root = tempRoot().path
        let first = model(["app", "-store", root])
        first.gameID = "cyberpunk"
        #expect(model(["app", "-store", root]).gameID == "cyberpunk")
        #expect(model(["app", "-store", root, "-game", "riftbound"]).gameID == "riftbound")   // -game wins
        #expect(model(["app", "-store", root, "-game", "pokemon"]).gameID == "cyberpunk")     // an unknown id is ignored
        #expect(model(["app", "-store", tempRoot().path]).gameID == "magic-the-gathering")   // another root, nothing saved
    }

    /// The sidebar selection is kept in the root's preferences (key `screen`); a new root opens on the Collection.
    @MainActor @Test func theChosenScreenIsRemembered() {
        let root = tempRoot().path
        let first = model(["app", "-store", root])
        #expect(first.screen == .collection)
        first.screen = .allCards
        #expect(model(["app", "-store", root]).screen == .allCards)
        #expect(model(["app", "-store", root, "-screen", "collection"]).screen == .collection)   // -screen wins
        #expect(model(["app", "-store", root, "-screen", "sold"]).screen == .allCards)           // an unknown name is ignored
        #expect(model(["app", "-store", tempRoot().path]).screen == .collection)                 // another root, nothing saved
        model(["app", "-store", root]).screen = .forSale
        #expect(model(["app", "-store", root]).screen == .forSale)
        #expect(model(["app", "-store", root, "-screen", "for-sale"]).screen == .forSale)
        model(["app", "-store", root]).screen = .wanted
        #expect(model(["app", "-store", root]).screen == .wanted)
        #expect(model(["app", "-store", root, "-screen", "wanted"]).screen == .wanted)
    }

    /// Phase 3A: a deck screen is stored as `deck:<id>`. A stored or launched deck that is not in the game's file once the
    /// folder is read opens the Collection; one that is there stays. A game switch leaves a deck screen for the Collection
    /// (a deck belongs to one game).
    @MainActor @Test func aDeckScreenIsRememberedAndFallsBackWhenItsDeckIsGone() async throws {
        let root = tempRoot()
        let user = AppPaths.userTestRoot(root)
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        try Data(#"{"version":1,"decks":[{"id":"kept","name":"K","format":"standard","active":false,"cards":[]}]}"#.utf8)
            .write(to: user.appending(path: "riftbound.json"))
        let first = model(["app", "-store", root.path, "-offline", "YES", "-game", "riftbound"])
        first.screen = .deck("kept")
        let again = model(["app", "-store", root.path, "-offline", "YES", "-game", "riftbound"])
        #expect(again.screen == .deck("kept"))
        await again.start()
        #expect(again.screen == .deck("kept"))
        again.gameID = "cyberpunk"
        #expect(again.screen == .collection)

        let launched = model(["app", "-store", root.path, "-offline", "YES", "-game", "riftbound", "-screen", "deck:gone"])
        #expect(launched.screen == .deck("gone"))
        await launched.start()
        #expect(launched.screen == .collection)
    }

    /// The New Deck sheet is one of the app's sheets: For Sale's Sold dialog does not open again under it.
    @MainActor @Test func theNewDeckSheetCountsAsASheet() {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES"])
        #expect(!model.showsSheet)
        model.showsNewDeck = true
        #expect(model.showsSheet)
    }

    /// `-card` opens a card page, which lives under All cards: the screen follows, whatever `-screen` says.
    @MainActor @Test func aLaunchCardShowsAllCards() async throws {
        let root = tempRoot()
        try await writeClosedStore(at: AppPaths(root: root).catalogStore,
                                   products: try ProductParser.products(fixture("products-89.json"), game: Games.game("riftbound")!).cards)
        let model = model(["app", "-store", root.path, "-offline", "YES", "-screen", "collection", "-card", "721334"])
        #expect(model.screen == .collection)
        await model.start()
        #expect(model.pendingCard?.startProductID == 721334); #expect(model.screen == .allCards)
    }

    @Test func theYuGiOhIndexIsFetchedWhenMissingOrAtMostOnceADayForNewSets() {   // D9
        let morning = TCGDate.date("2026-11-11T08:00:00")!, evening = TCGDate.date("2026-11-11T21:00:00")!
        let yesterday = TCGDate.date("2026-11-10T21:00:00")!
        func needs(_ hasIndex: Bool, current: Bool = true, newSets: Int = 0, attempted: Bool = false, written: Date?) -> Bool {
            AppModel.needsYGOIndex(hasIndex: hasIndex, isCurrent: current, newSets: newSets, attemptedToday: attempted,
                                   writtenAt: written, now: evening)
        }
        #expect(needs(false, written: nil))
        #expect(needs(true, written: yesterday) == false)
        #expect(needs(true, newSets: 2, written: yesterday))
        #expect(needs(true, newSets: 2, written: morning) == false)
        // An index of an older version (no types) is fetched once, not on the day it was written, and without new sets.
        #expect(needs(true, current: false, written: yesterday))
        #expect(needs(true, current: false, written: morning) == false)
        #expect(needs(true, current: false, written: nil))
        #expect(needs(true, current: true, written: yesterday) == false)
        // A request already made today (it may have failed) forbids another, in every case.
        #expect(needs(false, attempted: true, written: nil) == false)
        #expect(needs(true, current: false, attempted: true, written: yesterday) == false)
        #expect(needs(true, newSets: 3, attempted: true, written: yesterday) == false)
    }

    /// A failing `cardinfo.php` is asked once per UTC day: a second sync step the same day sends nothing.
    @MainActor @Test func aFailedYuGiOhIndexRequestIsNotRepeatedTheSameDay() async throws {
        let failing = FakeFetcher(body: Data(), status: 503)
        let root = tempRoot()
        let make = {
            AppModel(options: .init(arguments: ["app", "-store", root.path]), catalogClient: self.fakeCatalog,
                     archiveClient: self.fakeArchive, fetcher: failing, now: { Self.day1 })
        }
        let first = make()
        await first.start()
        #expect(await failing.calls == 1 && first.ygoIndex == nil)
        await first.refresh(rebuild: false)
        await make().start()                                                       // another launch, same root and day
        #expect(await failing.calls == 1)
    }

    @MainActor @Test func theFilterListsAreWrittenAfterASyncAndReadAtTheNextLaunch() async throws {
        let root = tempRoot()
        let first = model(["app", "-store", root.path])
        #expect(first.facets(game: "riftbound") == nil)
        await first.start()
        let paths = AppPaths(root: root)
        let lists = try #require(first.facets(game: "riftbound"))
        #expect(lists.types.contains("Gear")); #expect(FacetLists.read(paths.facets("riftbound")) == lists)
        let second = model(["app", "-store", root.path, "-offline", "YES"])
        #expect(second.facets(game: "riftbound") == lists)                          // before any store read
    }

    /// F3: a launch on a root with products and no sets file makes the file and the index, also offline; a game without
    /// products gets none.
    @MainActor @Test func aMissingSetIndexIsMadeFromTheStoreAtLaunch() async throws {
        let root = tempRoot()
        let paths = AppPaths(root: root)
        try await writeClosedStore(at: paths.catalogStore,
                                   products: [product(id: 2, number: "10"), product(id: 1, number: "2"), product(id: 3, number: "")])
        let model = model(["app", "-store", root.path, "-offline", "YES"])
        #expect(model.setIndexes["riftbound"] == nil)
        await model.start()
        await model.waitForSetIndexes()
        #expect(model.setIndexes["riftbound"] == SetIndex(sets: [1: [1, 2, 3]]))
        #expect(SetIndex.read(paths.sets("riftbound")) == model.setIndexes["riftbound"])
        #expect(model.setIndexes["yu-gi-oh"] == nil)
        #expect(!FileManager.default.fileExists(atPath: paths.sets("yu-gi-oh").path))
    }

    /// F3: a launch with the sets file reads it before any store read and does not scan: a made-up file that differs
    /// from the store is kept as it is.
    @MainActor @Test func aSetIndexFileIsReadAtLaunchWithoutAScan() async throws {
        let root = tempRoot()
        let paths = AppPaths(root: root)
        try await writeClosedStore(at: paths.catalogStore, products: [product(id: 1, number: "1")])
        let first = model(["app", "-store", root.path, "-offline", "YES"])
        await first.start()                                                         // makes the facets and sets files
        await first.waitForSetIndexes()
        #expect(first.setIndexes["riftbound"] == SetIndex(sets: [1: [1]]))
        let madeUp = SetIndex(sets: [77: [5, 6]])
        try madeUp.write(to: paths.sets("riftbound"))
        let second = model(["app", "-store", root.path, "-offline", "YES"])
        #expect(!second.setIndexIsDue("riftbound"))                                  // a file and no mark
        var scanned: [String] = []
        second.setIndexScanHook = { scanned.append($0) }
        await second.start()
        await second.waitForSetIndexes()
        #expect(second.setIndexes["riftbound"] == madeUp)                            // no scan replaced it
        #expect(SetIndex.read(paths.sets("riftbound")) == madeUp)
        #expect(!scanned.contains("riftbound"))
    }

    /// Final fix A1: the files are read by the launch, off the main actor, not by `init`: a new model has no index (the
    /// first window's state does not wait for the read) and every game counts as in work until the launch has read them;
    /// the launch then sets the file's index, raises its version, and scans nothing.
    @MainActor @Test func theSetIndexFilesAreReadByTheLaunchNotByInit() async throws {
        let root = tempRoot()
        let paths = AppPaths(root: root)
        try await writeClosedStore(at: paths.catalogStore, products: [product(id: 1, number: "1")])
        try FileManager.default.createDirectory(at: paths.support, withIntermediateDirectories: true)
        let madeUp = SetIndex(sets: [77: [5, 6]])
        try madeUp.write(to: paths.sets("riftbound"))
        let model = model(["app", "-store", root.path, "-offline", "YES"])
        #expect(model.setIndexes.isEmpty)
        #expect(model.setIndexVersions.isEmpty)
        #expect(model.setIndexInWork("riftbound"))
        var scanned: [String] = []
        model.setIndexScanHook = { scanned.append($0) }
        await model.start()
        await model.waitForSetIndexes()
        #expect(model.setIndexes["riftbound"] == madeUp)
        #expect(model.setIndexVersions["riftbound"] == 1)
        #expect(!scanned.contains("riftbound"))
        #expect(!model.setIndexInWork("riftbound"))
        #expect(model.setIndexesInWork.isEmpty)
    }

    /// Final fix A3: a catalog step that changed a game marks its index due at its first set; when the index is not
    /// stored (here: the scan fails, as a quit before it would leave it), the next launch scans the game although its file
    /// exists, and clears the mark once the index is stored.
    @MainActor @Test func aDueSetIndexSurvivesAQuitAndIsScannedAtTheNextLaunch() async throws {
        struct Failed: Error {}
        let root = tempRoot()
        let paths = AppPaths(root: root)
        try FileManager.default.createDirectory(at: paths.support, withIntermediateDirectories: true)
        let madeUp = SetIndex(sets: [77: [5, 6]])
        try madeUp.write(to: paths.sets("riftbound"))
        let first = model(["app", "-store", root.path])
        first.setIndexScanHook = { _ in throw Failed() }
        await first.start()                                                          // the step stores the 14 sets
        await first.waitForSetIndexes()
        #expect(first.setIndexIsDue("riftbound"))
        #expect(!first.setIndexIsDue("yu-gi-oh"))                                    // no set of it in the fake catalog
        #expect(SetIndex.read(paths.sets("riftbound")) == madeUp)
        let second = model(["app", "-store", root.path, "-offline", "YES"])
        var scanned: [String] = []
        second.setIndexScanHook = { scanned.append($0) }
        await second.start()
        await second.waitForSetIndexes()
        #expect(scanned == ["riftbound"])
        let index = try #require(second.setIndexes["riftbound"])
        #expect(index != madeUp)
        #expect(!index.sets.isEmpty)
        #expect(SetIndex.read(paths.sets("riftbound")) == index)
        #expect(!second.setIndexIsDue("riftbound"))                                  // cleared after the scan
        let third = model(["app", "-store", root.path, "-offline", "YES"])
        scanned = []
        third.setIndexScanHook = { scanned.append($0) }
        await third.start()
        await third.waitForSetIndexes()
        #expect(scanned.isEmpty)                                                     // a file and no mark: no scan
    }

    /// Final fix follow-up: a store that runs in memory (its file could not be opened) never writes an index file: a
    /// marked game is not scanned (the empty store would write `{}` over a good file), and its mark stays; a game
    /// without a file is not scanned either.
    @MainActor @Test func aStoreInMemoryWritesNoIndexAndKeepsTheMarks() async throws {
        let root = tempRoot()
        let paths = AppPaths(root: root)
        try ForeignSchema.writeStore(at: paths.catalogStore)                        // kept: the model runs in memory
        let good = SetIndex(sets: [77: [5, 6]])
        try good.write(to: paths.sets("riftbound"))
        let bytes = try Data(contentsOf: paths.sets("riftbound"))
        let preferences = try #require(UserDefaults(suiteName: paths.support.appending(path: "preferences").path))
        AppModel.markSetIndexDue("riftbound", in: preferences)
        let model = model(["app", "-store", root.path, "-offline", "YES"])
        #expect(model.storeFailure != nil)
        var scanned: [String] = []
        model.setIndexScanHook = { scanned.append($0) }
        await model.start()
        await model.waitForSetIndexes()
        model.requestSetIndex("yu-gi-oh")                                            // a request in this run too
        await model.waitForSetIndexes()
        #expect(scanned.isEmpty)
        #expect(try Data(contentsOf: paths.sets("riftbound")) == bytes)
        #expect(model.setIndexes["riftbound"] == good)                               // the file is still read
        #expect(model.setIndexIsDue("riftbound"))
        #expect(!FileManager.default.fileExists(atPath: paths.sets("yu-gi-oh").path))
        #expect(model.setIndexesInWork.isEmpty)
    }

    /// A3: the mark of an index stored while the game's catalog step is still to come stays until that step ends; a step
    /// that does not change the game then clears it (no scan needed), so an online launch does not scan the game again.
    @MainActor @Test func aDueMarkStoredDuringItsStepIsClearedWhenTheStepChangesNothing() async throws {
        let root = tempRoot()
        let paths = AppPaths(root: root)
        let first = model(["app", "-store", root.path])
        await first.start()
        await first.waitForSetIndexes()
        #expect(!first.setIndexIsDue("riftbound"))
        // A mark left by a step cut short: the next launch (same UTC day: nothing is fetched again) scans the game during
        // its pending step, then the step ends without a change.
        AppModel.markSetIndexDue("riftbound", in: UserDefaults(suiteName: paths.support.appending(path: "preferences").path)!)
        let second = model(["app", "-store", root.path])
        var scanned: [String] = []
        second.setIndexScanHook = { scanned.append($0) }
        await second.start()
        await second.waitForSetIndexes()
        #expect(scanned == ["riftbound"])
        #expect(!second.setIndexIsDue("riftbound"))
    }

    /// F3: a catalog step that changed a game writes its set index after its facets file, once the step has told the
    /// menus; the next launch reads it.
    @MainActor @Test func theSetIndexIsWrittenAfterASync() async throws {
        let root = tempRoot()
        let first = model(["app", "-store", root.path])
        var seen: [(game: String, facets: Bool)] = []
        first.setIndexScanHook = { game in seen.append((game, first.facets(game: game) != nil)) }
        await first.start()
        await first.waitForSetIndexes()
        let index = try #require(first.setIndexes["riftbound"])
        #expect(!index.sets.isEmpty)
        #expect(SetIndex.read(AppPaths(root: root).sets("riftbound")) == index)
        let riftbound = seen.filter { $0.game == "riftbound" }
        let afterFacets = riftbound.allSatisfy { $0.facets }
        #expect(!riftbound.isEmpty); #expect(afterFacets)
        let second = model(["app", "-store", root.path, "-offline", "YES"])
        await second.start()
        await second.waitForSetIndexes()
        #expect(second.setIndexes["riftbound"] == index)
    }

    /// The owner's first launch after phase 4A: facets files, no sets files. The facets are not scanned again, and the
    /// launch (its sync, prices and settled state) ends while every index scan is still held; the index comes after.
    @MainActor @Test func aLaunchWithFacetsAndNoSetIndexDoesNotWaitForTheIndex() async throws {
        let root = tempRoot()
        let paths = AppPaths(root: root)
        let first = model(["app", "-store", root.path])
        await first.start()
        await first.waitForSetIndexes()
        let made = try #require(first.setIndexes["riftbound"])
        try FileManager.default.removeItem(at: paths.sets("riftbound"))
        let madeUpLists = FacetLists(rarities: ["Made Up"], types: ["Made Up"])
        try madeUpLists.write(to: paths.facets("riftbound"))
        let second = model(["app", "-store", root.path])
        let (release, releaser) = AsyncStream.makeStream(of: Void.self)
        var held: [String] = []
        second.setIndexScanHook = { game in
            held.append(game)
            for await _ in release {}
        }
        await second.start()                                                         // returns with the scan held
        #expect(second.status == .idle("Catalog up to date · prices of 2026-01-02"))
        #expect(second.catalogSettled(game: "riftbound"))
        #expect(second.setIndexes["riftbound"] == nil)
        #expect(second.facets(game: "riftbound") == madeUpLists)                     // no facets scan
        #expect(FacetLists.read(paths.facets("riftbound")) == madeUpLists)
        #expect(held == ["riftbound"])
        #expect(second.setIndexInWork("riftbound"))                                  // A4: the list says "being read"
        #expect(!second.setIndexInWork("yu-gi-oh"))
        releaser.finish()
        await second.waitForSetIndexes()
        #expect(!second.setIndexInWork("riftbound"))
        #expect(second.setIndexes["riftbound"] == made)
        #expect(SetIndex.read(paths.sets("riftbound")) == made)
    }

    /// A failed scan keeps the old index in memory and the old file: a first good scan, then a failing one (B).
    @MainActor @Test func aFailedSetIndexScanKeepsTheOldIndex() async throws {
        struct Failed: Error {}
        let root = tempRoot()
        let paths = AppPaths(root: root)
        try await writeClosedStore(at: paths.catalogStore, products: [product(id: 1, number: "1")])
        let model = model(["app", "-store", root.path, "-offline", "YES"])
        model.setIndexScanHook = { _ in throw Failed() }
        await model.start()                                                          // no sets file: a scan is asked for
        await model.waitForSetIndexes()
        #expect(model.setIndexes["riftbound"] == nil)
        #expect(!FileManager.default.fileExists(atPath: paths.sets("riftbound").path))
        model.setIndexScanHook = nil
        model.requestSetIndex("riftbound")                                           // a first good scan
        await model.waitForSetIndexes()
        let good = SetIndex(sets: [1: [1]])
        #expect(model.setIndexes["riftbound"] == good)
        let file = try Data(contentsOf: paths.sets("riftbound"))
        let version = model.setIndexVersions["riftbound"]
        try await model.store.replaceProducts(of: 1, with: [product(id: 1, number: "1"), product(id: 2, number: "2")], at: .now)
        model.setIndexScanHook = { _ in throw Failed() }
        model.requestSetIndex("riftbound")                                           // then a failing one
        await model.waitForSetIndexes()
        #expect(model.setIndexes["riftbound"] == good)
        #expect(model.setIndexVersions["riftbound"] == version)
        #expect(try Data(contentsOf: paths.sets("riftbound")) == file)
        #expect(model.setIndexIsDue("riftbound"))                                    // the mark stays for the next launch
    }

    /// A newer request for a game replaces its queued one, the game on screen goes first, and a cancel drops the queue
    /// and stores nothing of the scan it stops.
    @MainActor @Test func theIndexQueueTakesTheGameOnScreenFirstAndKeepsOneRequestPerGame() async throws {
        let root = tempRoot()
        let model = model(["app", "-store", root.path, "-offline", "YES", "-game", "magic-the-gathering"])
        let (release, releaser) = AsyncStream.makeStream(of: Void.self)
        let (entered, enter) = AsyncStream.makeStream(of: String.self)
        var order: [String] = []
        model.setIndexScanHook = { game in
            order.append(game)
            enter.yield(game)
            if order.count == 1 { for await _ in release {} }
        }
        model.requestSetIndex("riftbound")                                           // runs, held
        var gate = entered.makeAsyncIterator()
        #expect(await gate.next() == "riftbound")                                    // the first scan is in its hook
        model.requestSetIndex("yu-gi-oh")
        model.requestSetIndex("cyberpunk")
        model.requestSetIndex("magic-the-gathering")                                 // the game on screen
        model.requestSetIndex("yu-gi-oh")                                            // replaces the queued one
        releaser.finish()
        await model.waitForSetIndexes()
        #expect(order == ["riftbound", "magic-the-gathering", "cyberpunk", "yu-gi-oh"])
        try await model.store.replaceProducts(of: 1, with: [product(id: 1)], at: .now)
        let before = model.setIndexes
        order = []
        let (hold, holder) = AsyncStream.makeStream(of: Void.self)
        let (held, heldIn) = AsyncStream.makeStream(of: String.self)
        model.setIndexScanHook = { game in
            order.append(game)
            heldIn.yield(game)
            for await _ in hold {}
        }
        model.requestSetIndex("riftbound")
        var heldGate = held.makeAsyncIterator()
        #expect(await heldGate.next() == "riftbound")
        model.requestSetIndex("yu-gi-oh")
        model.cancelSetIndexes()
        holder.finish()
        await model.waitForSetIndexes()
        #expect(order == ["riftbound"])
        #expect(model.setIndexes == before)
        #expect(model.setIndexes["riftbound"] != SetIndex(sets: [1: [1]]))
    }

    /// The owner's migrated store has no facets files: the lists are computed once at launch, also offline.
    @MainActor @Test func aMissingFilterFileIsMadeFromTheStoreAtLaunch() async throws {
        let root = tempRoot()
        let paths = AppPaths(root: root)
        try await writeClosedStore(at: paths.catalogStore, products: try ProductParser.products(fixture("products-89.json"), game: Games.game("riftbound")!).cards)
        let model = model(["app", "-store", root.path, "-offline", "YES"])
        #expect(model.facets(game: "riftbound") == nil)
        let before = model.filtersVersion
        await model.start()
        #expect(model.facets(game: "riftbound")?.types.contains("Gear") == true)
        #expect(FacetLists.read(paths.facets("riftbound")) == model.facets(game: "riftbound"))
        #expect(model.facets(game: "yu-gi-oh") == nil)                              // no products: no file
        #expect(model.filtersVersion > before)
        #expect(await fakeCatalog.groupCalls == 0)
    }

    /// After a rule change the sets fetched today wait for the next day; the status line says how many.
    @MainActor @Test func theStatusCountsTheSetsThatWaitForTheNextDay() async throws {
        let root = tempRoot()
        let model = model(["app", "-store", root.path])
        await model.start()
        #expect(model.status == .idle("Catalog up to date · prices of 2026-01-02"))
        try await model.store.setRulesVersion(1, game: "riftbound")
        await model.refresh(rebuild: false)                                          // same day: nothing is fetched
        #expect(await fakeCatalog.productCalls == 14)
        #expect(model.status == .idle("Catalog up to date · 14 sets are updated tomorrow · prices of 2026-01-02"))
    }

    // MARK: - The user folder

    /// `-store`: the collection is in `<root>/user`, made at launch with its settings file; no sheet; `start()` loads it.
    @MainActor @Test func aStoreRootKeepsTheCollectionInItsUserFolder() async throws {
        let root = tempRoot(), user = AppPaths.userTestRoot(root)
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        try UserFiles.write(Data(#"{"version":1,"collection":[{"productID":5,"finish":"Normal","count":2}]}"#.utf8),
                            to: user.appending(path: "riftbound.json"))
        let model = model(["app", "-store", root.path, "-offline", "YES"])
        #expect(!model.needsUserFolder); #expect(model.library.folder == user)
        #expect(FileManager.default.fileExists(atPath: user.appending(path: "settings.json").path))
        await model.start()
        #expect(model.library.rows(game: "riftbound").map(\.count) == [2])
    }

    /// A `-store` run keeps `<root>/user`: the sheet cannot move it anywhere, not even into the root.
    @MainActor @Test func aFixedFolderIsNotChanged() async throws {
        let root = tempRoot()
        let model = model(["app", "-store", root.path, "-offline", "YES"])
        await model.start()
        await #expect(throws: UserFolderError.fixed) { try await model.useICloudDrive() }
        await #expect(throws: UserFolderError.fixed) { try await model.useFolder(root.appending(path: "support")) }
        #expect(model.library.folder == AppPaths.userTestRoot(root))
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: "icloud").path))
    }

    /// Item 3: the stored folder is gone. The sheet names where it was, and the stored bookmark is kept until a choice.
    @MainActor @Test func aStoredFolderThatIsGoneIsNamedAndItsBookmarkKept() async throws {
        let root = tempRoot(), gone = root.appending(path: "icloud").appending(path: "TCG Collection")
        try FileManager.default.createDirectory(at: gone, withIntermediateDirectories: true)
        let mark = try UserFolder.bookmark(for: gone)
        try FileManager.default.removeItem(at: gone)
        let preferences = try #require(UserDefaults(suiteName: AppPaths(root: root).support.appending(path: "preferences").path))
        preferences.set(mark, forKey: AppModel.userFolderBookmarkKey)
        let model = model(["app", "-store", root.path, "-offline", "YES", "-askUserFolder", "YES"])
        #expect(model.needsUserFolder); #expect(model.library.folder == nil)
        guard case .gone(let path) = model.userFolderSetup.lost else {
            Issue.record("lost: \(String(describing: model.userFolderSetup.lost))"); return
        }
        #expect(UserFolder.isSameFolder(URL(fileURLWithPath: path), gone), "\(path)")
        await model.start()
        #expect(preferences.data(forKey: AppModel.userFolderBookmarkKey) == mark)
        #expect(!FileManager.default.fileExists(atPath: gone.path))
    }

    /// `-askUserFolder YES`: the sheet is needed; a folder outside the root is refused; "Use iCloud Drive" makes
    /// `<root>/icloud/TCG Collection` with its settings file and keeps a bookmark that the next launch resolves.
    @MainActor @Test func askingForTheFolderStaysInTheRoot() async throws {
        let root = tempRoot()
        let model = model(["app", "-store", root.path, "-offline", "YES", "-askUserFolder", "YES"])
        #expect(model.needsUserFolder); #expect(model.library.folder == nil)
        await model.start()
        let outside = tempDir()
        await #expect(throws: UserFolderError.outside(path: root.path)) { try await model.useFolder(outside) }
        #expect(model.needsUserFolder)
        #expect(!FileManager.default.fileExists(atPath: outside.appending(path: "settings.json").path))
        let preferences = try #require(UserDefaults(suiteName: model.paths.support.appending(path: "preferences").path))
        #expect(preferences.data(forKey: AppModel.userFolderBookmarkKey) == nil)

        try await model.useICloudDrive()
        let folder = root.appending(path: "icloud").appending(path: "TCG Collection")
        #expect(!model.needsUserFolder); #expect(model.library.folder == folder)
        #expect(FileManager.default.fileExists(atPath: folder.appending(path: "settings.json").path))
        model.library.setCount(1, game: "riftbound", key: .init(productID: 1, finish: "Normal"), name: "A")
        await model.library.flush()
        #expect(FileManager.default.fileExists(atPath: folder.appending(path: "riftbound.json").path))
        let bookmark = try #require(preferences.data(forKey: AppModel.userFolderBookmarkKey))
        let next = UserFolder.setup(storeRoot: root, isDebugBuild: true, askUserFolder: true, bookmark: bookmark) { nil }
        guard case .iCloud(let again) = next.choice else { Issue.record("next launch: \(next.choice)"); return }
        #expect(again.resolvingSymlinksInPath().path == folder.resolvingSymlinksInPath().path)
    }

    // MARK: CSV import (phase 2B task 7)

    /// After an import the Collection shows the first imported game, and the status line says the summary until the next
    /// status (here: the launch's offline line) replaces it; the status itself is not lost.
    @MainActor @Test func anImportSaysItsSummaryOnceInTheStatusLine() async throws {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES", "-screen", "all-cards"])
        model.importing = ImportModel(unreadable: "x", fileName: "x.csv", library: model.library, reader: model.reader)
        await model.importApplied(.init(gameID: "yu-gi-oh", games: ["yu-gi-oh"], summary: "2 new"))
        #expect(model.statusNotice == "Imported: 2 new")
        #expect(model.gameID == "yu-gi-oh" && model.screen == .collection && model.importing == nil)
        await model.start()
        #expect(model.statusNotice == nil)
        #expect(model.status == .idle("Offline · no prices yet"))
    }

    /// An import of the Riftbound fixture file into the model's empty collection, compared on the fixture catalog.
    @MainActor private func preparedImport(_ model: AppModel) async throws -> ImportModel {
        let importing = ImportModel(data: try fixture("collection-riftbound.csv"), fileName: "collection-riftbound.csv",
                                    library: model.library, reader: try await filledStore(), catalogSettled: { _ in true })
        model.importing = importing
        await importing.prepare()
        return importing
    }

    /// Final fix A2: "Imported: …" is said once the import's write ran, not when it was queued.
    @MainActor @Test(.timeLimit(.minutes(1))) func anImportIsSaidOnlyAfterItsWrite() async throws {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES"])
        await model.start()
        let importing = try await preparedImport(model)
        model.library.writeDelay = .milliseconds(400)
        let applied = try #require(importing.apply())
        let said = Task { await model.importApplied(applied) }
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.library.hasPendingWork)
        #expect(model.importing == nil && model.screen == .collection)          // the sheet closes at once
        #expect(model.statusNotice == nil)                                        // the write has not run yet
        await said.value
        #expect(!model.library.hasPendingWork)
        #expect(model.statusNotice == "Imported: 3 new")
    }

    /// Final fix A2: the write of an imported game failed (the folder is read-only between the comparison and the write):
    /// the status line says that game's problem, the one the problem line shows, and never "Imported: …".
    @MainActor @Test func anImportWhoseWriteFailedSaysTheProblemInstead() async throws {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES"])
        await model.start()
        let folder = try #require(model.library.folder)
        let importing = try await preparedImport(model)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }
        let applied = try #require(importing.apply())
        #expect(applied.games == ["riftbound"])
        await model.importApplied(applied)
        let problem = try #require(model.library.problem(game: "riftbound"))
        #expect(problem.hasPrefix("riftbound.json could not be saved"))
        #expect(model.statusNotice == problem)
        #expect(model.gameID == "riftbound" && model.screen == .collection && model.importing == nil)
    }

    // MARK: The iPhone in the background (Task 1B, A64)

    /// A64: the app goes to the background while the launch's catalog step fetches sets. The step is cancelled, and a
    /// cancel is no failure: no set marked failed, the status not a failure, nothing more asked (not the price step's
    /// archive). Back to the foreground the sync runs again and fetches only the sets not fetched before the cancel.
    @MainActor @Test(.timeLimit(.minutes(1))) func aBackgroundCancelOfACatalogStepFailsNoSet() async throws {
        let root = tempRoot()
        let network = BackfillNetwork(serveAll: true)
        await network.holdProducts(after: 2)
        let model = AppModel(options: .init(arguments: ["app", "-store", root.path, "-game", "riftbound"]),
                             catalogClient: network, archiveClient: network, fetcher: network, now: { Self.day1 })
        let launch = Task { await model.start() }
        let end = ContinuousClock.now + .seconds(10)
        while await network.productsWaitingCount == 0 {
            guard ContinuousClock.now < end else { Issue.record("no set fetch was held"); return }
            try await Task.sleep(for: .milliseconds(5))
        }
        model.sceneWentToBackground()
        await launch.value
        let before = await network.productsAnswered
        #expect(before.count == 2)
        let progress = try await model.store.progress(game: "riftbound")
        #expect(progress.failed == 0)
        #expect(progress.fetched == 2)
        if case .failed(let text) = model.status { Issue.record("a failure: \(text)") }
        #expect(await network.calls.isEmpty)                                   // no price step in the background
        await network.releaseProducts()
        model.sceneBecameActive()
        await model.waitForSync()
        let after = try await model.store.progress(game: "riftbound")
        #expect(after.failed == 0)
        #expect(after.fetched == 14)
        let answered = await network.productsAnswered
        #expect(answered.count == 14)                                          // every set answered once
        #expect(Set(answered).count == 14)
        let calls = await network.productCalls
        for group in before { #expect(calls.filter { $0 == group }.count == 1) }   // never asked again
        #expect(await network.calls == ["2026-01-02"])
        if case .failed(let text) = model.status { Issue.record("a failure: \(text)") }
    }

    /// Fix wave item 2: the background comes after the catalog and price steps ended, while the picture index step runs.
    /// The sync is done: nothing is marked cut, and the foreground runs nothing again (no second set list request). The
    /// index step's cancel stays "attempt counted, no failure".
    @MainActor @Test(.timeLimit(.minutes(1))) func aBackgroundAfterTheLastStepsRerunsNothing() async throws {
        let root = tempRoot()
        let network = BackfillNetwork(serveAll: true)
        await network.holdIndex()
        let model = AppModel(options: .init(arguments: ["app", "-store", root.path, "-game", "riftbound"]),
                             catalogClient: network, archiveClient: network, fetcher: network, now: { Self.day1 })
        let launch = Task { await model.start() }
        let end = ContinuousClock.now + .seconds(20)
        while await !network.indexWaiting {
            guard ContinuousClock.now < end else { Issue.record("no index request was held"); return }
            try await Task.sleep(for: .milliseconds(5))
        }
        let groups = await network.groupCalls, products = await network.productCalls.count
        model.sceneWentToBackground()
        await launch.value
        await model.waitForSync()
        if case .failed(let text) = model.status { Issue.record("a failure: \(text)") }
        model.sceneBecameActive()
        await model.waitForSync()
        #expect(await network.groupCalls == groups)                             // the sync is not run again
        #expect(await network.productCalls.count == products)
        #expect(await network.indexCalls == 1)                                  // the day's attempt stays counted
        if case .failed(let text) = model.status { Issue.record("a failure: \(text)") }
    }

    // MARK: The for-sale notice (phase 2C task 2, C8)

    /// Waits until `condition` holds; fails after 10 s.
    @MainActor private func until(_ condition: () -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(10)
        while !condition() {
            guard ContinuousClock.now < end else { Issue.record("timed out"); return }
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    /// C7: a sale writes the price of that moment (the price table's, for the printing's finish) and says nothing.
    @MainActor @Test(.timeLimit(.minutes(1))) func aSaleWritesThePriceOfTheMoment() async throws {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES"])
        await model.start()
        try model.prices.replace("riftbound", with: fixturePrices(), paths: model.paths)
        let key = PrintingKey(productID: 721334, finish: "Normal")
        model.library.setCount(3, game: "riftbound", key: key, name: "Dockside Lock-Up")
        model.library.setForSale(2, game: "riftbound", key: key, name: "Dockside Lock-Up")
        #expect(model.sell(2, game: "riftbound", key: key))
        #expect(model.library.sold(game: "riftbound").map(\.price) == [5.12])
        #expect(model.library.count(game: "riftbound", key: key) == 1)
        #expect(model.statusNotice == nil)
    }

    /// Fix round 1: a sale the library refuses (the copies for sale changed while the dialog was open: here 1 left of the
    /// 2 it offered) sells nothing, and the status line says so.
    @MainActor @Test(.timeLimit(.minutes(1))) func aRefusedSaleIsSaid() async throws {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES"])
        await model.start()
        let key = PrintingKey(productID: 721334, finish: "Normal")
        model.library.setCount(2, game: "riftbound", key: key, name: "Dockside Lock-Up")
        model.library.setForSale(1, game: "riftbound", key: key, name: "Dockside Lock-Up")
        let version = model.library.version
        #expect(!model.sell(2, game: "riftbound", key: key))
        #expect(model.statusNotice == "Nothing was sold: the copies for sale changed.")
        #expect(model.library.version == version && model.library.sold(game: "riftbound").isEmpty)
        #expect(model.library.forSaleCount(game: "riftbound", key: key) == 1)
    }

    /// Final fix A2: a sale refused because the game cannot change (here its file is refused now: a newer version came
    /// from another device) says why, with the card page's sentence, not "the copies for sale changed".
    @MainActor @Test(.timeLimit(.minutes(1))) func aSaleTheGameCannotTakeSaysWhy() async throws {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES"])
        await model.start()
        let folder = try #require(model.library.folder), key = PrintingKey(productID: 721334, finish: "Normal")
        model.library.setCount(2, game: "riftbound", key: key, name: "Dockside Lock-Up")
        model.library.setForSale(2, game: "riftbound", key: key, name: "Dockside Lock-Up")
        await model.library.flush()
        let file = folder.appending(path: "riftbound.json")
        try UserFiles.write(Data(#"{"version":2,"collection":[]}"#.utf8), to: file)
        await model.library.fileChanged(file)?.value
        #expect(!model.library.canChange(game: "riftbound"))
        #expect(!model.sell(1, game: "riftbound", key: key))
        #expect(model.statusNotice == "The counts cannot change: riftbound.json was written by a newer version of the app.")
        #expect(try Data(contentsOf: file) == Data(#"{"version":2,"collection":[]}"#.utf8))
    }

    /// Final fix A3: a sale whose write is refused at write time (a newer file came between the read and the write, and
    /// the change is dropped) is said once: "The sale was not saved: <the game's problem>".
    @MainActor @Test(.timeLimit(.minutes(1))) func aSaleDroppedAtItsWriteIsSaid() async throws {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES"])
        await model.start()
        model.noticeDuration = .milliseconds(300)
        let folder = try #require(model.library.folder), key = PrintingKey(productID: 721334, finish: "Normal")
        model.library.setCount(2, game: "riftbound", key: key, name: "Dockside Lock-Up")
        model.library.setForSale(2, game: "riftbound", key: key, name: "Dockside Lock-Up")
        await model.library.flush()
        let newer = Data(#"{"version":2,"collection":[]}"#.utf8), file = folder.appending(path: "riftbound.json")
        #expect(model.sell(1, game: "riftbound", key: key))                     // its write is queued
        try newer.write(to: file)                                                // before the write runs
        await model.library.flush()
        try await until { model.statusNotice != nil }
        #expect(model.statusNotice == "The sale was not saved: riftbound.json was written by a newer version of the app.")
        #expect(try Data(contentsOf: file) == newer)
        #expect(model.library.sold(game: "riftbound").isEmpty)
        // Said once: its own time ends it, and nothing says it again.
        try await until { model.statusNotice == nil }
        try await Task.sleep(for: .milliseconds(200))
        #expect(model.statusNotice == nil)
    }

    /// Final fix A3: a change that is not a sale and is dropped at its write keeps today's behaviour: the problem line
    /// says why, the status line says nothing.
    @MainActor @Test(.timeLimit(.minutes(1))) func anotherChangeDroppedAtItsWriteIsNotSaidAsASale() async throws {
        // The game's file is read at launch (task 5 fix round 1: a write that would create the file is said as not saved
        // when a file appears; this test is about a write that replaces a read file).
        let root = tempRoot()
        try writeUserFile(root, "riftbound", #"{"version":1,"collection":[]}"#)
        let model = model(["app", "-store", root.path, "-offline", "YES"])
        await model.start()
        let folder = try #require(model.library.folder), key = PrintingKey(productID: 721334, finish: "Normal")
        model.library.setCount(2, game: "riftbound", key: key, name: "Dockside Lock-Up")
        try Data(#"{"version":2,"collection":[]}"#.utf8).write(to: folder.appending(path: "riftbound.json"))
        await model.library.flush()
        #expect(model.library.problem(game: "riftbound") == "riftbound.json was written by a newer version of the app.")
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.statusNotice == nil)
    }

    /// A for-sale count that follows an owned count down is said once in the status line, as an import's summary is;
    /// the library's notice is cleared.
    @MainActor @Test(.timeLimit(.minutes(1))) func aSaleNoticeIsSaidInTheStatusLine() async throws {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES"])
        await model.start()
        let key = PrintingKey(productID: 1, finish: "Normal")
        model.library.setCount(3, game: "riftbound", key: key, name: "A")
        model.library.setForSale(3, game: "riftbound", key: key, name: "A")
        #expect(model.statusNotice == nil)
        model.library.setCount(1, game: "riftbound", key: key, name: "")
        try await until { model.statusNotice != nil }
        #expect(model.statusNotice == "2 copies are no longer for sale.")
        #expect(model.library.saleNotice == nil)
        #expect(model.status == .idle("Offline · no prices yet"))
    }

    /// An import that takes copies off sale says both in its one line once its writes ran; while its sheet is open the
    /// for-sale notice waits for it.
    @MainActor @Test(.timeLimit(.minutes(1))) func anImportThatTakesCopiesOffSaleSaysBoth() async throws {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES"])
        await model.start()
        let key = PrintingKey(productID: 1, finish: "Normal")
        model.library.setCount(2, game: "riftbound", key: key, name: "A")
        model.library.setForSale(2, game: "riftbound", key: key, name: "A")
        model.importing = ImportModel(unreadable: "x", fileName: "x.csv", library: model.library, reader: model.reader)
        model.library.replace(game: "riftbound", rows: [])                     // the sheet's Import
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.statusNotice == nil); #expect(model.library.saleNotice == "2 copies are no longer for sale.")
        await model.importApplied(.init(gameID: "riftbound", games: ["riftbound"], summary: "1 not in the file (removed)"))
        #expect(model.statusNotice == "Imported: 1 not in the file (removed). 2 copies are no longer for sale.")
        #expect(model.library.saleNotice == nil)
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.statusNotice == "Imported: 1 not in the file (removed). 2 copies are no longer for sale.")
    }

    /// The problem sentence of an import whose write failed stays in the status line: the for-sale notice does not hide
    /// it, it waits behind it.
    @MainActor @Test(.timeLimit(.minutes(1))) func aSaleNoticeDoesNotHideAProblem() async throws {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES"])
        await model.start()
        let folder = try #require(model.library.folder), key = PrintingKey(productID: 1, finish: "Normal")
        model.library.setCount(2, game: "riftbound", key: key, name: "A")
        model.library.setForSale(2, game: "riftbound", key: key, name: "A")
        await model.library.flush()
        model.importing = ImportModel(unreadable: "x", fileName: "x.csv", library: model.library, reader: model.reader)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }
        model.library.replace(game: "riftbound", rows: [])
        await model.importApplied(.init(gameID: "riftbound", games: ["riftbound"], summary: "1 not in the file (removed)"))
        let problem = try #require(model.library.problem(game: "riftbound"))
        #expect(model.statusNotice == problem)
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.statusNotice == problem)
        #expect(model.library.saleNotice == "2 copies are no longer for sale.")
    }

    /// Fix round 1: a for-sale notice that waited behind a problem sentence is said once that sentence is gone (here: its
    /// time is up), then the library's notice is cleared.
    @MainActor @Test(.timeLimit(.minutes(1))) func aSaleNoticeIsSaidOnceTheProblemIsGone() async throws {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES"])
        await model.start()
        model.noticeDuration = .milliseconds(300)
        let folder = try #require(model.library.folder), key = PrintingKey(productID: 1, finish: "Normal")
        model.library.setCount(2, game: "riftbound", key: key, name: "A")
        model.library.setForSale(2, game: "riftbound", key: key, name: "A")
        await model.library.flush()
        model.importing = ImportModel(unreadable: "x", fileName: "x.csv", library: model.library, reader: model.reader)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }
        model.library.replace(game: "riftbound", rows: [])
        await model.importApplied(.init(gameID: "riftbound", games: ["riftbound"], summary: "1 not in the file (removed)"))
        let problem = try #require(model.library.problem(game: "riftbound"))
        #expect(model.statusNotice == problem)
        try await until { model.statusNotice == "2 copies are no longer for sale." }
        #expect(model.library.saleNotice == nil)
        try await until { model.statusNotice == nil }                            // said once: its own time ends it
    }

    /// Fix round 1, item 5: while a file is still being read, and while an import is open, a second import (the panel, or
    /// a file) is ignored. The gate holds the first read, so it is in progress for sure.
    @MainActor @Test(.timeLimit(.minutes(1))) func aSecondImportIsIgnoredWhileOneIsReadOrOpen() async throws {
        let launched = model(["app", "-store", tempRoot().path, "-offline", "YES"])
        let gate = ReadGate()
        launched.beforeImportRead = { await gate.pass($0) }
        let first = Task { await launched.importCSV(from: fixtureURL("collection-riftbound.csv")) }
        try await gate.waitUntilHolding()
        #expect(launched.readsImport)
        await launched.importCSV(from: fixtureURL("collection-mixed.csv"))      // ignored: a read is in progress
        launched.chooseCSVFile()
        #expect(launched.importing == nil && !launched.choosesCSVFile)
        gate.open()
        await first.value
        #expect(launched.importing?.fileName == "collection-riftbound.csv" && !launched.readsImport)
        await launched.importCSV(from: fixtureURL("collection-mixed.csv"))      // ignored: an import is open
        launched.chooseCSVFile()
        #expect(launched.importing?.fileName == "collection-riftbound.csv" && !launched.choosesCSVFile)
    }

    /// Final fix B7: the Yu-Gi-Oh! index's identity is part of a deck join's key: when the index is replaced (it arrives on
    /// a first launch), the deck page's and the sidebar's kinds are read again at once. Other list joins keep their key.
    @MainActor @Test func aNewYGOIndexChangesTheDeckJoinsKey() {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES"])
        let before = DeckJoin.deckKey(game: "yu-gi-oh", model: model)
        let list = CatalogJoin<[CollectionEntry]>.key(game: "yu-gi-oh", model: model)
        let version = model.ygoIndexVersion
        model.ygoIndex = nil
        #expect(model.ygoIndexVersion == version + 1)
        #expect(DeckJoin.deckKey(game: "yu-gi-oh", model: model) != before)
        #expect(CatalogJoin<[CollectionEntry]>.key(game: "yu-gi-oh", model: model) == list)
    }

    /// Final fix B5: Cmd+I (and a picked file) does nothing while another sheet of the window is open (New Deck, Rename,
    /// the paste sheet, the folder sheet), so an import is never left pending behind it; once the sheet closes it works.
    @MainActor @Test func anImportWaitsForNoOtherSheet() async throws {
        let launched = model(["app", "-store", tempRoot().path, "-offline", "YES"])
        await launched.start()
        let file = fixtureURL("collection-riftbound.csv")
        func tryImport() async {
            launched.chooseCSVFile()
            await launched.importCSV(from: file)
        }
        launched.showsNewDeck = true
        await tryImport()
        #expect(launched.importing == nil && !launched.choosesCSVFile)
        launched.showsNewDeck = false
        launched.renamingDeck = true
        #expect(launched.showsSheet)
        await tryImport()
        #expect(launched.importing == nil && !launched.choosesCSVFile)
        launched.renamingDeck = false
        launched.pasteDeck(into: nil)
        #expect(launched.pasting != nil)
        await tryImport()
        #expect(launched.importing == nil && !launched.choosesCSVFile)
        launched.pasting = nil
        launched.showsFolderSheet = true
        await tryImport()
        #expect(launched.importing == nil && !launched.choosesCSVFile)
        launched.showsFolderSheet = false
        launched.chooseCSVFile()
        #expect(launched.choosesCSVFile)
        launched.choosesCSVFile = false
        await launched.importCSV(from: file)
        #expect(launched.importing?.fileName == "collection-riftbound.csv")
    }

    /// `-importCSV <path>` with `-store`: the launch opens the import of that file (DEBUG; the unit tests are Debug).
    @MainActor @Test func theImportFlagOpensTheImportAtLaunch() async throws {
        let file = fixtureURL("collection-riftbound.csv")
        let launched = model(["app", "-store", tempRoot().path, "-offline", "YES", "-importCSV", file.path])
        await launched.start()
        #expect(launched.importing?.fileName == "collection-riftbound.csv")
        let missing = model(["app", "-store", tempRoot().path, "-offline", "YES", "-importCSV", "/nonexistent/c.csv"])
        await missing.start()
        await missing.importing?.prepare()
        guard case .failed(let text)? = missing.importing?.state else { Issue.record("no failed import"); return }
        #expect(text.hasPrefix("This file could not be read ("))
    }

    // MARK: The deck page's view (phase 6A feedback 1, A58)

    #if os(macOS)
    /// A page opens after a game switch as before it. The switch makes a new stack in the same place; a page declared under
    /// the list's inspector was unknown to that stack, which then showed SwiftUI's empty page (seen 2026-12-23).
    @MainActor @Test func aPageOpensAfterAGameSwitch() async throws {
        let model = model(["app", "-store", tempRoot().path, "-game", "riftbound", "-screen", "all-cards"])
        await model.start()
        let hosting = NSHostingController(rootView: RootView().environment(model))
        hosting.sceneBridgingOptions = .all                      // the page's title is the window's
        let window = NSWindow(contentViewController: hosting)
        window.setFrame(CGRect(x: -3000, y: -3000, width: 900, height: 450), display: true)
        window.orderBack(nil)
        defer { window.close() }
        func title(_ expected: String) async -> String {
            for _ in 0..<50 where window.title != expected { try? await Task.sleep(for: .milliseconds(100)) }
            return window.title
        }
        let dockside = CardTarget(gameID: "riftbound", cardKey: "dockside lock up", startProductID: nil)
        #expect(await title("Riftbound") == "Riftbound")
        model.pendingCard = dockside
        #expect(await title("Dockside Lock-Up") == "Dockside Lock-Up", "no page before the switch")

        model.gameID = "cyberpunk"
        #expect(await title("Cyberpunk TCG") == "Cyberpunk TCG")
        model.gameID = "riftbound"
        #expect(await title("Riftbound") == "Riftbound")
        model.pendingCard = dockside
        #expect(await title("Dockside Lock-Up") == "Dockside Lock-Up", "no page after the switch")
    }
    #endif

    // MARK: The iPhone's card sheet

    private var docksideSelection: CardSelection {
        CardSelection(id: "dockside", product: product(id: 721334, name: "Dockside Lock-Up"), cardKey: "dockside lock up",
                      name: "Dockside Lock-Up", finish: "Normal", offersPrintings: false)
    }

    /// iOS shows one sheet at a time: a second one waits behind the first, whose `onDismiss` then never runs. So what opens
    /// one waits until the card sheet is off the screen.
    @MainActor @Test func anActionWaitsForTheCardSheetToClose() {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES"])
        var ran: [String] = []
        model.showCard(docksideSelection)
        model.cardSheetOnScreen = true
        model.afterCardSheet { ran.append("first") }
        #expect(model.cardSheet == nil, "it does not close")
        #expect(ran == [])
        // Still moving away.
        model.afterCardSheet { ran.append("second") }
        #expect(ran == [])
        model.cardSheetClosed()
        #expect(ran == ["first", "second"])
        model.cardSheetClosed()
        #expect(ran == ["first", "second"], "it ran again")
    }

    @MainActor @Test func anActionWithNoCardSheetRunsAtOnce() {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES"])
        var ran = false
        model.afterCardSheet { ran = true }
        #expect(ran)
    }

    /// Another card is the person's last word: what waited for the sheet to go is dropped with the going. Not a finished PDF:
    /// it is offered when the next card sheet closes.
    @MainActor @Test func anotherCardDropsWhatWaitedButNoPDF() {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES"])
        var ran: [String] = []
        model.showCard(docksideSelection)
        model.cardSheetOnScreen = true
        model.afterCardSheet { ran.append("gear") }
        model.afterCardSheet(.made) { ran.append("pdf") }
        model.showCard(docksideSelection)
        #expect(model.cardSheet == docksideSelection)
        #expect(ran == [])
        // The first sheet has gone, the next one is on its way.
        model.cardSheetClosed()
        #expect(ran == [])
        model.cardSheetOnScreen = true
        model.cardSheet = nil
        model.cardSheetClosed()
        #expect(ran == ["pdf"])
    }

    /// It was asked for on another screen or in another game: it would open over the wrong one.
    @MainActor @Test func whatWaitsIsDroppedWithItsScreen() {
        let model = model(["app", "-store", tempRoot().path, "-game", "riftbound", "-screen", "collection", "-offline", "YES"])
        var ran: [String] = []
        func ask(_ name: String) {
            model.showCard(docksideSelection)
            model.cardSheetOnScreen = true
            model.afterCardSheet { ran.append(name) }
        }
        ask("screen")
        model.screen = .wanted
        model.cardSheetClosed()
        ask("game")
        model.gameID = "cyberpunk"
        model.cardSheetClosed()
        #expect(ran == [])
        ask("here")
        model.cardSheetClosed()
        #expect(ran == ["here"])
    }

    @MainActor @Test func aSecondCardPageReplacesTheFirst() {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES"])
        var ran: [String] = []
        model.showCard(docksideSelection)
        model.cardSheetOnScreen = true
        model.afterCardSheet(.page) { ran.append("page 1") }
        model.afterCardSheet(.page) { ran.append("page 2") }
        model.cardSheetClosed()
        #expect(ran == ["page 2"])
    }

    /// The sheet's content says it too (`onDisappear`), for the time its `onDismiss` never comes; the second call finds
    /// nothing to do, also when another card sheet is open by then.
    @MainActor @Test func theCardSheetClosesOnce() {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES"])
        var ran = 0
        model.showCard(docksideSelection)
        model.cardSheetOnScreen = true
        model.afterCardSheet { ran += 1 }
        model.cardSheetClosed()
        model.cardSheetClosed()
        #expect(ran == 1)
        #expect(!model.cardSheetOnScreen)
    }

    /// An import that ends while a card sheet is open: its sheet waits for that one, in all three ways it can come.
    @MainActor @Test func anImportWaitsForTheCardSheet() async throws {
        let root = tempRoot()
        let model = model(["app", "-store", root.path, "-game", "riftbound", "-offline", "YES"])
        await model.library.load()
        let file = root.appending(path: "a.csv")
        try fixture("collection-riftbound.csv").write(to: file)
        struct NoFile: Error {}
        for name in ["a file", "an unreadable file", "no file"] {
            model.showCard(docksideSelection)
            model.cardSheetOnScreen = true
            switch name {
            case "a file": await model.importCSV(from: file)
            case "no file": model.importFailed(NoFile())
            default: await model.importCSV(from: root.appending(path: "none.csv"))
            }
            #expect(model.importing == nil, "\(name): under the card sheet")
            #expect(model.cardSheet == nil)
            model.cardSheetClosed()
            #expect(model.importing != nil, "\(name): no import sheet")
            model.importing = nil
        }
    }

    @MainActor @Test func aGameSwitchClosesTheCardSheet() {
        let model = model(["app", "-store", tempRoot().path, "-game", "riftbound", "-offline", "YES"])
        model.showCard(docksideSelection)
        model.gameID = "riftbound"
        #expect(model.cardSheet != nil, "the same game")
        model.gameID = "cyberpunk"
        #expect(model.cardSheet == nil)
        model.showCard(docksideSelection)
        model.screen = .wanted
        #expect(model.cardSheet == nil, "another screen")
    }

    @MainActor @Test func theModelsOwnSheetsWaitForTheCardSheet() async {
        let model = model(["app", "-store", tempRoot().path, "-game", "riftbound", "-offline", "YES"])
        await model.library.load()
        func waits(_ name: String, _ open: () -> Void, isOpen: () -> Bool, close: () -> Void) {
            model.showCard(docksideSelection)
            model.cardSheetOnScreen = true
            #expect(!model.showsSheet, "\(name): the list under the card sheet is in use")
            open()
            #expect(!isOpen() && model.cardSheet == nil, "\(name) opened under the card sheet")
            model.cardSheetClosed()
            #expect(isOpen(), "\(name) did not open")
            close()
        }
        waits("The profile", model.openProfile, isOpen: { model.showsProfile }) { model.showsProfile = false }
        waits("New Deck", { model.openNewDeck(game: "riftbound") }, isOpen: { model.showsNewDeck }) { model.showsNewDeck = false }
        waits("Paste", { model.pasteDeck(into: nil) }, isOpen: { model.pasting != nil }) { model.pasting = nil }
        waits("Import CSV", model.chooseCSVFile, isOpen: { model.choosesCSVFile }) { model.choosesCSVFile = false }
        waits("The folder", model.askForFolder, isOpen: { model.showsFolderSheet }) { model.showsFolderSheet = false }
    }

    // MARK: Events

    @MainActor private func eventsModel(_ root: URL, profile: String = "{}") async throws -> AppModel {
        try writeUserFile(root, "riftbound", #"{"version":1,"collection":[],"events":[{"id":"e1","name":"Nexus Night","date":"2026-12-28T17:00:00Z","notes":"Old","rounds":[]}],"profile":"# + profile + "}")
        let model = model(["app", "-store", root.path, "-game", "riftbound", "-offline", "YES"])
        await model.library.load()
        return model
    }

    /// The question of an event is a sheet of the window: it waits for the card sheet, and nothing else opens under it.
    @MainActor @Test func anEventsSheetIsASheet() async throws {
        let model = try await eventsModel(tempRoot())
        model.showCard(docksideSelection)
        model.cardSheetOnScreen = true
        model.newEvent()
        #expect(model.eventSheet == nil && model.cardSheet == nil)
        model.cardSheetClosed()
        #expect(model.eventSheet != nil && model.showsSheet)
        model.openProfile()
        #expect(!model.showsProfile)
        model.eventSheet = nil
        #expect(!model.showsSheet)
    }

    /// "Edit profile" is every game's, whatever its roles; not while the file cannot be written.
    @MainActor @Test func editProfileIsASheetOfEveryGame() async throws {
        let root = tempRoot(), model = try await eventsModel(root, profile: #"{"player":false,"collector":false}"#)
        for game in ["riftbound", "yu-gi-oh"] {
            model.gameID = game
            model.openEventSheet(.editMe(game: game))
            #expect(model.eventSheet != nil && model.showsSheet, "\(game)")
            // A role that goes meanwhile takes nothing he typed.
            model.profilesChanged()
            #expect(model.eventSheet != nil, "\(game)")
            model.eventSheet = nil
        }
        let file = AppPaths.userTestRoot(root).appending(path: "riftbound.json")
        try Data(#"{"version":99}"#.utf8).write(to: file)
        await model.library.fileChanged(file)?.value
        model.gameID = "riftbound"
        model.openEventSheet(.editMe(game: "riftbound"))
        #expect(model.eventSheet == nil)
    }

    /// The Mac's profile is every game's screen, with any roles, and stays through a game switch.
    @MainActor @Test func theProfileStaysThroughAGameSwitch() async throws {
        let root = tempRoot(), model = try await eventsModel(root, profile: #"{"player":false,"collector":false}"#)
        model.screen = .profile
        model.profilesChanged()
        for game in ["yu-gi-oh", "cyberpunk", "magic-the-gathering", "riftbound"] {
            model.gameID = game
            #expect(model.screen == .profile, "\(game)")
        }
        #expect(model.defaults.string(forKey: "screen") == "profile")
        // One of its decks: its page has no way back to an event.
        try writeUserFile(root, "riftbound", Self.riftboundDeck(profile: "{}"))
        await model.library.load()
        model.openEventDeck("rb1")
        #expect(model.deckFromEvent == "rb1")
        model.screen = .profile
        model.openProfileDeck("rb1")
        #expect(model.screen == .deck("rb1") && model.deckFromEvent == nil)
    }

    @MainActor @Test func anEventsSheetClosesWithTheRoleOrTheGame() async throws {
        for (profile, name) in [(#"{"player":false}"#, "the role"), (#"{"followed":false}"#, "the game")] {
            let root = tempRoot(), model = try await eventsModel(root)
            model.profilesChanged()
            model.newEvent()
            #expect(model.eventSheet != nil)
            let file = AppPaths.userTestRoot(root).appending(path: "riftbound.json")
            let written = Data((#"{"version":1,"collection":[],"profile":"# + profile + "}").utf8)
            try written.write(to: file)
            await model.library.fileChanged(file)?.value
            model.profilesChanged()
            #expect(model.eventSheet == nil, "\(name)")
            #expect(!model.eventsWritable(game: "riftbound"), "\(name)")
            var draft = EventDraft()
            (draft.name, draft.date) = ("Late", Self.day1)
            #expect(!model.addEvent(draft, game: "riftbound"), "\(name)")
            model.newEvent()
            #expect(model.eventSheet == nil, "\(name): opened again")
            await model.library.flush()
            #expect(try Data(contentsOf: file) == written, "\(name)")
        }
    }

    /// A sheet goes with its window, else nothing could be opened over a sheet nobody sees.
    @MainActor @Test func anEventsSheetBelongsToTheWindowWithTheKeys() async throws {
        let model = try await eventsModel(tempRoot()), first = UUID(), second = UUID()
        model.newEvent()
        #expect(model.showsEventSheet(in: nil) && model.showsEventSheet(in: first), "nobody has the keys")
        model.eventSheet = nil
        model.windowTookKeys(first)
        model.newEvent()
        model.windowTookKeys(second)
        #expect(model.showsEventSheet(in: first) && !model.showsEventSheet(in: second))
        model.windowClosed(second)
        #expect(model.eventSheet != nil)
        model.windowClosed(first)
        #expect(model.eventSheet == nil && !model.showsSheet)
    }

    /// What is typed in one window's sheet stays when another window asks for one.
    @MainActor @Test func aSecondEventsSheetDoesNotReplaceTheOpenOne() async throws {
        let model = try await eventsModel(tempRoot()), first = UUID(), second = UUID()
        model.windowTookKeys(first)
        model.openEventSheet(.round(event: "e1", round: nil, game: "riftbound"))
        model.windowTookKeys(second)
        for sheet in [EventSheet.form(.init(), event: nil, game: "riftbound"), .place(event: "e1", game: "riftbound")] {
            let asked = model.eventWindowAsked
            model.openEventSheet(sheet)
            guard case .round("e1", nil, _)? = model.eventSheet else { Issue.record("the round's sheet is gone"); return }
            #expect(model.eventWindow == first)
            #expect(model.eventWindowAsked == asked + 1, "its window stays behind")
        }
        // The form's own way on is no second sheet.
        model.eventSheet = nil
        model.windowTookKeys(first)
        model.newEvent()
        model.windowTookKeys(second)
        var typed = EventDraft()
        typed.store = "Demo Cards"
        model.openExistingEvent("e1", typed: typed, over: .init(), from: .init(), game: "riftbound")
        guard case .form(_, "e1", _, _)? = model.eventSheet else { Issue.record("no form of the event"); return }
        #expect(model.eventWindow == first)
        #expect(model.pendingEvent == PendingEvent(id: "e1", window: first))
    }

    /// Opened again at once, a sheet is a new one: the last one's form is closed and does nothing more.
    @MainActor @Test func everyOpenedEventSheetHasAnIdOfItsOwn() async throws {
        let model = try await eventsModel(tempRoot())
        var ids: [Int] = []
        for sheet in [EventSheet.form(.init(), event: nil, game: "riftbound"), .form(.init(), event: nil, game: "riftbound"),
                      .round(event: "e1", round: nil, game: "riftbound"), .round(event: "e1", round: nil, game: "riftbound")] {
            model.eventSheet = nil
            #expect(model.shownEventSheet == nil)
            model.openEventSheet(sheet)
            let shown = try #require(model.shownEventSheet)
            #expect(model.shownEventSheet?.id == shown.id, "another id though the same sheet is open")
            ids.append(shown.id)
        }
        // A link's form gives way to the event's.
        var typed = EventDraft()
        typed.store = "Demo Cards"
        model.openExistingEvent("e1", typed: typed, over: .init(), from: .init(), game: "riftbound")
        ids.append(try #require(model.shownEventSheet).id)
        #expect(Set(ids).count == 5, "\(ids)")
    }

    /// A page asked for without a sheet opens where it was asked for, not where a sheet once was.
    @MainActor @Test func anEventsPageOpensInTheWindowThatAsks() async throws {
        let model = try await eventsModel(tempRoot()), first = UUID(), second = UUID()
        model.windowTookKeys(first)
        model.newEvent()
        model.eventSheet = nil
        model.openEvent("e1", in: second)
        #expect(model.pendingEvent?.opens(in: second) == true && model.pendingEvent?.opens(in: first) == false)
        model.windowClosed(first)
        #expect(model.pendingEvent != nil)
        model.windowClosed(second)
        #expect(model.pendingEvent == nil)
        // The iPhone has no windows.
        model.openEvent("e1", in: nil)
        #expect(model.pendingEvent?.opens(in: nil) == true)
    }

    @MainActor @Test func aGameSwitchLeavesTheEvents() async throws {
        let model = try await eventsModel(tempRoot())
        model.openEvent("e1", in: nil)
        #expect(model.screen == .events && model.pendingEvent?.id == "e1" && model.showsRoot(.events))
        model.gameID = "yu-gi-oh"
        #expect(model.screen == .collection && model.pendingEvent == nil)
        model.openEvent("e1", in: nil)
        #expect(model.screen == .collection, "Yu-Gi-Oh! has no events")
    }

    /// By hand a new event starts at the next full hour of today; with a link the date is the page's.
    @MainActor @Test func aNewEventStartsAtTheNextFullHour() async throws {
        let model = try await eventsModel(tempRoot())
        model.newEvent()
        guard case .form(let draft, nil, "riftbound", _)? = model.eventSheet else { Issue.record("no form"); return }
        let date = try #require(draft.date), zone = model.library.timeZone
        #expect(EventRules.day(date, in: zone) == EventRules.day(Self.day1, in: zone))
        #expect(Int(date.timeIntervalSince1970) % 900 == 0)

        model.eventSheet = nil
        var pasted = EventDraft()
        pasted.link = "https://playriftbound.com/en-US/events/1"
        model.newEvent(pasted)
        guard case .form(let kept, nil, _, _)? = model.eventSheet else { Issue.record("no form"); return }
        #expect(kept.link == pasted.link && kept.date == nil)
    }

    /// The deck's copy is of the moment of "Add event", and the link's text goes from the list only then.
    @MainActor @Test func addingAnEventCopiesTheDeckOfThatMoment() async throws {
        let root = tempRoot()
        try writeUserFile(root, "riftbound", Self.riftboundDeck(profile: "{}"))
        let model = model(["app", "-store", root.path, "-game", "riftbound", "-offline", "YES"])
        await model.library.load()
        model.eventLink = "a link"
        var draft = EventDraft()
        (draft.name, draft.date, draft.link, draft.deck) = ("Nexus Night", Self.day1, "a link", .deck("rb1"))
        model.newEvent(draft)
        model.library.changeDeck(game: "riftbound", id: "rb1") { var deck = $0; deck.name = "Gale"; return deck }
        #expect(model.eventLink == "a link")
        #expect(model.addEvent(draft, game: "riftbound"))
        let event = try #require(model.library.events(game: "riftbound").first)
        #expect(event.deck?.name == "Gale" && event.deck?.cards.count == 1)
        #expect(model.eventLink.isEmpty && model.pendingEvent?.id == event.id)

        // The link was corrected in the form: the list's field is done with too. One that never was in the form stays.
        model.eventLink = "a lnk"
        var opened = EventDraft()
        opened.link = "a lnk"
        #expect(model.addEvent(draft, from: opened, game: "riftbound") && model.eventLink.isEmpty)
        model.eventLink = "another"
        #expect(model.addEvent(draft, from: opened, game: "riftbound") && model.eventLink == "another")
    }

    /// The form's deck was deleted before "Save": the played event keeps its copy.
    @MainActor @Test func savingADeletedDeckKeepsTheCopy() async throws {
        let model = try await eventsModel(tempRoot()), library = model.library
        let played = library.addDeck(game: "riftbound", name: "Wind", format: "standard", cards: []) ?? ""
        let other = library.addDeck(game: "riftbound", name: "Cheap", format: "standard", cards: []) ?? ""
        model.setEventDeck(played, of: "e1", game: "riftbound")
        model.setPlace(PlaceDraft(place: 1, players: nil), of: "e1", game: "riftbound")
        let opened = EventDraft(try #require(library.event(game: "riftbound", id: "e1")))
        var draft = opened
        (draft.deck, draft.fee) = (.deck(other), "€7")
        library.removeDeck(game: "riftbound", id: other)
        #expect(model.saveEvent(draft, from: opened, id: "e1", game: "riftbound"))
        let event = library.event(game: "riftbound", id: "e1")
        #expect(event?.deck?.id == played && event?.fee == "€7")
    }

    /// A write that is refused takes the notes out of memory: the text is still on the device, and is saved later.
    @MainActor @Test func notesOutliveARefusedWrite() async throws {
        let root = tempRoot(), model = try await eventsModel(root)
        let file = AppPaths.userTestRoot(root).appending(path: "riftbound.json"), good = try Data(contentsOf: file)
        model.typed("Old and new", notesOf: "e1", game: "riftbound")
        try Data(#"{"version":99}"#.utf8).write(to: file)
        await model.saveNotes(of: "e1", game: "riftbound")?.value
        #expect(!model.library.canChange(game: "riftbound"))
        #expect(model.eventDrafts[notes: "e1"]?.text == "Old and new")
        try good.write(to: file)
        await model.library.fileChanged(file)?.value
        #expect(model.library.event(game: "riftbound", id: "e1")?.notes == "Old")
        #expect(model.shownNotes(of: "e1", game: "riftbound") == "Old and new")
        await model.saveNotes(of: "e1", game: "riftbound")?.value
        #expect(model.library.event(game: "riftbound", id: "e1")?.notes == "Old and new")
        #expect(model.eventDrafts[notes: "e1"] == nil)
    }

    /// Saved again, or typed on, before the file has them: no text is doubled.
    @MainActor @Test func notesAreNotDoubledWhileTheyAreWritten() async throws {
        let model = try await eventsModel(tempRoot())
        func notes() -> String? { model.library.event(game: "riftbound", id: "e1")?.notes }
        func theirs(_ text: String) {
            model.library.changeEvent(game: "riftbound", id: "e1") { var event = $0; event.notes = text; return event }
        }
        model.typed("Mine", notesOf: "e1", game: "riftbound")
        theirs("Theirs")
        model.saveNotes(of: "e1", game: "riftbound")
        model.saveNotes(of: "e1", game: "riftbound")
        #expect(notes() == "Theirs\n\nMine" && model.eventDrafts[notes: "e1"] != nil)
        #expect(model.unsavedNotes(of: "e1", game: "riftbound") == nil)
        model.typed("Theirs\n\nMine too", notesOf: "e1", game: "riftbound")
        await model.saveNotes(of: "e1", game: "riftbound")?.value
        #expect(notes() == "Theirs\n\nMine too" && model.eventDrafts[notes: "e1"] == nil)
    }

    /// Typed back to where it began, or cleared, after another device wrote, then typed on: that device's notes stay.
    @MainActor @Test(arguments: ["Old", ""]) func notesTypedOverAReloadKeepIt(_ between: String) async throws {
        let model = try await eventsModel(tempRoot())
        model.typed("OldX", notesOf: "e1", game: "riftbound")
        model.library.changeEvent(game: "riftbound", id: "e1") { var event = $0; event.notes = "Theirs"; return event }
        model.typed(between, notesOf: "e1", game: "riftbound")
        model.typed("Old more", notesOf: "e1", game: "riftbound")
        await model.saveNotes(of: "e1", game: "riftbound")?.value
        #expect(model.library.event(game: "riftbound", id: "e1")?.notes == "Theirs\n\nOld more")
        #expect(model.eventDrafts[notes: "e1"] == nil)
    }

    /// The field took the other device's notes: what is typed on them now is no second text.
    @MainActor @Test func notesTypedOnTheOnesOfAReloadAreNotDoubled() async throws {
        let model = try await eventsModel(tempRoot())
        model.typed("OldX", notesOf: "e1", game: "riftbound")
        model.library.changeEvent(game: "riftbound", id: "e1") { var event = $0; event.notes = "Theirs"; return event }
        #expect(model.takeNotes(of: "e1", game: "riftbound") == "Theirs\n\nOldX" && model.eventDrafts[notes: "e1"] != nil)
        model.typed("Old", notesOf: "e1", game: "riftbound")
        #expect(model.takeNotes(of: "e1", game: "riftbound") == "Theirs")
        model.typed("Theirs too", notesOf: "e1", game: "riftbound")
        model.saveNotes(of: "e1", game: "riftbound")
        #expect(model.library.event(game: "riftbound", id: "e1")?.notes == "Theirs too")
    }

    /// The message names another change than the notes being typed: its "Undo" takes neither back, and saves the notes.
    @MainActor @Test func theMessagesUndoOnlySavesTypedNotes() async throws {
        let model = try await eventsModel(tempRoot())
        func event() -> GameEvent? { model.library.event(game: "riftbound", id: "e1") }
        model.setPlace(PlaceDraft(place: 4, players: 16), of: "e1", game: "riftbound")
        model.typed("Mine", notesOf: "e1", game: "riftbound")
        model.undoChangeMessage()
        #expect(event()?.place == 4 && event()?.notes == "Mine")
        // Now the message is the notes' own.
        model.undoChangeMessage()
        #expect(event()?.place == 4 && event()?.notes == "Old")
        model.undoChangeMessage()
        #expect(event()?.place == nil)
    }

    /// Undo while notes are typed takes the typing back, whole, and nothing of it comes back later.
    @MainActor @Test func undoTakesBackTheNotesBeingTyped() async throws {
        let model = try await eventsModel(tempRoot())
        func notes() -> String? { model.library.event(game: "riftbound", id: "e1")?.notes }
        model.typed("One", notesOf: "e1", game: "riftbound")
        model.saveNotes(of: "e1", game: "riftbound")
        model.typed("One two", notesOf: "e1", game: "riftbound")
        model.undo()
        #expect(notes() == "One" && model.shownNotes(of: "e1", game: "riftbound") == "One")
        await model.library.flush()
        model.saveNotes(of: "e1", game: "riftbound")
        #expect(notes() == "One")
        model.redo()
        #expect(notes() == "One two")
        model.undo()
        model.undo()
        #expect(notes() == "Old" && model.shownNotes(of: "e1", game: "riftbound") == "Old")
    }

    /// Notes typed and not left yet are on the device; saving them keeps what another device wrote meanwhile.
    @MainActor @Test func typedNotesAreKeptUntilTheyAreSaved() async throws {
        let root = tempRoot(), model = try await eventsModel(root)
        model.typed("Old and new", notesOf: "e1", game: "riftbound")
        #expect(model.library.event(game: "riftbound", id: "e1")?.notes == "Old")
        let later = try await eventsModel(root)
        #expect(later.shownNotes(of: "e1", game: "riftbound") == "Old and new")
        await later.saveNotes(of: "e1", game: "riftbound")?.value
        #expect(later.library.event(game: "riftbound", id: "e1")?.notes == "Old and new")
        #expect(later.eventDrafts[notes: "e1"] == nil)
        later.typed("  ", notesOf: "e1", game: "riftbound")
        later.saveNotes(of: "e1", game: "riftbound")
        #expect(later.library.event(game: "riftbound", id: "e1")?.notes == nil)
        // An event that is gone keeps its draft: an undo may bring it back.
        later.typed("Late", notesOf: "e1", game: "riftbound")
        later.library.removeEvent(game: "riftbound", id: "e1")
        later.saveNotes(of: "e1", game: "riftbound")
        #expect(later.eventDrafts[notes: "e1"] != nil)
        await later.library.flush()
    }

    /// The inspector is open the first time, then as it was left on this device; `-inspector` is for one launch only.
    @MainActor @Test func theInspectorIsKeptInThePreferences() {
        let root = tempRoot(), arguments = ["app", "-store", root.path, "-offline", "YES"]
        let first = model(arguments)
        #expect(first.inspectorOpen)
        #expect(!model(arguments + ["-inspector", "NO"]).inspectorOpen)
        #expect(model(arguments).inspectorOpen, "the flag was stored")
        first.inspectorOpen = false
        #expect(!model(arguments).inspectorOpen)
        #expect(model(arguments + ["-inspector", "YES"]).inspectorOpen)
        #expect(!model(arguments).inspectorOpen, "the flag was stored")
    }

    @MainActor @Test func aClosedPanelStaysClosedUntilAPress() {
        let arguments = ["app", "-store", tempRoot().path, "-offline", "YES"]
        let first = model(arguments)
        first.inspectorTab = .quickAdd
        first.closePanel()
        #expect(first.inspectorTab == .card)
        let second = model(arguments)
        #expect(!second.inspectorOpen, "open after a relaunch")
        second.openCard(nil) { _ in }
        #expect(second.inspectorOpen && second.secondClick != nil)
        #expect(model(arguments).inspectorOpen)
        // Beside an open panel nothing moves: a double-click is the cell's own.
        second.secondClick = nil
        second.inspectorTab = .quickAdd
        second.openCard(nil) { _ in }
        #expect(second.inspectorTab == .card && second.secondClick == nil)
    }

    /// A58: the deck page's view is a device preference (`deckViewMode`), kept across launches on one root, and never
    /// written to the user folder.
    @MainActor @Test func theDeckViewModeIsKeptInThePreferences() async throws {
        let root = tempRoot()
        let game = #"{"version":1,"collection":[]}"#
        try writeUserFile(root, "riftbound", game)
        let file = AppPaths.userTestRoot(root).appending(path: "riftbound.json")
        let first = model(["app", "-store", root.path, "-offline", "YES"])
        let user = AppPaths.userTestRoot(root)
        let before = try userFiles(user)
        #expect(first.deckViewMode == .list)
        #expect(first.defaults.string(forKey: DeckViewMode.key) == nil, "nobody has chosen yet")
        first.deckViewMode = .gallery
        #expect(first.defaults.string(forKey: DeckViewMode.key) == "gallery")
        await first.library.flush()

        let second = model(["app", "-store", root.path, "-offline", "YES"])
        #expect(second.deckViewMode == .gallery, "a stored choice was not kept")
        second.deckViewMode = .list
        let third = model(["app", "-store", root.path, "-offline", "YES"])
        #expect(third.deckViewMode == .list)
        #expect(try Data(contentsOf: file) == Data(game.utf8))
        #expect(try userFiles(user) == before)
    }

    @MainActor @Test func theDecksGroupsAndOrderAreKeptInThePreferences() {
        let root = tempRoot(), arguments = ["app", "-store", root.path, "-offline", "YES"]
        let first = model(arguments)
        #expect(first.deckGrouping == .type && first.deckSort == .name)
        #expect(first.defaults.string(forKey: "deckGrouping") == nil && first.defaults.string(forKey: "deckSort") == nil)
        first.deckGrouping = DeckGrouping.none
        first.deckSort = .cost
        let second = model(arguments)
        #expect(second.deckGrouping == DeckGrouping.none && second.deckSort == .cost)
        second.defaults.set("color", forKey: "deckGrouping")
        second.defaults.set("rarity", forKey: "deckSort")
        let third = model(arguments)
        #expect(third.deckGrouping == .type && third.deckSort == .name)
    }

    /// The card search beside a deck: closed at every launch and for every deck, whatever an older build stored; only its
    /// width is kept.
    @MainActor @Test func theDeckSearchIsClosedWhenADeckOpens() {
        let root = tempRoot()
        func launch() -> AppModel { model(["app", "-store", root.path, "-offline", "YES", "-screen", "deck:a"]) }
        let first = launch()
        #expect(!first.deckSearch.isShown && first.deckSearch.width == nil)
        first.defaults.set(true, forKey: "deckSearchOpen")
        first.deckSearch.show()
        first.deckSearch.setWidth(412)
        #expect(first.deckSearch.isShown && first.deckSearch.wantsFocus)

        let second = launch(), search = second.deckSearch
        #expect(!search.isShown && search.width == 412)
        // Another deck, another screen, the same deck again; not the deck on show.
        for screen in [Screen.deck("b"), .collection, .deck("a")] {
            search.show()
            second.screen = second.screen
            #expect(search.isShown)
            second.screen = screen
            #expect(!search.isShown && !search.wantsFocus)
        }
        search.measured(hasRoom: false)
        search.show()
        #expect(search.isOver)
        second.screen = .deck("b")
        #expect(!search.isShown)
    }

    /// Where it stands as the room changes: beside the deck with room, over it without.
    @MainActor @Test func theDeckSearchAndItsRoom() {
        let search = DeckSearchSetting(UserDefaults(suiteName: UUID().uuidString)!)
        search.toggle()
        #expect(search.isShown && !search.isOver)
        // The room goes and comes back.
        search.measured(hasRoom: false)
        #expect(!search.isShown)
        search.measured(hasRoom: true)
        #expect(search.isShown)
        // Opened over the deck, then there is room.
        search.toggle()
        #expect(!search.isShown)
        search.measured(hasRoom: false)
        search.toggle()
        #expect(search.isShown && search.isOver)
        search.measured(hasRoom: true)
        #expect(search.isShown && !search.isOver)
        // Closed over the deck: it does not come back beside it.
        search.measured(hasRoom: false)
        search.show()
        search.hide()
        search.measured(hasRoom: true)
        #expect(!search.isShown)
    }

    /// Every file of the user folder with its bytes.
    private func userFiles(_ user: URL) throws -> [String: Data] {
        let names = try FileManager.default.contentsOfDirectory(atPath: user.path)
        return try Dictionary(uniqueKeysWithValues: names.map { ($0, try Data(contentsOf: user.appending(path: $0))) })
    }

    // MARK: Followed games (phase 4B task 2: A28, G3–G6)

    /// A game file that turns the game off (G1).
    private static let notFollowed = #"{"version":1,"collection":[],"profile":{"followed":false}}"#

    /// Writes `<root>/user/<game>.json` before the launch.
    private func writeUserFile(_ root: URL, _ game: String, _ json: String) throws {
        let user = AppPaths.userTestRoot(root)
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        try Data(json.utf8).write(to: user.appending(path: "\(game).json"))
    }

    /// A model on the fixture network (all four games), counting its requests.
    @MainActor private func fixtureModel(_ root: URL, _ network: CountingFixtures, _ extra: [String] = []) -> AppModel {
        AppModel(options: .init(arguments: ["app", "-store", root.path] + extra), catalogClient: network,
                 archiveClient: network, fetcher: network, now: { Self.day1 })
    }

    /// G5, A28: Yu-Gi-Oh! is not followed. The launch fetches no set list or set of it, scans no filter list or set index
    /// of it, fills no price of it from the archive and asks for no Yu-Gi-Oh! picture index; the other three games are
    /// synced as before, and nothing waits for Yu-Gi-Oh!.
    @MainActor @Test(.timeLimit(.minutes(1))) func aGameThatIsNotFollowedIsNeitherFetchedNorScanned() async throws {
        let root = tempRoot()
        try writeUserFile(root, "yu-gi-oh", Self.notFollowed)
        let network = CountingFixtures()
        let model = fixtureModel(root, network, ["-game", "riftbound"])
        await model.start()
        await model.waitForSetIndexes()
        #expect(model.followedGames.map(\.id) == ["magic-the-gathering", "riftbound", "cyberpunk"])
        #expect(!model.isFollowed("yu-gi-oh")); #expect(model.isFollowed("riftbound"))
        #expect(await network.groups == [89, 1, 92])                          // the game on screen first, then the others
        #expect(await !network.products.contains(2))
        #expect(try await model.reader.sets(game: "yu-gi-oh").isEmpty)
        #expect(try await model.reader.progress(game: "yu-gi-oh").fetched == 0)
        for game in ["magic-the-gathering", "riftbound", "cyberpunk"] {
            #expect(try await model.reader.progress(game: game).fetched >= 1, "\(game)")
            #expect(FileManager.default.fileExists(atPath: model.paths.facets(game).path), "\(game)")
            #expect(FileManager.default.fileExists(atPath: model.paths.sets(game).path), "\(game)")
        }
        #expect(!FileManager.default.fileExists(atPath: model.paths.facets("yu-gi-oh").path))
        #expect(!FileManager.default.fileExists(atPath: model.paths.sets("yu-gi-oh").path))
        #expect(await network.fetches.isEmpty)                                 // no cardinfo.php
        #expect(model.ygoIndex == nil)
        #expect(await network.archives == ["2026-01-02"])                      // the day's archive, once, for the others
        #expect(model.prices.day(game: "riftbound") == "2026-01-02")
        #expect(model.prices.day(game: "yu-gi-oh") == nil)
        #expect(Games.all.allSatisfy { model.catalogSettled(game: $0.id) })
        #expect(model.status == .idle("Catalog up to date · prices of 2026-01-02"))
    }

    /// G5: a game that is not followed is not pending: during the price step (between the game on screen and the other
    /// games) Yu-Gi-Oh! is settled while Cyberpunk, still due, is not.
    @MainActor @Test(.timeLimit(.minutes(1))) func aGameThatIsNotFollowedIsNeverPending() async throws {
        let root = tempRoot()
        try writeUserFile(root, "yu-gi-oh", Self.notFollowed)
        let archive = GatedArchive()
        let model = AppModel(options: .init(arguments: ["app", "-store", root.path, "-game", "riftbound"]),
                             catalogClient: fakeCatalog, archiveClient: archive, fetcher: fakeFetcher, now: { Self.day1 })
        let run = Task { await model.start() }
        while await !archive.called { try await Task.sleep(for: .milliseconds(2)) }
        #expect(model.catalogSettled(game: "riftbound"))
        #expect(model.catalogSettled(game: "yu-gi-oh"))
        #expect(!model.catalogSettled(game: "cyberpunk"))
        await archive.release()
        await run.value
        #expect(Games.all.allSatisfy { model.catalogSettled(game: $0.id) })
        #expect(await !log.entries.contains("groups 2"))
    }

    /// G4: a launched (`-game`) or stored game that is not followed opens the first followed game.
    @MainActor @Test func aLaunchOnAGameThatIsNotFollowedShowsTheFirstFollowedGame() async throws {
        let root = tempRoot()
        let first = model(["app", "-store", root.path, "-offline", "YES"])
        await first.start()
        first.gameID = "yu-gi-oh"                                              // stored
        try writeUserFile(root, "magic-the-gathering", Self.notFollowed)
        try writeUserFile(root, "yu-gi-oh", Self.notFollowed)
        let stored = model(["app", "-store", root.path, "-offline", "YES"])
        #expect(stored.gameID == "yu-gi-oh")                                  // before the folder is read
        await stored.start()
        #expect(stored.gameID == "riftbound")
        let launched = model(["app", "-store", root.path, "-offline", "YES", "-game", "magic-the-gathering"])
        await launched.start()
        #expect(launched.gameID == "riftbound")
        #expect(launched.followedGames.map(\.id) == ["riftbound", "cyberpunk"])
    }

    /// Before the folder is read every game counts as followed, so nothing changes at launch for a folder whose games are
    /// all followed (A30).
    @MainActor @Test func everyGameIsFollowedBeforeTheFolderIsRead() async throws {
        let root = tempRoot()
        try writeUserFile(root, "yu-gi-oh", Self.notFollowed)
        let model = model(["app", "-store", root.path, "-offline", "YES"])
        #expect(model.followedGames.map(\.id) == Games.all.map(\.id))
        await model.start()
        #expect(model.followedGames.map(\.id) == ["magic-the-gathering", "riftbound", "cyberpunk"])
    }

    /// G5: turning a game on runs its catalog step once (also when `profilesChanged` is called more than once) and fills
    /// its prices from the archive already on disk (no download); turning it off again fetches and removes nothing.
    @MainActor @Test(.timeLimit(.minutes(1))) func turningAGameOnRunsItsCatalogStepAndOffRemovesNothing() async throws {
        let root = tempRoot()
        try writeUserFile(root, "yu-gi-oh", Self.notFollowed)
        let network = CountingFixtures()
        let model = fixtureModel(root, network, ["-game", "riftbound"])
        await model.start()
        await model.waitForSetIndexes()
        #expect(try await model.reader.progress(game: "yu-gi-oh").fetched == 0)

        model.library.setProfile(.all, game: "yu-gi-oh")
        model.profilesChanged()
        model.profilesChanged()
        await model.waitForProfileWork()
        await model.waitForSetIndexes()
        #expect(await network.groups == [89, 1, 92, 2])                       // one set list: one step
        let fetched = try await model.reader.progress(game: "yu-gi-oh").fetched
        #expect(fetched >= 1)
        #expect(model.catalogSettled(game: "yu-gi-oh"))
        #expect(model.prices.day(game: "yu-gi-oh") == "2026-01-02")           // from the archive on disk
        #expect(await network.archives == ["2026-01-02"])                      // no second download
        #expect(FileManager.default.fileExists(atPath: model.paths.facets("yu-gi-oh").path))
        #expect(FileManager.default.fileExists(atPath: model.paths.sets("yu-gi-oh").path))
        #expect(model.followedGames.map(\.id) == Games.all.map(\.id))

        let requests = (await network.groups, await network.products.count, await network.archives, await network.fetches)
        model.library.setProfile(GameProfile(followed: false), game: "yu-gi-oh")
        model.profilesChanged()
        await model.waitForProfileWork()
        await model.library.flush()
        #expect(await network.groups == requests.0); #expect(await network.products.count == requests.1)
        #expect(await network.archives == requests.2); #expect(await network.fetches == requests.3)
        #expect(try await model.reader.progress(game: "yu-gi-oh").fetched == fetched)   // its catalog stays
        #expect(FileManager.default.fileExists(atPath: model.paths.facets("yu-gi-oh").path))
        #expect(FileManager.default.fileExists(atPath: model.paths.sets("yu-gi-oh").path))
        #expect(model.prices.day(game: "yu-gi-oh") == "2026-01-02")
        #expect(!model.isFollowed("yu-gi-oh"))
    }

    /// G4: the game on screen stops being followed by a reload (another device): the first followed game is shown, on its
    /// Collection (a switch made by code). The model reacts by itself (it observes the library).
    @MainActor @Test(.timeLimit(.minutes(1))) func theGameOnScreenTurnedOffByAReloadShowsTheFirstFollowedGame() async throws {
        let root = tempRoot()
        let model = model(["app", "-store", root.path, "-offline", "YES", "-game", "riftbound", "-screen", "all-cards"])
        await model.start()
        #expect(model.gameID == "riftbound"); #expect(model.screen == .allCards)
        let file = AppPaths.userTestRoot(root).appending(path: "riftbound.json")
        try Data(Self.notFollowed.utf8).write(to: file)
        await model.library.fileChanged(file)?.value
        try await until { model.gameID == "magic-the-gathering" }
        #expect(model.screen == .collection); #expect(model.showsRoot(.collection))
        #expect(model.followedGames.map(\.id) == ["magic-the-gathering", "yu-gi-oh", "cyberpunk"])
    }

    /// G6: with no folder chosen the library has not loaded: `start()` begins no catalog step and no price step. Once a
    /// folder is used (and read) the steps run.
    @MainActor @Test(.timeLimit(.minutes(1))) func noCatalogStepBeforeTheFolderIsRead() async throws {
        let root = tempRoot()
        let model = model(["app", "-store", root.path, "-askUserFolder", "YES"])
        #expect(!model.catalogMayStart)
        let run = Task { await model.start() }
        try await Task.sleep(for: .milliseconds(500))
        #expect(await fakeCatalog.groupCalls == 0)
        #expect(await fakeArchive.calls.isEmpty)
        try await model.useICloudDrive()
        #expect(model.catalogMayStart)
        await run.value
        #expect(await fakeCatalog.groupCalls == 4)
        #expect(try await model.store.progress(game: "riftbound").fetched == 14)
    }

    /// G6 with `-store`: the folder is read at once, and every game file is read before the first catalog request.
    @MainActor @Test func theFirstCatalogRequestComesAfterTheFoldersFirstRead() async throws {
        let model = model(["app", "-store", tempRoot().path, "-game", "riftbound"])
        let log = log
        model.library.beforeRead = { url in await log.add("read \(url.lastPathComponent)") }
        await model.start()
        #expect(Array(await log.entries.prefix(5)) == ["read magic-the-gathering.json", "read yu-gi-oh.json",
                                                         "read riftbound.json", "read cyberpunk.json", "groups 89"])
    }

    // MARK: Onboarding (phase 4B task 5: G6, G11, A30)

    /// The files of `<root>/user` but `settings.json`, sorted.
    private func gameFiles(_ folder: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0 != "settings.json" }.sorted()
    }

    /// A game file's `profile` object as written.
    private func storedProfile(_ folder: URL, _ game: String) throws -> [String: Bool]? {
        let data = try Data(contentsOf: folder.appending(path: "\(game).json"))
        return (try JSONSerialization.jsonObject(with: data) as? [String: Any])?["profile"] as? [String: Bool]
    }

    /// G6, G11: with onboarding due (a new folder, `-onboarding YES`) no catalog, price or index request is made and no
    /// game file is written until "Continue". `finishOnboarding` with Riftbound and Cyberpunk (Player off) ticked writes the
    /// four files (two followed as chosen, two not followed with both roles), then only those two games are synced, and
    /// the game on screen is the first followed one, on its Collection.
    @MainActor @Test(.timeLimit(.minutes(1))) func onboardingHoldsTheSyncUntilContinueAndStartsTheChosenGames() async throws {
        let root = tempRoot(), user = AppPaths.userTestRoot(root)
        let network = CountingFixtures()
        let model = fixtureModel(root, network, ["-onboarding", "YES", "-game", "yu-gi-oh", "-screen", "all-cards"])
        let run = Task { await model.start() }
        try await until { model.library.isLoaded }
        try await Task.sleep(for: .milliseconds(500))
        #expect(model.onboardingDue); #expect(model.showsOnboarding); #expect(model.showsSheet)
        #expect(!model.catalogMayStart)
        #expect(await network.groups.isEmpty); #expect(await network.archives.isEmpty); #expect(await network.fetches.isEmpty)
        #expect(gameFiles(user).isEmpty)
        model.chooseCSVFile()
        #expect(!model.choosesCSVFile)                                         // no other sheet under it

        var draft = Onboarding.draft(games: Games.all)
        await model.finishOnboarding(draft)                                    // nothing ticked: nothing happens
        #expect(model.onboardingDue); #expect(gameFiles(user).isEmpty)
        draft = ProfileRows.toggled(draft, game: "riftbound", member: .followed)
        draft = ProfileRows.toggled(draft, game: "cyberpunk", member: .followed)
        draft = ProfileRows.toggled(draft, game: "cyberpunk", member: .player)
        await model.finishOnboarding(draft)
        #expect(!model.onboardingDue); #expect(!model.showsOnboarding)
        #expect(gameFiles(user) == ["cyberpunk.json", "magic-the-gathering.json", "riftbound.json", "yu-gi-oh.json"])
        #expect(try storedProfile(user, "riftbound") == ["followed": true, "player": true, "collector": true])
        #expect(try storedProfile(user, "cyberpunk") == ["followed": true, "player": false, "collector": true])
        #expect(try storedProfile(user, "magic-the-gathering") == ["followed": false, "player": true, "collector": true])
        #expect(try storedProfile(user, "yu-gi-oh") == ["followed": false, "player": true, "collector": true])
        #expect(model.gameID == "riftbound"); #expect(model.screen == .collection); #expect(model.showsRoot(.collection))
        await run.value
        await model.waitForSetIndexes()
        #expect(await network.groups == [89, 92])                              // the game on screen first
        #expect(await !network.products.contains(1)); #expect(await !network.products.contains(2))
        #expect(await network.fetches.isEmpty)                                 // Yu-Gi-Oh! is not followed: no index
        #expect(model.followedGames.map(\.id) == ["riftbound", "cyberpunk"])

        // The next launch on that folder finds game files: no second onboarding.
        let next = fixtureModel(root, network, ["-onboarding", "YES", "-offline", "YES"])
        await next.start()
        #expect(!next.onboardingDue); #expect(!next.showsOnboarding)
    }

    /// Review Focus 5: a model torn down before "Continue" (a quit) leaves the folder with no game file; the next launch
    /// asks again. Without `-onboarding YES` a Debug build never asks (the UI tests' fresh roots).
    @MainActor @Test func aQuitBeforeContinueWritesNothingAndAsksAgain() async throws {
        let root = tempRoot(), user = AppPaths.userTestRoot(root)
        do {
            let first = model(["app", "-store", root.path, "-offline", "YES", "-onboarding", "YES"])
            await first.start()
            #expect(first.onboardingDue)
            await first.library.flush()
        }
        #expect(gameFiles(user).isEmpty)
        let again = model(["app", "-store", root.path, "-offline", "YES", "-onboarding", "YES"])
        await again.start()
        #expect(again.onboardingDue); #expect(again.showsOnboarding)
        let without = model(["app", "-store", root.path, "-offline", "YES"])
        await without.start()
        #expect(!without.onboardingDue); #expect(!without.showsOnboarding); #expect(without.catalogMayStart)
    }

    /// The ledger's ruling (A30): a folder whose only game file is an iCloud placeholder (not downloaded) has a game file,
    /// and a missing folder is not new: neither asks. Nor does a reload that leaves the folder with no game file (another
    /// device deleted it): the question belongs to a folder's first read.
    @MainActor @Test func aPlaceholderAMissingFolderAndAReloadDoNotAsk() async throws {
        let placeholder = tempRoot()
        let user = AppPaths.userTestRoot(placeholder)
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        try Data().write(to: user.appending(path: ".riftbound.json.icloud"))
        let one = model(["app", "-store", placeholder.path, "-offline", "YES", "-onboarding", "YES"])
        await one.start()
        #expect(one.library.isLoaded); #expect(!one.onboardingDue)

        let missing = tempRoot()
        let two = model(["app", "-store", missing.path, "-offline", "YES", "-onboarding", "YES"])
        try FileManager.default.removeItem(at: AppPaths.userTestRoot(missing))   // made by the model's init
        await two.start()
        #expect(two.library.folderIsMissing); #expect(!two.onboardingDue); #expect(two.catalogMayStart)

        let reloaded = tempRoot()
        try writeUserFile(reloaded, "riftbound", #"{"version":1,"collection":[]}"#)
        let three = model(["app", "-store", reloaded.path, "-offline", "YES", "-onboarding", "YES"])
        await three.start()
        #expect(!three.onboardingDue)
        let file = AppPaths.userTestRoot(reloaded).appending(path: "riftbound.json")
        try FileManager.default.removeItem(at: file)
        await three.library.fileChanged(file)?.value
        #expect(!three.library.hasGameFile)
        try await Task.sleep(for: .milliseconds(100))
        #expect(!three.onboardingDue); #expect(!three.showsOnboarding)
    }

    /// Review Focus 5: a folder switch ("Collection Folder…") to a new folder makes onboarding due again once that folder
    /// is read; a switch to a folder with game files does not. A switch while the sheet is open: the sheet stays open
    /// during the new folder's read (a load does not dismiss it), then follows the new folder.
    @MainActor @Test func aFolderSwitchAsksOnANewFolderOnly() async throws {
        let root = tempRoot()
        let model = model(["app", "-store", root.path, "-offline", "YES", "-askUserFolder", "YES", "-onboarding", "YES"])
        await model.start()
        #expect(model.needsUserFolder); #expect(!model.onboardingDue)       // no folder yet: the folder sheet first
        try await model.useICloudDrive()
        #expect(model.onboardingDue); #expect(model.showsOnboarding)

        let withFiles = root.appending(path: "with-files")
        try FileManager.default.createDirectory(at: withFiles, withIntermediateDirectories: true)
        try Data(#"{"version":1,"collection":[]}"#.utf8).write(to: withFiles.appending(path: "cyberpunk.json"))
        var during: [(Bool, Bool)] = []
        model.library.beforeRead = { _ in during.append((model.onboardingDue, model.showsOnboarding)) }
        try await model.useFolder(withFiles)
        model.library.beforeRead = nil
        #expect(!during.isEmpty && during.allSatisfy { $0.0 && $0.1 }, "\(during)")
        #expect(!model.onboardingDue); #expect(!model.showsOnboarding); #expect(model.catalogMayStart)

        let empty = root.appending(path: "empty")
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        try await model.useFolder(empty)
        #expect(model.onboardingDue); #expect(model.showsOnboarding); #expect(!model.catalogMayStart)
        #expect(gameFiles(empty).isEmpty)
    }

    /// Two sheets never change places at once: while the folder sheet is on screen (closing after a choice) the onboarding
    /// sheet waits, and opens when the folder sheet has gone. "Collection Folder…" while the onboarding sheet is open
    /// closes it first and opens the folder sheet when it has gone; Cancel there brings the question back.
    @MainActor @Test func theOnboardingSheetWaitsForTheFolderSheet() async throws {
        let root = tempRoot()
        let model = model(["app", "-store", root.path, "-offline", "YES", "-askUserFolder", "YES", "-onboarding", "YES"])
        await model.start()
        model.folderSheetOnScreen = true
        try await model.useICloudDrive()
        #expect(model.onboardingDue); #expect(!model.showsOnboarding); #expect(model.showsSheet)
        model.folderSheetClosed()
        #expect(model.showsOnboarding)

        model.askForFolder()
        #expect(!model.showsOnboarding); #expect(!model.showsFolderSheet)
        model.onboardingSheetClosed()
        #expect(model.showsFolderSheet); #expect(!model.showsOnboarding)
        model.folderSheetOnScreen = true
        model.showsFolderSheet = false                                         // Cancel
        model.folderSheetClosed()
        #expect(model.showsOnboarding); #expect(model.onboardingDue)
        // With no onboarding, "Collection Folder…" opens the folder sheet at once.
        await model.finishOnboarding(ProfileRows.toggled(Onboarding.draft(games: Games.all), game: "riftbound", member: .followed))
        model.onboardingSheetClosed()
        model.askForFolder()
        #expect(model.showsFolderSheet)
    }

    /// Phase 6A (review m5): the iPhone's profile, with Settings at its foot, is one of the window's sheets. It does not open under another
    /// sheet; "Choose a folder…" closes it first and the folder sheet opens once it has gone; a first-run question that
    /// becomes due closes it and opens once it has gone.
    @MainActor @Test func theProfileNeverSharesTheWindow() async throws {
        let root = tempRoot()
        let model = model(["app", "-store", root.path, "-offline", "YES", "-askUserFolder", "YES", "-onboarding", "YES"])
        await model.start()
        #expect(model.needsUserFolder)
        model.openProfile()
        #expect(!model.showsProfile, "the profile opened under the first-run folder sheet")
        try await model.useICloudDrive()
        model.folderSheetClosed()
        #expect(model.showsOnboarding)
        model.openProfile()
        #expect(!model.showsProfile, "the profile opened under the first-run question")
        await model.finishOnboarding(ProfileRows.toggled(Onboarding.draft(games: Games.all), game: "riftbound", member: .followed))
        model.onboardingSheetClosed()
        #expect(!model.showsSheet)

        model.openProfile()
        #expect(model.showsProfile)
        model.profileOnScreen = true
        model.askForFolder()
        #expect(!model.showsProfile); #expect(!model.showsFolderSheet, "the folder sheet opened before the profile went")
        model.profileClosed()
        #expect(model.showsFolderSheet)
        model.showsFolderSheet = false                                         // Cancel
        model.folderSheetClosed()
        #expect(!model.showsSheet)

        // A new folder chosen elsewhere while the profile is open: the question waits until the profile has gone.
        model.openProfile()
        model.profileOnScreen = true
        let empty = root.appending(path: "empty")
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        try await model.useFolder(empty)
        #expect(model.onboardingDue); #expect(!model.showsProfile); #expect(!model.showsOnboarding)
        model.profileClosed()
        #expect(model.showsOnboarding)
    }

    /// A deck or an event of the profile, "New event…": each opens once the profile has gone.
    @MainActor @Test func whatTheProfileOpensWaitsUntilItHasGone() async throws {
        let model = try await eventsModel(tempRoot())
        var ran = 0
        model.afterProfile { ran += 1 }
        #expect(ran == 1, "nothing to wait for")

        model.openProfile()
        model.profileOnScreen = true
        model.afterProfile { model.newEvent() }
        #expect(!model.showsProfile && model.eventSheet == nil, "the form opened under the profile")
        model.profileClosed()
        #expect(model.eventSheet != nil)
        model.eventSheet = nil

        // Another game meanwhile: it was asked for there.
        model.openProfile()
        model.profileOnScreen = true
        model.afterProfile { ran += 1 }
        model.gameID = "yu-gi-oh"
        model.profileClosed()
        #expect(ran == 1)
        model.gameID = "riftbound"
        model.profileClosed()
        #expect(ran == 1, "it ran later")

        // Not under the folder sheet either, whichever was asked for first.
        model.openProfile()
        model.profileOnScreen = true
        model.afterProfile { ran += 1 }
        model.askForFolder()
        model.profileClosed()
        #expect(model.showsFolderSheet && ran == 1)
    }

    /// A deck's back button leads to the event only when the event's page opened it last.
    @MainActor @Test func aDeckOfTheProfileGoesBackToTheDecks() async throws {
        let model = try await eventsModel(tempRoot())
        let id = try #require(model.library.addDeck(game: "riftbound", name: "Burn", format: "standard"))
        model.openEventDeck(id)
        #expect(model.screen == .deck(id) && model.deckFromEvent == id)
        // Another tab and back.
        model.screen = .collection
        model.screen = .deck(id)
        #expect(model.deckFromEvent == id)

        model.screen = .collection
        model.openProfile()
        model.profileOnScreen = true
        model.openProfileDeck(id)
        model.profileClosed()
        #expect(model.screen == .deck(id) && model.deckFromEvent == nil, "back to an event left long ago")

        // Nor when it is opened from the deck list.
        model.openEventDeck(id)
        model.screen = .events
        model.screen = .decks
        #expect(model.deckFromEvent == nil)
    }

    /// What it opens is looked at again once the profile has gone.
    @MainActor @Test func aDeckGoneWithTheProfileOpensNothing() async throws {
        let model = try await eventsModel(tempRoot())
        let id = try #require(model.library.addDeck(game: "riftbound", name: "Burn", format: "standard"))
        func open(_ meanwhile: () -> Void) {
            model.screen = .wanted
            model.openProfile()
            model.profileOnScreen = true
            model.openProfileDeck(id)
            meanwhile()
            model.profileClosed()
        }
        open { model.library.setProfile(GameProfile(player: false), game: "riftbound") }
        #expect(model.screen == .wanted, "a deck without the Player role")
        model.library.setProfile(.all, game: "riftbound")
        open {}
        #expect(model.screen == .deck(id))
        open { model.library.removeDeck(game: "riftbound", id: id) }
        #expect(model.screen == .wanted, "a deck that is gone")
    }

    /// "Save" and what it does have one condition.
    @MainActor @Test func aGameTurnedOffSaysWhyItsProfileIsNotSaved() async throws {
        let model = try await eventsModel(tempRoot()), opened = MeDraft(model.library.me(game: "riftbound"))
        #expect(model.meLocked(game: "riftbound") == nil)
        model.library.setProfile(GameProfile(followed: false), game: "riftbound")
        #expect(model.meLocked(game: "riftbound") == "This game is turned off in Settings.")
        #expect(!model.saveMe(opened, from: opened, game: "riftbound"))
    }

    /// The profile's "Edit": one change, undone once the profile is closed; nothing changed writes nothing.
    @MainActor @Test func editingTheProfileIsOneChange() async throws {
        let root = tempRoot(), model = try await eventsModel(root)
        let file = AppPaths.userTestRoot(root).appending(path: "riftbound.json")
        let before = try Data(contentsOf: file), opened = MeDraft(model.library.me(game: "riftbound"))
        #expect(model.saveMe(opened, from: opened, game: "riftbound"))
        await model.library.flush()
        #expect(try Data(contentsOf: file) == before)
        #expect(model.library.undoName(game: "riftbound") == nil)

        var draft = opened
        draft.name = "Sam"; draft.playerID = "Sam#0000"; draft.picture = 721337
        model.openProfile()
        #expect(model.saveMe(draft, from: opened, game: "riftbound"))
        #expect(model.library.me(game: "riftbound") == Me(name: "Sam", picture: 721337, playerID: "Sam#0000"))
        #expect(model.changeMessage == nil, "the message shows under the profile")
        model.showsProfile = false
        model.profileClosed()
        #expect(model.changeMessage?.text == "Changed profile")
        model.undo()
        #expect(model.library.me(game: "riftbound") == Me())
        #expect(!model.saveMe(draft, from: opened, game: "nothing"))
    }

    // MARK: Onboarding, fix round 1 (the owner's folder arriving late)

    /// A game file with one row (2 copies), as another device writes it.
    private static let lateFile = Data(#"{"collection":[{"count":2,"finish":"Normal","productID":7,"name":"Owner"}],"version":1}"#.utf8)

    /// (a) A new folder is due; a game file arrives (another writer) and the watcher's read runs: the question closes,
    /// nothing is written, the gate opens, the game shows its rows.
    @MainActor @Test(.timeLimit(.minutes(1))) func aGameFileThatArrivesClosesTheQuestion() async throws {
        let root = tempRoot(), user = AppPaths.userTestRoot(root)
        let model = model(["app", "-store", root.path, "-offline", "YES", "-onboarding", "YES"])
        await model.start()
        #expect(model.onboardingDue); #expect(model.showsOnboarding); #expect(!model.catalogMayStart)
        let file = user.appending(path: "cyberpunk.json")
        try Self.lateFile.write(to: file)
        await model.library.fileChanged(file)?.value
        try await until { !model.onboardingDue }
        #expect(!model.showsOnboarding); #expect(model.catalogMayStart)
        await model.library.flush()
        #expect(try Data(contentsOf: file) == Self.lateFile)
        #expect(gameFiles(user) == ["cyberpunk.json"])
        #expect(model.library.rows(game: "cyberpunk").map(\.count) == [2])
    }

    /// (b) A new folder is due; a valid game file is put on disk with no read of it. "Continue" reads the folder first and
    /// stops: the file keeps its bytes, the question closes, no other game file is made (with that game ticked or not).
    @MainActor @Test(.timeLimit(.minutes(1))) func continueReadsTheFolderFirstAndWritesNothingOverIt() async throws {
        for ticked in [false, true] {
            let root = tempRoot(), user = AppPaths.userTestRoot(root)
            let model = model(["app", "-store", root.path, "-offline", "YES", "-onboarding", "YES"])
            await model.start()
            #expect(model.onboardingDue)
            let file = user.appending(path: "riftbound.json")
            try Self.lateFile.write(to: file)                                    // no reload
            var draft = ProfileRows.toggled(Onboarding.draft(games: Games.all), game: "cyberpunk", member: .followed)
            if ticked { draft = ProfileRows.toggled(draft, game: "riftbound", member: .followed) }
            await model.finishOnboarding(draft)
            await model.library.flush()
            #expect(try Data(contentsOf: file) == Self.lateFile, "ticked: \(ticked)")
            #expect(gameFiles(user) == ["riftbound.json"], "ticked: \(ticked)")
            #expect(!model.onboardingDue); #expect(!model.showsOnboarding); #expect(model.catalogMayStart)
            #expect(model.library.rows(game: "riftbound").map(\.count) == [2])
        }
    }

    /// (d) Refresh (and "Try again") while the question is due makes no catalog request.
    @MainActor @Test(.timeLimit(.minutes(1))) func refreshWaitsForContinue() async throws {
        let root = tempRoot()
        let model = model(["app", "-store", root.path, "-onboarding", "YES", "-game", "riftbound"])
        let run = Task { await model.start() }
        try await until { model.onboardingDue }
        await model.refresh(rebuild: false)
        await model.refresh(rebuild: true)
        #expect(await fakeCatalog.groupCalls == 0); #expect(await fakeArchive.calls.isEmpty)
        await model.finishOnboarding(ProfileRows.toggled(Onboarding.draft(games: Games.all), game: "riftbound",
                                                         member: .followed))
        await run.value
        #expect(await fakeCatalog.groupCalls == 1)                           // Riftbound only
    }

    /// (e) A switch from a folder with Yu-Gi-Oh! off to a new empty folder: the new folder "follows" every game, but while
    /// the question is due no catalog step, price fill, filter list or set index scan starts for any game.
    @MainActor @Test(.timeLimit(.minutes(1))) func aSwitchToANewFolderStartsNothingBeforeContinue() async throws {
        let root = tempRoot()
        let first = root.appending(path: "icloud").appending(path: "TCG Collection")
        try FileManager.default.createDirectory(at: first, withIntermediateDirectories: true)
        try Data(Self.notFollowed.utf8).write(to: first.appending(path: "yu-gi-oh.json"))
        // Yu-Gi-Oh!'s set index is marked due (a scan waits for the game to be followed again).
        let preferences = try #require(UserDefaults(suiteName: AppPaths(root: root).support.appending(path: "preferences").path))
        AppModel.markSetIndexDue("yu-gi-oh", in: preferences)
        let network = CountingFixtures()
        let model = fixtureModel(root, network, ["-askUserFolder", "YES", "-onboarding", "YES", "-game", "riftbound"])
        var scanned: [String] = []
        model.setIndexScanHook = { scanned.append($0) }
        let run = Task { await model.start() }
        try await Task.sleep(for: .milliseconds(100))
        try await model.useICloudDrive()
        #expect(!model.onboardingDue)
        await run.value
        await model.waitForProfileWork(); await model.waitForSetIndexes()
        #expect(await !network.groups.contains(2))
        #expect(!scanned.contains("yu-gi-oh")); #expect(model.prices.day(game: "yu-gi-oh") == nil)
        let before = (await network.groups, await network.products.count, await network.archives, await network.fetches)
        let scansBefore = scanned

        let empty = root.appending(path: "empty")
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        try await model.useFolder(empty)
        #expect(model.onboardingDue)
        try await Task.sleep(for: .milliseconds(500))
        await model.waitForProfileWork(); await model.waitForSetIndexes()
        #expect(await network.groups == before.0); #expect(await network.products.count == before.1)
        #expect(await network.archives == before.2); #expect(await network.fetches == before.3)
        #expect(scanned == scansBefore, "\(scanned)")
        #expect(model.prices.day(game: "yu-gi-oh") == nil)                     // no price fill either
        #expect(!FileManager.default.fileExists(atPath: model.paths.facets("yu-gi-oh").path))
        #expect(gameFiles(empty).isEmpty)
    }

    /// The review's small items: `-importCSV` with `-onboarding YES` on a new folder opens no import sheet; a newer-version
    /// file as the only game file is a game file (not asked).
    @MainActor @Test func noImportUnderTheQuestionAndANewerFileIsAGameFile() async throws {
        let root = tempRoot()
        let csv = root.appending(path: "x.csv")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data("not an export".utf8).write(to: csv)
        let model = model(["app", "-store", root.path, "-offline", "YES", "-onboarding", "YES", "-importCSV", csv.path])
        await model.start()
        #expect(model.onboardingDue); #expect(model.importing == nil)

        let newer = tempRoot()
        try writeUserFile(newer, "cyberpunk", #"{"version": 99, "collection": []}"#)
        let other = self.model(["app", "-store", newer.path, "-offline", "YES", "-onboarding", "YES"])
        await other.start()
        #expect(!other.onboardingDue); #expect(other.library.hasGameFile)
    }

    // MARK: Roles (phase 4B task 3: G7–G9)

    /// A Riftbound file with one active deck `rb1` (2 Dockside Lock-Up) and the given profile members.
    private static func riftboundDeck(profile: String) -> String {
        #"{"version":1,"collection":[],"decks":[{"id":"rb1","name":"Wind","format":"standard","active":true,"cards":[{"cardKey":"dockside lock up","name":"Dockside Lock-Up","section":"main","count":2}]}],"profile":"# + profile + "}"
    }

    /// G7, G8: a stored or launched deck screen without the player role, and Sets without the collector role, open the
    /// Collection; `-pasteDeck` opens no paste sheet without the player role. With the role, as before.
    @MainActor @Test func aLaunchOnAScreenOfARoleThatIsOffOpensTheCollection() async throws {
        let root = tempRoot()
        try writeUserFile(root, "riftbound", Self.riftboundDeck(profile: #"{"player":false}"#))
        let text = root.appending(path: "paste.txt")
        try Data("2 Dockside Lock-Up".utf8).write(to: text)
        let deck = model(["app", "-store", root.path, "-offline", "YES", "-game", "riftbound", "-screen", "deck:rb1",
                          "-pasteDeck", text.path])
        await deck.start()
        #expect(deck.screen == .collection)
        #expect(deck.pasting == nil)
        #expect(deck.decksInPlay(game: "riftbound").isEmpty); #expect(deck.library.decks(game: "riftbound").count == 1)
        let sets = model(["app", "-store", root.path, "-offline", "YES", "-game", "riftbound", "-screen", "sets"])
        await sets.start()
        #expect(sets.screen == .sets)                                          // the collector role is on

        let other = tempRoot()
        try writeUserFile(other, "riftbound", Self.riftboundDeck(profile: #"{"collector":false}"#))
        let off = model(["app", "-store", other.path, "-offline", "YES", "-game", "riftbound", "-screen", "sets"])
        await off.start()
        #expect(off.screen == .collection)
        let on = model(["app", "-store", other.path, "-offline", "YES", "-game", "riftbound", "-screen", "deck:rb1"])
        await on.start()
        #expect(on.screen == .deck("rb1"))                                     // the player role is on
        #expect(on.decksInPlay(game: "riftbound").map(\.id) == ["rb1"])
    }

    /// Review Focus 3: the player role turned off by another device while a deck page shows, with its sheets open (the
    /// paste sheet, New Deck, the sharing sheet): the Collection shows at its root, every sheet closes, `showsSheet` is
    /// false, and nothing is written (the file is the other device's, byte for byte; the deck stays in it). The collector
    /// role turned off while Sets shows: the Collection. A role of another game changes nothing on screen.
    @MainActor @Test(.timeLimit(.minutes(1))) func aRoleTurnedOffElsewhereLeavesItsScreenAndClosesItsSheets() async throws {
        let root = tempRoot()
        try writeUserFile(root, "riftbound", Self.riftboundDeck(profile: "{}"))
        let model = model(["app", "-store", root.path, "-offline", "YES", "-game", "riftbound", "-screen", "deck:rb1"])
        await model.start()
        #expect(model.screen == .deck("rb1"))
        model.pasteDeck(into: "rb1")
        model.showsNewDeck = true
        model.newDeckCard = DeckCardToAdd(cardKey: "dockside lock up", name: "Dockside Lock-Up", kind: nil)
        model.pendingPaste = ("Deck", "standard")
        model.showsSharing = true
        #expect(model.pasting != nil && model.showsSheet)

        // Another game's role: nothing here moves.
        let magic = AppPaths.userTestRoot(root).appending(path: "magic-the-gathering.json")
        try Data(#"{"version":1,"collection":[],"profile":{"player":false,"collector":false}}"#.utf8).write(to: magic)
        await model.library.fileChanged(magic)?.value
        await model.waitForProfileWork()
        #expect(model.screen == .deck("rb1") && model.pasting != nil && model.showsSharing)

        let file = AppPaths.userTestRoot(root).appending(path: "riftbound.json")
        let written = Data(Self.riftboundDeck(profile: #"{"player":false}"#).utf8)
        try written.write(to: file)
        await model.library.fileChanged(file)?.value
        try await until { model.screen == .collection }
        #expect(model.showsRoot(.collection))
        #expect(model.pasting == nil); #expect(!model.showsNewDeck); #expect(model.newDeckCard == nil)
        #expect(model.pendingPaste == nil); #expect(!model.showsSharing); #expect(!model.showsSheet)
        #expect(model.library.decks(game: "riftbound").map(\.id) == ["rb1"])
        await model.library.flush()
        #expect(try Data(contentsOf: file) == written)

        // The collector role, while Sets shows.
        model.screen = .sets
        let noCollector = Data(Self.riftboundDeck(profile: #"{"player":false,"collector":false}"#).utf8)
        try noCollector.write(to: file)
        await model.library.fileChanged(file)?.value
        try await until { model.screen == .collection }
        await model.library.flush()
        #expect(try Data(contentsOf: file) == noCollector)
    }

    /// G8: a game switch to a game without the collector role while Sets shows opens that game's Collection; G9: with both
    /// roles off the Collection, Wanted, For Sale and All cards stay on a switch.
    @MainActor @Test func aGameSwitchFollowsTheRolesOfTheNewGame() async throws {
        let root = tempRoot()
        try writeUserFile(root, "cyberpunk", #"{"version":1,"collection":[],"profile":{"player":false,"collector":false}}"#)
        let model = model(["app", "-store", root.path, "-offline", "YES", "-game", "riftbound", "-screen", "sets"])
        await model.start()
        model.gameID = "cyberpunk"
        #expect(model.screen == .collection)
        for screen in [Screen.collection, .wanted, .forSale, .allCards] {
            model.gameID = "riftbound"
            model.screen = screen
            model.gameID = "cyberpunk"
            #expect(model.screen == screen, "\(screen)")
        }
    }

    /// Phase 6A (G7): a game switch to a game without the player role while the iPhone's deck list (`.decks`) shows opens
    /// that game's Collection; to a game with the role the deck list stays.
    @MainActor @Test func aGameSwitchLeavesTheDeckListWithoutThePlayerRole() async throws {
        let root = tempRoot()
        try writeUserFile(root, "cyberpunk", #"{"version":1,"collection":[],"profile":{"player":false}}"#)
        let model = model(["app", "-store", root.path, "-offline", "YES", "-game", "riftbound"])
        await model.start()
        model.screen = .decks
        model.gameID = "yu-gi-oh"                                              // the player role is on
        #expect(model.screen == .decks)
        model.gameID = "cyberpunk"
        #expect(model.screen == .collection)
    }

    /// G8: without the collector role the game's set index is not scanned (its due mark stays, no file is written); the
    /// role turned on asks for the scan, and the index is made.
    @MainActor @Test(.timeLimit(.minutes(1))) func noSetIndexScanWithoutTheCollectorRole() async throws {
        let root = tempRoot()
        try writeUserFile(root, "riftbound", #"{"version":1,"collection":[],"profile":{"collector":false}}"#)
        let network = CountingFixtures()
        let model = fixtureModel(root, network, ["-game", "riftbound"])
        var scanned: [String] = []
        model.setIndexScanHook = { scanned.append($0) }
        await model.start()
        await model.waitForSetIndexes()
        #expect(try await model.reader.progress(game: "riftbound").fetched >= 1)     // its catalog is synced
        #expect(!scanned.contains("riftbound"), "\(scanned)")
        #expect(!FileManager.default.fileExists(atPath: model.paths.sets("riftbound").path))
        #expect(model.setIndexIsDue("riftbound"))
        for game in ["magic-the-gathering", "yu-gi-oh", "cyberpunk"] {
            #expect(FileManager.default.fileExists(atPath: model.paths.sets(game).path), "\(game)")
        }

        model.library.setProfile(.all, game: "riftbound")
        try await until { scanned.contains("riftbound") }
        await model.waitForSetIndexes()
        #expect(FileManager.default.fileExists(atPath: model.paths.sets("riftbound").path))
        #expect(!model.setIndexIsDue("riftbound"))
    }

    // MARK: Phase 4B final fix wave

    /// Riftbound ticked, nothing else: the onboarding draft "Continue" gets in these tests.
    private static var riftboundOnly: [String: GameProfile] {
        ProfileRows.toggled(Onboarding.draft(games: Games.all), game: "riftbound", member: .followed)
    }

    /// A2: the folder goes away before "Continue": the question stays open, the gate stays closed (no catalog request),
    /// nothing is written, and the sheet says the missing-folder sentence. The folder back and "Continue" again: the four
    /// files, the question closed, the gate open, the chosen game synced.
    @MainActor @Test(.timeLimit(.minutes(1))) func continueOnAFolderThatIsGoneKeepsTheQuestionOpen() async throws {
        let root = tempRoot(), user = AppPaths.userTestRoot(root)
        let model = model(["app", "-store", root.path, "-onboarding", "YES", "-game", "riftbound"])
        let run = Task { await model.start() }
        try await until { model.onboardingDue }
        let away = root.appending(path: "away")
        try FileManager.default.moveItem(at: user, to: away)
        await model.finishOnboarding(Self.riftboundOnly)
        #expect(model.onboardingDue); #expect(model.showsOnboarding); #expect(!model.catalogMayStart)
        #expect(model.onboardingProblem == "The collection folder is not at \(user.path).")
        try await Task.sleep(for: .milliseconds(200))
        #expect(await fakeCatalog.groupCalls == 0); #expect(await fakeArchive.calls.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: user.path))

        try FileManager.default.moveItem(at: away, to: user)
        await model.finishOnboarding(Self.riftboundOnly)
        #expect(!model.onboardingDue); #expect(!model.showsOnboarding); #expect(model.catalogMayStart)
        #expect(model.onboardingProblem == nil)
        #expect(gameFiles(user) == ["cyberpunk.json", "magic-the-gathering.json", "riftbound.json", "yu-gi-oh.json"])
        await run.value
        #expect(await fakeCatalog.groupCalls == 1)                           // Riftbound only
    }

    /// A2: the folder is there but the writes fail (a read-only folder): the question stays open with the first game's
    /// problem, the gate closed; "Continue" again once the folder can be written writes the four files and closes it.
    @MainActor @Test(.timeLimit(.minutes(1))) func continueWhoseWritesFailKeepsTheQuestionOpen() async throws {
        let root = tempRoot(), user = AppPaths.userTestRoot(root)
        let model = model(["app", "-store", root.path, "-offline", "YES", "-onboarding", "YES"])
        await model.start()
        #expect(model.onboardingDue)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: user.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: user.path) }
        await model.finishOnboarding(Self.riftboundOnly)
        #expect(model.onboardingDue); #expect(model.showsOnboarding); #expect(!model.catalogMayStart)
        #expect(model.onboardingProblem?.hasPrefix("magic-the-gathering.json could not be saved") == true)
        #expect(gameFiles(user).isEmpty)
        #expect(model.statusNotice == nil)                                     // the sheet says it, not the status line

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: user.path)
        await model.finishOnboarding(Self.riftboundOnly)
        #expect(!model.onboardingDue); #expect(model.onboardingProblem == nil)
        #expect(gameFiles(user) == ["cyberpunk.json", "magic-the-gathering.json", "riftbound.json", "yu-gi-oh.json"])
        #expect(try storedProfile(user, "riftbound") == ["followed": true, "player": true, "collector": true])
        #expect(try storedProfile(user, "magic-the-gathering") == ["followed": false, "player": true, "collector": true])
    }

    /// Follow-up 1 (a): two of the four writes of "Continue" succeed, then the folder cannot be written. The question stays
    /// open; a later event about the files this question wrote (a reload that changes one) does not close it, and the
    /// gate stays closed. Once the folder can be written, "Continue" writes the rest and closes it.
    @MainActor @Test(.timeLimit(.minutes(1))) func aPartialContinueKeepsTheQuestionThroughItsOwnFiles() async throws {
        let root = tempRoot(), user = AppPaths.userTestRoot(root)
        let model = model(["app", "-store", root.path, "-offline", "YES", "-onboarding", "YES"])
        await model.start()
        model.library.writeDelay = .milliseconds(300)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: user.path) }
        let finishing = Task { await model.finishOnboarding(Self.riftboundOnly) }
        try await until { FileManager.default.fileExists(atPath: user.appending(path: "yu-gi-oh.json").path) }
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: user.path)
        await finishing.value
        #expect(model.onboardingDue); #expect(!model.catalogMayStart)
        #expect(model.onboardingProblem?.hasPrefix("riftbound.json could not be saved") == true)
        #expect(gameFiles(user) == ["magic-the-gathering.json", "yu-gi-oh.json"])
        model.library.writeDelay = nil
        // An event about our own file: the file changes on disk (another writer) and is read again.
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: user.path)
        let magic = user.appending(path: "magic-the-gathering.json")
        try Data(#"{"version":1,"collection":[{"productID":7,"finish":"Normal","count":1,"name":"A"}],"profile":{"followed":false}}"#.utf8)
            .write(to: magic)
        let version = model.library.version
        await model.library.fileChanged(magic)?.value
        #expect(model.library.version > version)
        try await Task.sleep(for: .milliseconds(200))
        #expect(model.onboardingDue); #expect(model.showsOnboarding); #expect(!model.catalogMayStart)

        await model.finishOnboarding(Self.riftboundOnly)
        #expect(!model.onboardingDue); #expect(model.catalogMayStart); #expect(model.onboardingProblem == nil)
        #expect(gameFiles(user) == ["cyberpunk.json", "magic-the-gathering.json", "riftbound.json", "yu-gi-oh.json"])
        #expect(try storedProfile(user, "riftbound") == ["followed": true, "player": true, "collector": true])
        #expect(model.library.rows(game: "magic-the-gathering").count == 1)       // the other writer's row is kept
    }

    /// Follow-up 1 (b): the folder goes away during the four writes and comes back: "Continue" again finishes the four
    /// files and closes the question (the file it wrote before is its own, not a file found).
    @MainActor @Test(.timeLimit(.minutes(1))) func aFolderGoneDuringContinueThenBackFinishesTheFiles() async throws {
        let root = tempRoot(), user = AppPaths.userTestRoot(root)
        let model = model(["app", "-store", root.path, "-offline", "YES", "-onboarding", "YES"])
        await model.start()
        model.library.writeDelay = .milliseconds(300)
        let away = root.appending(path: "away")
        let finishing = Task { await model.finishOnboarding(Self.riftboundOnly) }
        try await until { FileManager.default.fileExists(atPath: user.appending(path: "magic-the-gathering.json").path) }
        try FileManager.default.moveItem(at: user, to: away)
        await finishing.value
        #expect(model.onboardingDue); #expect(!model.catalogMayStart)
        model.library.writeDelay = nil
        try FileManager.default.moveItem(at: away, to: user)
        await model.finishOnboarding(Self.riftboundOnly)
        #expect(!model.onboardingDue); #expect(model.catalogMayStart)
        #expect(gameFiles(user) == ["cyberpunk.json", "magic-the-gathering.json", "riftbound.json", "yu-gi-oh.json"])
        #expect(try storedProfile(user, "riftbound") == ["followed": true, "player": true, "collector": true])
    }

    /// Follow-up 4: a folder switch to a folder with game files while "Continue" waits for its writes (which fail): the
    /// question is closed by the switch, and the not-saved notices of the old folder's writes are dropped, not said later.
    @MainActor @Test(.timeLimit(.minutes(1))) func aSwitchDuringContinueDropsItsNotices() async throws {
        let root = tempRoot()
        let model = model(["app", "-store", root.path, "-offline", "YES", "-askUserFolder", "YES", "-onboarding", "YES"])
        await model.start()
        try await model.useICloudDrive()
        #expect(model.onboardingDue)
        let first = try #require(model.library.folder)
        let withFiles = root.appending(path: "with-files")
        try FileManager.default.createDirectory(at: withFiles, withIntermediateDirectories: true)
        try Data(#"{"version":1,"collection":[]}"#.utf8).write(to: withFiles.appending(path: "cyberpunk.json"))
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: first.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: first.path) }
        model.library.writeDelay = .milliseconds(200)
        let version = model.library.version
        let finishing = Task { await model.finishOnboarding(Self.riftboundOnly) }
        try await until { model.library.version > version }
        try await model.useFolder(withFiles)
        await finishing.value
        #expect(!model.onboardingDue)
        #expect(model.library.unsavedProfileNotice == nil); #expect(model.library.unsavedChangeNotice == nil)
        try await Task.sleep(for: .milliseconds(200))
        #expect(model.statusNotice?.contains("was not saved") != true)
    }

    /// Follow-up 3: the New Deck sheet's game is the one captured when it opened; a model that has already cleared it
    /// (the sheet is dismissing) does not make it a sheet of the game on screen; with nothing captured, the model's.
    @Test func theNewDeckSheetKeepsItsGame() {
        #expect(NewDeckSheet.sheetGame(captured: "magic-the-gathering", current: nil) == "magic-the-gathering")
        #expect(NewDeckSheet.sheetGame(captured: "magic-the-gathering", current: "yu-gi-oh") == "magic-the-gathering")
        #expect(NewDeckSheet.sheetGame(captured: nil, current: "riftbound") == "riftbound")
        #expect(NewDeckSheet.sheetGame(captured: nil, current: nil) == nil)
    }

    /// B6: a file that appears during "Continue" (between its read and its write) is not replaced; the question closes (a
    /// game file was found) and the status line says that game's answer was not saved, without "Do it again.".
    @MainActor @Test(.timeLimit(.minutes(1))) func aFileThatAppearsDuringContinueIsReadAndSaid() async throws {
        let root = tempRoot(), user = AppPaths.userTestRoot(root)
        let model = model(["app", "-store", root.path, "-offline", "YES", "-onboarding", "YES"])
        await model.start()
        model.library.writeDelay = .milliseconds(300)
        let version = model.library.version
        let finishing = Task { await model.finishOnboarding(Self.riftboundOnly) }
        try await until { model.library.version > version }                   // the profiles are set, the writes wait
        let file = user.appending(path: "cyberpunk.json")
        try Self.lateFile.write(to: file)
        await finishing.value
        await model.library.flush()
        #expect(try Data(contentsOf: file) == Self.lateFile)
        #expect(gameFiles(user) == ["cyberpunk.json", "magic-the-gathering.json", "riftbound.json", "yu-gi-oh.json"])
        #expect(!model.onboardingDue); #expect(model.catalogMayStart); #expect(model.onboardingProblem == nil)
        #expect(model.statusNotice == "Cyberpunk TCG was just read from your folder; your answer for it was not saved.")
        #expect(model.library.unsavedChangeNotice == nil)
        #expect(model.library.rows(game: "cyberpunk").map(\.count) == [2])
    }

    /// A3: an import of two games where one game's file appears before its write: that game's not-saved sentence is said,
    /// and "Imported: …" only for the game that was written. When no game was written, no "Imported: …" at all.
    @MainActor @Test(.timeLimit(.minutes(1))) func anImportSaysOnlyTheGamesItWrote() async throws {
        let root = tempRoot(), user = AppPaths.userTestRoot(root)
        let model = model(["app", "-store", root.path, "-offline", "YES"])
        await model.start()
        let row = CollectionRow(productID: 1, finish: "Normal", count: 1, condition: "", name: "A")
        try Self.lateFile.write(to: user.appending(path: "cyberpunk.json"))       // arrives after the read
        model.library.replace(game: "riftbound", rows: [row])
        model.library.replace(game: "cyberpunk", rows: [row])
        let applied = ImportModel.Applied(gameID: "riftbound", games: ["riftbound", "cyberpunk"], summary: "3 new",
                                          counts: ["riftbound": .init(new: 2), "cyberpunk": .init(new: 1)])
        await model.importApplied(applied)
        #expect(model.statusNotice == UserLibrary.unsavedChangeText("cyberpunk") + " Imported: 2 new")
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.statusNotice == UserLibrary.unsavedChangeText("cyberpunk") + " Imported: 2 new")
        #expect(try Data(contentsOf: user.appending(path: "cyberpunk.json")) == Self.lateFile)

        // Only the game whose file appeared: no "Imported: …".
        try Self.lateFile.write(to: user.appending(path: "yu-gi-oh.json"))
        model.library.replace(game: "yu-gi-oh", rows: [row])
        await model.importApplied(.init(gameID: "yu-gi-oh", games: ["yu-gi-oh"], summary: "1 new"))
        #expect(model.statusNotice == UserLibrary.unsavedChangeText("yu-gi-oh"))
    }

    /// A5, B2: New Deck opened from a Magic card page; Magic turned off in Settings while the sheet is open. The model's
    /// game switch closes the old game's sheets without a write, and the sheet's Create (bound to Magic, its game at
    /// opening) writes nothing into any file.
    @MainActor @Test(.timeLimit(.minutes(1))) func aGameTurnedOffUnderNewDeckWritesNoDeck() async throws {
        let root = tempRoot(), user = AppPaths.userTestRoot(root)
        let model = model(["app", "-store", root.path, "-offline", "YES", "-game", "magic-the-gathering"])
        await model.start()
        let card = DeckCardToAdd(cardKey: "lightning bolt", name: "Lightning Bolt", kind: nil)
        model.openNewDeck(game: "magic-the-gathering", card: card)
        #expect(model.showsNewDeck); #expect(model.newDeckGame == "magic-the-gathering"); #expect(model.newDeckCard == card)
        model.pendingPaste = ("Deck", "commander")
        model.showsSharing = true
        model.renamingDeck = true
        model.library.setProfile(GameProfile(followed: false), game: "magic-the-gathering")
        model.profilesChanged()
        #expect(model.gameID == "yu-gi-oh")
        #expect(!model.showsNewDeck); #expect(model.newDeckCard == nil); #expect(model.newDeckGame == nil)
        #expect(model.pendingPaste == nil); #expect(!model.showsSharing); #expect(!model.renamingDeck)
        #expect(model.pasting == nil); #expect(!model.showsSheet)
        #expect(model.addNewDeck(game: "magic-the-gathering", name: "Deck", format: "commander", cards: []) == nil)
        await model.library.flush()
        for game in Games.all { #expect(model.library.decks(game: game.id).isEmpty, "\(game.id)") }
        for name in gameFiles(user) {
            let object = try JSONSerialization.jsonObject(with: Data(contentsOf: user.appending(path: name))) as? [String: Any]
            #expect(object?["decks"] == nil, "\(name)")
        }
        // B2: the guard of every deck sheet's write: a followed game with the player role only.
        #expect(!model.decksWritable(game: "magic-the-gathering"))
        #expect(model.decksWritable(game: "yu-gi-oh"))
        model.library.setProfile(GameProfile(player: false), game: "yu-gi-oh")
        #expect(!model.decksWritable(game: "yu-gi-oh"))
        #expect(model.addNewDeck(game: "yu-gi-oh", name: "Deck", format: "", cards: []) == nil)
        #expect(model.addNewDeck(game: "riftbound", name: "Deck", format: "standard", cards: []) != nil)
    }

    /// A5, B2: a paste sheet read and ready to apply; its game's player role goes off (or the game is turned off): apply
    /// writes nothing.
    @MainActor @Test(.timeLimit(.minutes(1))) func thePasteOfAGameTurnedOffWritesNothing() async throws {
        for profile in [GameProfile(player: false), GameProfile(followed: false)] {
            let root = tempRoot()
            let text = root.appending(path: "paste.txt")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            try Data("2 Dockside Lock-Up".utf8).write(to: text)
            let network = CountingFixtures()
            let model = fixtureModel(root, network, ["-game", "riftbound", "-pasteDeck", text.path])
            await model.start()
            let paste = try #require(model.pasting)
            await paste.read()
            #expect(paste.canApply, "\(profile)")
            model.library.setProfile(profile, game: "riftbound")
            model.profilesChanged()
            #expect(model.pasting == nil, "\(profile)")
            #expect(!paste.canApply, "\(profile)"); #expect(paste.apply() == nil, "\(profile)")
            await model.library.flush()
            #expect(model.library.decks(game: "riftbound").isEmpty, "\(profile)")
        }
    }

    /// A6: the followed games last known are kept (in the root's preferences) and used when the folder cannot tell. With
    /// Riftbound alone followed, a launch whose folder is missing asks for no other game's set list.
    @MainActor @Test(.timeLimit(.minutes(1))) func aMissingFolderUsesTheFollowedGamesLastKnown() async throws {
        let root = tempRoot(), user = AppPaths.userTestRoot(root)
        for game in ["magic-the-gathering", "yu-gi-oh", "cyberpunk"] { try writeUserFile(root, game, Self.notFollowed) }
        let first = fixtureModel(root, CountingFixtures(), ["-game", "riftbound"])
        await first.start()
        await first.waitForSetIndexes()
        #expect(first.followedGames.map(\.id) == ["riftbound"])
        let network = CountingFixtures()
        let second = fixtureModel(root, network, ["-game", "riftbound"])
        try FileManager.default.removeItem(at: user)                           // after the model's init, which makes it
        #expect(second.followedGames.map(\.id) == ["riftbound"])              // before the read, too
        await second.start()
        await second.waitForSetIndexes()
        #expect(second.library.folderIsMissing)
        #expect(await network.groups == [89])
        #expect(second.followedGames.map(\.id) == ["riftbound"])
    }

    /// A6, the owner's case: no list stored (a first launch of this build): a missing folder counts every game.
    @MainActor @Test(.timeLimit(.minutes(1))) func withNoListStoredAMissingFolderCountsEveryGame() async throws {
        let root = tempRoot()
        let network = CountingFixtures()
        let model = fixtureModel(root, network, ["-game", "riftbound"])
        try FileManager.default.removeItem(at: AppPaths.userTestRoot(root))
        await model.start()
        #expect(model.library.folderIsMissing)
        #expect(await network.groups == [89, 1, 2, 92])
        #expect(model.followedGames.map(\.id) == Games.all.map(\.id))
    }

    /// A6: a folder switch while a sync runs: during the new folder's read the sync's other-games step uses the followed
    /// games last known, so it starts no step for a game that is off.
    @MainActor @Test(.timeLimit(.minutes(1))) func aFolderSwitchDuringASyncStartsNoStepForAGameThatIsOff() async throws {
        let root = tempRoot()
        let first = root.appending(path: "icloud").appending(path: "TCG Collection")
        let second = root.appending(path: "second")
        for folder in [first, second] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(Self.notFollowed.utf8).write(to: folder.appending(path: "yu-gi-oh.json"))
        }
        let network = CountingFixtures(), archive = GatedArchive()
        let model = AppModel(options: .init(arguments: ["app", "-store", root.path, "-askUserFolder", "YES", "-game", "riftbound"]),
                             catalogClient: network, archiveClient: archive, fetcher: network, now: { Self.day1 })
        let run = Task { await model.start() }
        try await Task.sleep(for: .milliseconds(100))
        try await model.useICloudDrive()
        while await !archive.called { try await Task.sleep(for: .milliseconds(2)) }
        let gate = ReadGate()
        model.library.beforeRead = { await gate.pass($0) }
        let switching = Task { try await model.useFolder(second) }
        try await gate.waitUntilHolding()
        #expect(!model.library.isLoaded)
        #expect(model.followedGames.map(\.id) == ["magic-the-gathering", "riftbound", "cyberpunk"])
        await archive.release()
        try await until { model.catalogSettled(game: "riftbound") && !model.isFollowed("yu-gi-oh") }
        while await network.groups.count < 2 { try await Task.sleep(for: .milliseconds(2)) }
        gate.open()
        try await switching.value
        await run.value
        #expect(await !network.groups.contains(2))
    }

    /// A7: Yu-Gi-Oh! turned on gets its picture index (one request), under that step's own once-a-day rule: a second
    /// toggle on the same day asks for nothing.
    @MainActor @Test(.timeLimit(.minutes(1))) func yugiohTurnedOnGetsItsPictureIndexOncePerDay() async throws {
        let root = tempRoot()
        try writeUserFile(root, "yu-gi-oh", Self.notFollowed)
        let network = CountingFixtures()
        let model = fixtureModel(root, network, ["-game", "riftbound"])
        await model.start()
        #expect(await network.fetches.isEmpty)
        model.library.setProfile(.all, game: "yu-gi-oh")
        model.profilesChanged()
        await model.waitForProfileWork()
        #expect(await network.fetches == ["cardinfo.php"])
        #expect(model.ygoIndex != nil)
        model.library.setProfile(GameProfile(followed: false), game: "yu-gi-oh"); model.profilesChanged()
        await model.waitForProfileWork()
        model.library.setProfile(.all, game: "yu-gi-oh"); model.profilesChanged()
        await model.waitForProfileWork()
        #expect(await network.fetches == ["cardinfo.php"])
    }

    /// A9: a Settings toggle whose write fails is said once in the status line, also for a game just turned off.
    @MainActor @Test(.timeLimit(.minutes(1))) func aFailedProfileWriteIsSaidInTheStatusLine() async throws {
        let root = tempRoot(), user = AppPaths.userTestRoot(root)
        try writeUserFile(root, "riftbound", #"{"version":1,"collection":[]}"#)
        let model = model(["app", "-store", root.path, "-offline", "YES", "-game", "cyberpunk"])
        await model.start()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: user.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: user.path) }
        model.library.setProfile(GameProfile(followed: false), game: "riftbound")
        model.profilesChanged()
        await model.library.flush()
        let problem = try #require(model.library.problem(game: "riftbound"))
        try await until { model.statusNotice == "The change was not saved: \(problem)" }
        #expect(model.library.unsavedProfileNotice == nil)
    }

    /// B1: a sharing notice waiting behind another notice is dropped when the player role goes off; the base stays.
    @MainActor @Test(.timeLimit(.minutes(1))) func aWaitingSharingNoticeIsDroppedWhenThePlayerRoleGoesOff() async throws {
        let model = model(["app", "-store", tempRoot().path, "-offline", "YES", "-game", "riftbound"])
        await model.start()
        model.noticeDuration = .milliseconds(300)
        model.pendingCountChanged(0, game: "riftbound")
        model.pdfEnded("Another notice.")
        model.pendingCountChanged(2, game: "riftbound")
        #expect(model.statusNotice == "Another notice.")
        model.library.setProfile(GameProfile(player: false), game: "riftbound")
        model.profilesChanged()
        try await until { model.statusNotice == nil }
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.statusNotice == nil)
        // The base stays: the same count again says nothing.
        model.library.setProfile(.all, game: "riftbound"); model.profilesChanged()
        model.pendingCountChanged(2, game: "riftbound")
        #expect(model.statusNotice == nil)
    }

    /// B4: a game turned on after the launch's price step failed: its step does not replace that failure.
    @MainActor @Test(.timeLimit(.minutes(1))) func aTurnOnStepKeepsTheLaunchsFailure() async throws {
        let root = tempRoot()
        try writeUserFile(root, "cyberpunk", Self.notFollowed)
        let model = model(["app", "-store", root.path, "-game", "riftbound"], now: { Self.day2 })
        await model.start()
        guard case .failed(let failure) = model.status else { Issue.record("\(model.status)"); return }
        #expect(failure.contains("Prices:"))
        model.library.setProfile(.all, game: "cyberpunk"); model.profilesChanged()
        await model.waitForProfileWork()
        #expect(model.status == .failed(failure))
        #expect(model.catalogSettled(game: "cyberpunk"))
    }

    /// B5: offline, on a new folder, the launch's local scans wait for the answer; "Continue" runs them for the games
    /// chosen (the filter lists and the set index of Riftbound), not for a game not chosen.
    @MainActor @Test(.timeLimit(.minutes(1))) func continueRunsTheLocalScansAnOfflineLaunchLeftOut() async throws {
        let root = tempRoot()
        let filling = fixtureModel(root, CountingFixtures(), ["-game", "riftbound"])
        await filling.start()
        await filling.waitForSetIndexes()
        let paths = AppPaths(root: root)
        for game in ["riftbound", "magic-the-gathering"] {
            try FileManager.default.removeItem(at: paths.facets(game))
            try FileManager.default.removeItem(at: paths.sets(game))
        }
        let model = model(["app", "-store", root.path, "-offline", "YES", "-onboarding", "YES"])
        await model.start()
        #expect(model.onboardingDue)
        await model.finishOnboarding(Self.riftboundOnly)
        await model.waitForProfileWork(); await model.waitForSetIndexes()
        #expect(FileManager.default.fileExists(atPath: paths.facets("riftbound").path))
        #expect(FileManager.default.fileExists(atPath: paths.sets("riftbound").path))
        #expect(!FileManager.default.fileExists(atPath: paths.facets("magic-the-gathering").path))
        #expect(!FileManager.default.fileExists(atPath: paths.sets("magic-the-gathering").path))
    }

    /// C: a game turned on while the launch's sync runs, before its other-games step: that step takes it (one set-list
    /// request), and it is settled at the end.
    @MainActor @Test(.timeLimit(.minutes(1))) func aGameTurnedOnBeforeTheOtherGamesStepIsSyncedOnce() async throws {
        let root = tempRoot()
        try writeUserFile(root, "cyberpunk", Self.notFollowed)
        let network = CountingFixtures(), archive = GatedArchive()
        let model = AppModel(options: .init(arguments: ["app", "-store", root.path, "-game", "riftbound"]),
                             catalogClient: network, archiveClient: archive, fetcher: network, now: { Self.day1 })
        let run = Task { await model.start() }
        while await !archive.called { try await Task.sleep(for: .milliseconds(2)) }
        model.library.setProfile(.all, game: "cyberpunk"); model.profilesChanged()
        #expect(!model.catalogSettled(game: "cyberpunk"))
        await archive.release()
        await run.value
        await model.waitForProfileWork()
        #expect(await network.groups.filter { $0 == 92 }.count == 1)
        #expect(Games.all.allSatisfy { model.catalogSettled(game: $0.id) })
    }

    /// C: a game turned on after the other-games step began: the sync's end runs its step (one set-list request), and it
    /// is settled at the end.
    @MainActor @Test(.timeLimit(.minutes(1))) func aGameTurnedOnDuringTheOtherGamesStepIsSyncedOnce() async throws {
        let root = tempRoot()
        try writeUserFile(root, "cyberpunk", Self.notFollowed)
        let network = GatedGroups(category: 1)
        let model = AppModel(options: .init(arguments: ["app", "-store", root.path, "-game", "riftbound"]),
                             catalogClient: network, archiveClient: network, fetcher: network, now: { Self.day1 })
        let run = Task { await model.start() }
        while await !network.held { try await Task.sleep(for: .milliseconds(2)) }
        model.library.setProfile(.all, game: "cyberpunk"); model.profilesChanged()
        await network.release()
        await run.value
        await model.waitForProfileWork()
        #expect(await network.groups.filter { $0 == 92 }.count == 1)
        #expect(Games.all.allSatisfy { model.catalogSettled(game: $0.id) })
    }

    /// C: a game turned on while the catalog waits for the next UTC day, and one turned on offline: no set-list request,
    /// settled at once.
    @MainActor @Test(.timeLimit(.minutes(1))) func aGameTurnedOnWhileHeldOrOfflineAsksForNothing() async throws {
        let held = tempRoot()
        try preferences(held).set("2026-01-03", forKey: "lastCatalogFetchDay")
        try writeUserFile(held, "cyberpunk", Self.notFollowed)
        let network = CountingFixtures()
        let waiting = fixtureModel(held, network, ["-game", "riftbound"])
        await waiting.start()
        #expect(waiting.catalogWaits)
        waiting.library.setProfile(.all, game: "cyberpunk"); waiting.profilesChanged()
        await waiting.waitForProfileWork()
        #expect(await network.groups.isEmpty)
        #expect(waiting.catalogSettled(game: "cyberpunk"))

        let offline = tempRoot()
        try writeUserFile(offline, "cyberpunk", Self.notFollowed)
        let other = CountingFixtures()
        let model = fixtureModel(offline, other, ["-game", "riftbound", "-offline", "YES"])
        await model.start()
        model.library.setProfile(.all, game: "cyberpunk"); model.profilesChanged()
        await model.waitForProfileWork()
        #expect(await other.groups.isEmpty)
        #expect(model.catalogSettled(game: "cyberpunk"))
    }

    /// G3 at the model's level (final fix C): every game `followed: false` in the files shows every game.
    @MainActor @Test func noGameFollowedShowsEveryGame() async throws {
        let root = tempRoot()
        for game in Games.all { try writeUserFile(root, game.id, Self.notFollowed) }
        let model = model(["app", "-store", root.path, "-offline", "YES", "-game", "cyberpunk"])
        await model.start()
        #expect(model.followedGames.map(\.id) == Games.all.map(\.id))
        #expect(model.gameID == "cyberpunk")
    }
}

/// The fixture network (every game), counting set lists, whose first set-list request of `category` waits until
/// `release()`: a test can act while a catalog step of the other games runs.
private actor GatedGroups: TCGCSVFetching, ArchiveFetching, DataFetching {
    private let inner = CountingFixtures()
    private let category: Int
    private(set) var held = false
    private var waiting: CheckedContinuation<Void, Never>?
    private var released = false

    init(category: Int) { self.category = category }

    var groups: [Int] { get async { await inner.groups } }

    func groups(category: Int) async throws -> Data {
        if category == self.category, !released, !held {
            held = true
            await withCheckedContinuation { waiting = $0 }
        }
        return try await inner.groups(category: category)
    }

    func products(category: Int, group: Int) async throws -> Data { try await inner.products(category: category, group: group) }
    func download(day: String, to file: URL) async throws -> Bool { try await inner.download(day: day, to: file) }
    func data(from url: URL) async throws -> (Data, Int) { try await inner.data(from: url) }

    func release() {
        released = true
        waiting?.resume()
        waiting = nil
    }
}

/// The fixture network (every game) with its requests counted: set lists and sets by category, archives by day, other
/// requests by the URL's last path component.
private actor CountingFixtures {
    private let catalog = FileCatalogClient(directory: fixturesDirectory())
    private let archive = FileArchiveClient(directory: fixturesDirectory())
    private let fetcher = FileFetcher(directory: fixturesDirectory())
    private(set) var groups: [Int] = []
    private(set) var products: [Int] = []
    private(set) var archives: [String] = []
    private(set) var fetches: [String] = []

    func groups(category: Int) async throws -> Data {
        groups.append(category)
        return try await catalog.groups(category: category)
    }

    func products(category: Int, group: Int) async throws -> Data {
        products.append(category)
        return try await catalog.products(category: category, group: group)
    }

    func download(day: String, to file: URL) async throws -> Bool {
        archives.append(day)
        return try await archive.download(day: day, to: file)
    }

    func data(from url: URL) async throws -> (Data, Int) {
        fetches.append(url.lastPathComponent)
        return try await fetcher.data(from: url)
    }
}

extension CountingFixtures: TCGCSVFetching, ArchiveFetching, DataFetching {}

/// An archive client whose first download waits until `release()`: a test can look at the model during the price step.
private actor GatedArchive: ArchiveFetching {
    private(set) var called = false
    private var released = false
    private var waiting: CheckedContinuation<Void, Never>?

    func download(day: String, to file: URL) async throws -> Bool {
        if !called {
            called = true
            if !released { await withCheckedContinuation { waiting = $0 } }
        }
        return false
    }

    func release() {
        released = true
        waiting?.resume()
        waiting = nil
    }
}

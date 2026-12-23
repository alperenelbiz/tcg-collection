import CoreData
import Foundation
import os
import SwiftData

nonisolated struct CardFilter: Sendable, Equatable {
    var groupID: Int?
    var rarity: String?
    var typeFacet: String?
}

nonisolated struct CardSummary: Sendable, Identifiable, Hashable {
    /// The card key: all printings of one card share it.
    let id: String
    let name: String
    /// The printing from the newest set.
    let cover: ProductRecord
    /// Every printing that passed the filter, for the cheapest price.
    let productIDs: [Int]

    var printings: Int { productIDs.count }
}

/// A card of the catalog found by its exact key (`CatalogStore.cards(game:keys:)`): its name and a printing's type.
nonisolated struct CatalogCard: Sendable, Equatable {
    let cardKey: String
    let name: String
    let cardType: String
}

nonisolated struct SetProgress: Sendable, Equatable {
    let total: Int
    let fetched: Int
    let failed: Int
}

/// Why the store file could not be opened (P8).
nonisolated enum StoreOpenFailure: Sendable, Equatable {
    /// Core Data cannot read the file's metadata: it is corrupt or not a database. It is moved aside and the catalog
    /// downloaded again.
    case unreadable
    /// Anything else (a failed migration, a schema this build does not know, a full disk, no permission): the file stays
    /// where it is. The text is the status line: it says what happened and what to do.
    case other(String)
}

/// What `CatalogStore(url:)` throws when it opens no store.
nonisolated enum StoreOpenError: Error {
    /// SwiftData could not open the file. `fileError` is what Core Data threw when it read the file's metadata; nil when
    /// it read them, or when there is no file.
    case cannotOpen(any Error, fileError: (any Error)?)
    /// The file needs a migration and the volume has less than `needed` bytes free for it. The file was not opened.
    case notEnoughSpace(needed: Int)

    /// `error` from opening the store at `url`, with what a metadata read of that file says.
    init(opening url: URL, failedWith error: any Error) {
        self = .cannotOpen(error, fileError: StoreFile.metadata(url)?.failure)
    }
}

/// What `CatalogStore(url:)` did to the file besides opening it.
nonisolated struct StoreOpening: Sendable, Equatable {
    /// How long the migration to the current schema took; nil when the file needed none.
    var migration: Duration?
    /// How long the vacuum after the migration took; nil when there was none (no migration, or it failed: see the log).
    var vacuum: Duration?
}

/// What Core Data says about a store file before anything opens it.
nonisolated enum StoreFile {
    /// The file's metadata, or the error of reading them; nil when there is no file.
    static func metadata(_ url: URL) -> Result<[String: Any], any Error>? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return Result { try NSPersistentStoreCoordinator.metadataForPersistentStore(type: .sqlite, at: url) }
    }

    /// The entity hashes of the current schema, as Core Data writes them into a store's metadata.
    private static let currentHashes = NSManagedObjectModel.makeManagedObjectModel(for: CatalogSchemaCurrent.models)?
        .entityVersionHashesByName

    /// True when the file was written with another schema than the current one: opening it migrates it.
    static func needsMigration(_ metadata: [String: Any]) -> Bool {
        guard let currentHashes else { return false }
        return metadata[NSStoreModelVersionHashesKey] as? [String: Data] != currentHashes
    }

    /// The bytes free for important use on the volume of `url`; nil when the system cannot say.
    static func availableCapacity(_ url: URL) -> Int? {
        let values = try? url.deletingLastPathComponent().resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage.map(Int.init)
    }

    private static let log = Logger(subsystem: "TCGCollection2", category: "catalog-store")

    /// Rebuilds the store file so that the pages a migration freed go back to the volume: the migration copies the
    /// products table, and the store's incremental auto-vacuum is never run (measured: 243 MB became 386 MB, 219.5 MB of
    /// it free). Through Core Data, on the SQLite stack SwiftData uses: `NSSQLiteManualVacuumOption` runs `VACUUM` when
    /// the store is added. With history tracking on, as SwiftData opens the store. Call it only while no container has the
    /// file open. Returns the time it took; nil when it failed, which is logged and changes nothing else.
    static func vacuum(_ url: URL) -> Duration? {
        let clock = ContinuousClock(), start = clock.now
        guard let model = NSManagedObjectModel.makeManagedObjectModel(for: CatalogSchemaCurrent.models) else {
            log.error("The catalog store was not vacuumed: no model for the current schema.")
            return nil
        }
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        do {
            let store = try coordinator.addPersistentStore(
                type: .sqlite, at: url, options: [NSSQLiteManualVacuumOption: true, NSPersistentHistoryTrackingKey: true])
            try coordinator.remove(store)
            return clock.now - start
        } catch {
            log.error("The catalog store was not vacuumed after its migration: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    /// The free space a migration of the file at `url` needs: twice the file (the migration copies the products table
    /// through the -wal) and 100 MB.
    static func spaceForMigration(_ url: URL) -> Int {
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        return 2 * size + 100_000_000
    }
}

private extension Result {
    /// The error of a failed result; nil for a success.
    nonisolated var failure: Failure? {
        if case .failure(let error) = self { error } else { nil }
    }
}

/// Runs every job of one `CatalogStore` on that store's own serial queue.
/// SwiftData's `DefaultSerialModelExecutor` (what `@ModelActor` uses) runs a job on the thread that
/// calls the store, so a view's call ran on the main thread and froze the window (Task 10 report).
nonisolated final class CatalogExecutor: SerialModelExecutor, @unchecked Sendable {
    // Unchecked: `context` is made and used only on `queue`, where every job of the store runs.
    private let container: ModelContainer
    private let queue = DispatchSerialQueue(label: "CatalogStore", qos: .userInitiated)
    private var context: ModelContext?

    init(modelContainer: ModelContainer) {
        container = modelContainer
    }

    /// Made on first use, on the queue, so no part of it belongs to the thread that made the store.
    var modelContext: ModelContext {
        dispatchPrecondition(condition: .onQueue(queue))
        if let context { return context }
        let made = ModelContext(container)
        context = made
        return made
    }

    func enqueue(_ job: consuming ExecutorJob) {
        let job = UnownedJob(job)
        let executor = asUnownedSerialExecutor()
        queue.async { job.runSynchronously(on: executor) }
    }

    func asUnownedSerialExecutor() -> UnownedSerialExecutor {
        UnownedSerialExecutor(ordinary: self)
    }

    func checkIsolated() {
        dispatchPrecondition(condition: .onQueue(queue))
    }
}

/// The catalog in SwiftData. A `ModelActor` written by hand (not `@ModelActor`) so that it can use
/// `CatalogExecutor`: its work never runs on the caller's thread.
actor CatalogStore: ModelActor {
    nonisolated let modelContainer: ModelContainer
    nonisolated let modelExecutor: any ModelExecutor
    private nonisolated let executor: CatalogExecutor
    /// What `init(url:)` did to the file: a migration and the vacuum after it. Empty for a store made on a container.
    nonisolated let opening: StoreOpening

    nonisolated var unownedExecutor: UnownedSerialExecutor { executor.asUnownedSerialExecutor() }

    /// A store on an existing container: the reader of `AppModel` shares the writer's container.
    init(modelContainer: ModelContainer, opening: StoreOpening = StoreOpening()) {
        let executor = CatalogExecutor(modelContainer: modelContainer)
        self.executor = executor
        modelExecutor = executor
        self.modelContainer = modelContainer
        self.opening = opening
    }

    /// Opens the store file at `url` with the current schema, and migrates a store of an older version first. A
    /// migration needs free space (`StoreFile.spaceForMigration`); `availableCapacity` says how much the volume has.
    /// What it throws is judged by `classify(_:)`.
    init(url: URL, availableCapacity: (URL) -> Int? = StoreFile.availableCapacity) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let metadata = StoreFile.metadata(url)
        var migrates = false
        if case .success(let values)? = metadata, StoreFile.needsMigration(values) {
            // Not opened at all: a migration that runs out of space fails half way, and the file is kept anyway.
            let needed = StoreFile.spaceForMigration(url)
            if let available = availableCapacity(url), available < needed { throw StoreOpenError.notEnoughSpace(needed: needed) }
            migrates = true
        }
        let schema = Schema(versionedSchema: CatalogSchemaCurrent.self)
        func open() throws -> ModelContainer {
            do {
                return try ModelContainer(for: schema, migrationPlan: CatalogMigrationPlan.self,
                                          configurations: ModelConfiguration(schema: schema, url: url))
            } catch {
                throw StoreOpenError.cannotOpen(error, fileError: metadata?.failure)
            }
        }
        var opening = StoreOpening()
        if migrates {
            // The migration on a container of its own, released at once, so the store file is closed after it.
            let clock = ContinuousClock(), start = clock.now
            try autoreleasepool { _ = try open() }
            opening.migration = clock.now - start
            opening.vacuum = StoreFile.vacuum(url)
        }
        self.init(modelContainer: try open(), opening: opening)
    }

    /// An empty store that lives in memory only: the last fallback when no store file can be opened. It needs no disk.
    static func inMemory() throws -> CatalogStore {
        let schema = Schema(versionedSchema: CatalogSchemaCurrent.self)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return CatalogStore(modelContainer: try ModelContainer(for: schema, configurations: configuration))
    }

    // MARK: Sets

    /// Adds new sets and updates the others. A set keeps its `fetchedAt` and `failed`.
    func upsertSets(_ sets: [SetRecord]) throws {
        var existing: [Int: CatalogSet] = [:]
        for row in try modelContext.fetch(FetchDescriptor<CatalogSet>()) { existing[row.groupID] = row }
        for record in sets {
            if let row = existing[record.groupID] {
                row.gameID = record.gameID
                row.name = record.name
                row.abbreviation = record.abbreviation
                row.publishedOn = record.publishedOn
            } else {
                // A set with no products yet has nothing stored under older rules.
                modelContext.insert(CatalogSet(groupID: record.groupID, gameID: record.gameID, name: record.name,
                                               abbreviation: record.abbreviation, publishedOn: record.publishedOn,
                                               rulesVersion: CatalogRules.version))
            }
        }
        try modelContext.save()
    }

    /// Replaces the products of one set in one transaction and records the date and the current rules version on the
    /// set. A set row that does not exist yet is created (with an empty name) from the game of the first product;
    /// `upsertSets` fills it later.
    func replaceProducts(of groupID: Int, with products: [ProductRecord], at date: Date) throws {
        try modelContext.delete(model: CatalogProduct.self, where: #Predicate { $0.groupID == groupID })
        for product in products { modelContext.insert(CatalogProduct(product)) }
        if let row = try setRow(groupID) {
            row.fetchedAt = date
            row.failed = false
            row.rulesVersion = CatalogRules.version
        } else if let game = products.first?.gameID {
            modelContext.insert(CatalogSet(groupID: groupID, gameID: game, name: "", abbreviation: "",
                                           publishedOn: nil, fetchedAt: date, rulesVersion: CatalogRules.version))
        }
        try modelContext.save()
    }

    /// Removes the set rows and the products of these sets. A group id the store does not hold is ignored.
    /// Returns how many set rows it removed.
    @discardableResult
    func removeSets(_ groupIDs: [Int]) throws -> Int {
        var removed = 0
        for groupID in groupIDs {
            if try setRow(groupID) != nil { removed += 1 }
            try modelContext.delete(model: CatalogProduct.self, where: #Predicate { $0.groupID == groupID })
            try modelContext.delete(model: CatalogSet.self, where: #Predicate { $0.groupID == groupID })
        }
        try modelContext.save()
        return removed
    }

    /// Deletes the change history of the store. Nothing reads it; a full re-fetch writes about 12 MB of it (B12).
    func deleteHistory() throws {
        try modelContext.deleteHistory(HistoryDescriptor<DefaultHistoryTransaction>())
    }

    /// Sets `failed`; an existing `fetchedAt` stays.
    func markFailed(_ groupID: Int) throws {
        guard let row = try setRow(groupID) else { return }
        row.failed = true
        try modelContext.save()
    }

    func sets(game: String) throws -> [SetRecord] {
        try setRows(game: game)
            .sorted { ($0.publishedOn ?? .distantPast, $1.name) > ($1.publishedOn ?? .distantPast, $0.name) }
            .map { SetRecord(groupID: $0.groupID, gameID: $0.gameID, name: $0.name,
                             abbreviation: $0.abbreviation, publishedOn: $0.publishedOn) }
    }

    func fetchDates(game: String) throws -> [Int: Date] {
        var dates: [Int: Date] = [:]
        for row in try setRows(game: game) { if let date = row.fetchedAt { dates[row.groupID] = date } }
        return dates
    }

    /// The rules version of every set of the game (group id: version).
    func rulesVersions(game: String) throws -> [Int: Int] {
        Dictionary(try setRows(game: game).map { ($0.groupID, $0.rulesVersion) }, uniquingKeysWith: { first, _ in first })
    }

    /// True when a set of any game has a fetch date.
    func anySetFetched() throws -> Bool {
        var descriptor = FetchDescriptor<CatalogSet>(predicate: #Predicate { $0.fetchedAt != nil })
        descriptor.fetchLimit = 1
        return try modelContext.fetchCount(descriptor) > 0
    }

    func progress(game: String) throws -> SetProgress {
        let rows = try setRows(game: game)
        return SetProgress(total: rows.count, fetched: rows.filter { $0.fetchedAt != nil }.count,
                           failed: rows.filter(\.failed).count)
    }

    // MARK: Search

    /// Cards that match every word of `text`, sorted by card key (the folded name), `limit` cards at most.
    /// A card's printings are only those that pass `filter`.
    /// `batchSize` is how many products one fetch reads; search stops reading once it has `limit` complete cards.
    ///
    /// The words are matched in the card key, not in `searchKey`: both hold `CardName.searchKey(cardName)` (`ProductParser`
    /// and `CatalogProduct.init`), and only the card key is in the `(gameID, cardKey)` index that gives the order. SQLite
    /// then tests each index entry without reading its row from the table; with `searchKey` it read one row per entry,
    /// and a rare word read most of the game (phase 2B task 8: Magic "dragon" 240 ms).
    func search(game: String, text: String, filter: CardFilter, limit: Int, batchSize: Int = 400) throws -> [CardSummary] {
        guard limit > 0, batchSize > 0 else { return [] }
        let words = CardName.searchKey(text).split(separator: " ").map(String.init)
        let first = words.first ?? ""
        let others = Array(words.dropFirst())
        let useGroup = filter.groupID != nil, group = filter.groupID ?? 0
        let useRarity = filter.rarity != nil, rarity = filter.rarity ?? ""
        let facetText = filter.typeFacet.map { "|\($0)|" }
        let useFacet = facetText != nil, facet = facetText ?? ""

        // A batch starts after the last row of the one before, by key, not at an offset: the writer commits between
        // two batches, and rows it inserts before an offset would push rows already read into the next batch.
        // The key sort is `.lexical`, the order of `>` in the predicate. The default for a String
        // (`.localizedStandard`) puts "card 2" before "card 10", and the next batch would then skip "card 10".
        // `cardKey >= lastKey` is said on its own so that SQLite starts the batch at that key in the index. Core Data binds
        // `lastKey` once per use, and from `cardKey > ? OR (cardKey = ? AND …)` alone SQLite cannot tell that the two are
        // one value: every batch read the game's index again from its first key.
        func batch(after last: (key: String, id: Int)?) throws -> [CatalogProduct] {
            let paging = last != nil, lastKey = last?.key ?? "", lastID = last?.id ?? 0
            var descriptor = FetchDescriptor<CatalogProduct>(
                predicate: #Predicate {
                    $0.gameID == game
                        && (first == "" || $0.cardKey.contains(first))
                        && (!useGroup || $0.groupID == group)
                        && (!useRarity || $0.rarity == rarity)
                        && (!useFacet || $0.facetText.contains(facet))
                        && (!paging || ($0.cardKey >= lastKey && ($0.cardKey > lastKey || $0.productID > lastID)))
                },
                sortBy: [SortDescriptor(\.cardKey, comparator: .lexical), SortDescriptor(\.productID)])
            descriptor.fetchLimit = batchSize
            return try modelContext.fetch(descriptor)
        }

        let publishDates = Dictionary(
            try setRows(game: game).compactMap { row in row.publishedOn.map { (row.groupID, $0) } },
            uniquingKeysWith: { first, _ in first })

        var cards: [CardSummary] = []
        var currentKey = ""
        var currentPrintings: [ProductRecord] = []
        var last: (key: String, id: Int)?
        func closeCard() {
            guard let cover = currentPrintings.max(by: { Self.older($0, than: $1, dates: publishDates) }) else { return }
            cards.append(CardSummary(id: currentKey, name: cover.cardName, cover: cover,
                                     productIDs: currentPrintings.map(\.productID)))
            currentPrintings = []
        }
        scan: while true {
            let batch = try batch(after: last)
            for product in batch {
                if !others.allSatisfy({ product.cardKey.contains($0) }) { continue }
                if product.cardKey != currentKey {
                    closeCard()
                    if cards.count == limit { break scan }
                    currentKey = product.cardKey
                }
                currentPrintings.append(product.record)
            }
            guard batch.count == batchSize, let end = batch.last else { break }
            last = (end.cardKey, end.productID)
        }
        if cards.count < limit { closeCard() }
        return cards
    }

    /// Every printing of one card, newest set first.
    func printings(game: String, cardKey: String) throws -> [ProductRecord] {
        let rows = try modelContext.fetch(FetchDescriptor<CatalogProduct>(
            predicate: #Predicate { $0.gameID == game && $0.cardKey == cardKey }))
        let dates = Dictionary(
            try setRows(game: game).compactMap { row in row.publishedOn.map { (row.groupID, $0) } },
            uniquingKeysWith: { first, _ in first })
        return rows.map(\.record).sorted { Self.older($1, than: $0, dates: dates) }
    }

    /// The printings of many cards of `game` at once (Wanted), by card key, each card's newest set first as
    /// `printings(game:cardKey:)` gives them. A key the store has no product of the game for is left out. Read in batches
    /// of 500 keys through the `(gameID, cardKey)` index, so a long list never builds one huge `IN` list.
    func printings(game: String, cardKeys: [String]) throws -> [String: [ProductRecord]] {
        let unique = Array(Set(cardKeys))
        guard !unique.isEmpty else { return [:] }
        var found: [String: [ProductRecord]] = [:]
        for start in stride(from: 0, to: unique.count, by: 500) {
            let batch = Array(unique[start..<min(start + 500, unique.count)])
            for row in try modelContext.fetch(FetchDescriptor<CatalogProduct>(
                predicate: #Predicate { $0.gameID == game && batch.contains($0.cardKey) })) {
                found[row.cardKey, default: []].append(row.record)
            }
        }
        let dates = Dictionary(
            try setRows(game: game).compactMap { row in row.publishedOn.map { (row.groupID, $0) } },
            uniquingKeysWith: { first, _ in first })
        return found.mapValues { $0.sorted { Self.older($1, than: $0, dates: dates) } }
    }

    /// The cards of `game` with these exact card keys (a paste's names), by key: the card's name and type from its first
    /// printing with a card type, newest set first, else from its newest printing (`CardKinds.decidingPrinting`, the printing every deck place takes a kind from).
    /// A key the store has no product of the game for is left out. In batches of 500 keys (`printings(game:cardKeys:)`).
    func cards(game: String, keys: [String]) throws -> [String: CatalogCard] {
        try printings(game: game, cardKeys: keys).compactMapValues { printings in
            CardKinds.decidingPrinting(printings).map {
                CatalogCard(cardKey: CardName.searchKey($0.cardName), name: $0.cardName, cardType: $0.cardType)
            }
        }
    }

    /// Every card of `game` once, as (card key, a printing's card name), by key: what a paste ranks its unknown names
    /// against (`DeckPaste.NameIndex`). Only the keys in `(after, through]` (no upper end when `through` is nil): a scan
    /// of the game's `(gameID, cardKey)` index in pages of `pageSize` rows, each starting after the last key read. A long
    /// scan: run it on a throwaway store on the container (`CatalogStore(modelContainer:)`), never on `reader` or the
    /// writer. Cancellation stops it between pages.
    ///
    /// SwiftData reads every column of each row (`propertiesToFetch` does not narrow the SQL, seen with
    /// `-com.apple.CoreData.SQLDebug 1`): the time goes into making the row objects, not into SQLite (final fix B1).
    func cardNames(game: String, after low: String = "", through high: String? = nil,
                   pageSize: Int = 2_000) throws -> [(cardKey: String, name: String)] {
        var names: [(cardKey: String, name: String)] = []
        var last = low
        while true {
            try Task.checkCancellation()
            let after = last
            var descriptor: FetchDescriptor<CatalogProduct>
            if let high {
                descriptor = FetchDescriptor(predicate: #Predicate { $0.gameID == game && $0.cardKey > after && $0.cardKey <= high },
                                             sortBy: [SortDescriptor(\.cardKey, comparator: .lexical)])
            } else {
                descriptor = FetchDescriptor(predicate: #Predicate { $0.gameID == game && $0.cardKey > after },
                                             sortBy: [SortDescriptor(\.cardKey, comparator: .lexical)])
            }
            descriptor.fetchLimit = max(pageSize, 1)
            descriptor.propertiesToFetch = [\.cardKey, \.cardName]
            let page = try modelContext.fetch(descriptor)
            for row in page where row.cardKey != names.last?.cardKey { names.append((row.cardKey, row.cardName)) }
            guard page.count == descriptor.fetchLimit, let end = page.last else { break }
            last = end.cardKey
        }
        return names
    }

    /// The upper ends of the key ranges `cardNames(game:container:)` reads at once (four ranges of about equal size for
    /// English card names).
    nonisolated static let nameRangeEnds = ["e", "k", "r"]

    /// `cardNames(game:)` in four key ranges at once, each on a throwaway store of its own on `container` (its own
    /// context and queue), joined in key order: the row objects are made on four cores. Measured on a copy of the real
    /// catalog (Debug, Magic, 117,536 printings, 44,314 names): 1.8 s in one read, 0.8 s in four (final fix B1).
    /// Cancellation stops every range.
    nonisolated static func cardNames(game: String, container: ModelContainer) async throws -> [(cardKey: String, name: String)] {
        let lows = [""] + nameRangeEnds
        let highs: [String?] = nameRangeEnds + [nil]
        return try await withThrowingTaskGroup(of: (Int, [(cardKey: String, name: String)]).self) { group in
            for (i, low) in lows.enumerated() {
                let high = highs[i]
                group.addTask { (i, try await CatalogStore(modelContainer: container).cardNames(game: game, after: low, through: high)) }
            }
            var parts = Array(repeating: [(cardKey: String, name: String)](), count: lows.count)
            for try await (i, part) in group { parts[i] = part }
            return parts.flatMap { $0 }
        }
    }

    func product(_ productID: Int) throws -> ProductRecord? {
        var descriptor = FetchDescriptor<CatalogProduct>(predicate: #Predicate { $0.productID == productID })
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first?.record
    }

    /// True when the store has at least one product of `game` (a set fetched without a card gives none).
    func hasProducts(game: String) throws -> Bool {
        var descriptor = FetchDescriptor<CatalogProduct>(predicate: #Predicate { $0.gameID == game })
        descriptor.fetchLimit = 1
        return try modelContext.fetchCount(descriptor) > 0
    }

    /// The products of `game` with these ids, by id; an id the store does not hold for that game is left out (a row whose
    /// id belongs to another game is then an unknown printing, not a card of the wrong game). Read in batches of 500 ids,
    /// so a collection of thousands of rows never builds one huge `IN` list.
    ///
    /// The game is checked here, not in the query: with `gameID == game` in it, SQLite walked the game's whole
    /// `(gameID, cardKey)` index for each batch instead of looking the ids up in the product id index (phase 2B task 8:
    /// 571 ms for 2,000 Magic ids).
    func products(ids: [Int], game: String) throws -> [Int: ProductRecord] {
        let unique = Array(Set(ids))
        var found: [Int: ProductRecord] = [:]
        for start in stride(from: 0, to: unique.count, by: 500) {
            let batch = Array(unique[start..<min(start + 500, unique.count)])
            for row in try modelContext.fetch(FetchDescriptor<CatalogProduct>(predicate: #Predicate { batch.contains($0.productID) }))
            where row.gameID == game {
                found[row.productID] = row.record
            }
        }
        return found
    }

    /// The products of one set, in card-number order.
    func products(set groupID: Int, game: String) throws -> [ProductRecord] {
        let rows = try modelContext.fetch(FetchDescriptor<CatalogProduct>(predicate: #Predicate { $0.groupID == groupID }))
            .filter { $0.gameID == game }.map(\.record)
        let byID = Dictionary(rows.map { ($0.productID, $0) }, uniquingKeysWith: { first, _ in first })
        return SetOrder.sorted(byID.values.map { ($0.number, $0.name, $0.productID) }).compactMap { byID[$0] }
    }

    /// The Rarity and Type menu values of a game: one scan of its products. Both lists are sorted, except for a game
    /// with a `facetOrder`: its types are only those, in that order (Magic: the current card types; rows not fetched
    /// again after rule 2 still carry old words).
    func facetLists(game: String) throws -> FacetLists {
        let rarities = Set(try distinct(game: game) { [$0.rarity] })
        let facets = Set(try distinct(game: game) { $0.typeFacets })
        let types = Games.game(game)?.facetOrder.map { $0.filter(facets.contains) } ?? facets.sorted()
        return FacetLists(rarities: rarities.sorted(), types: types)
    }

    #if DEBUG
    /// Test only: called with the game where the scan's merge starts (it records the thread).
    nonisolated(unsafe) static var setIndexMergeHook: (@Sendable (String) -> Void)?
    #endif

    /// The set index's rows of `game` whose card key is in `(after, through]` (nil: no end on that side, so `""` is in the
    /// first range): one read of the `(gameID, cardKey)` index's range, no sort, no paging. A part of
    /// `setIndex(game:container:)`; run it on a throwaway store on the container, never on `reader` or the writer.
    func setIndexRows(game: String, after low: String?, through high: String?) throws -> [SetIndexRow] {
        let predicate: Predicate<CatalogProduct>
        switch (low, high) {
        case let (low?, high?): predicate = #Predicate { $0.gameID == game && $0.cardKey > low && $0.cardKey <= high }
        case let (low?, nil): predicate = #Predicate { $0.gameID == game && $0.cardKey > low }
        case let (nil, high?): predicate = #Predicate { $0.gameID == game && $0.cardKey <= high }
        case (nil, nil): predicate = #Predicate { $0.gameID == game }
        }
        var descriptor = FetchDescriptor<CatalogProduct>(predicate: predicate)
        descriptor.propertiesToFetch = [\.productID, \.groupID, \.number, \.name]
        return try modelContext.fetch(descriptor).map {
            SetIndexRow(groupID: $0.groupID, number: $0.number, name: $0.name, productID: $0.productID)
        }
    }

    /// The set index of a game (F3, F4): its products read in four card-key ranges at once (`nameRangeEnds`, as
    /// `cardNames(game:container:)`), each on a throwaway store of its own on `container` (its own context and queue),
    /// keeping only the set, number, name and id of each row; then each set's products in card-number order
    /// (`SetOrder.sorted`: each row's order key made once). A set without a product is not in it. Cancellation stops it
    /// after the running reads.
    ///
    /// Phase 4A final fix A2: the paged read by product id it replaces (`gameID == ? AND productID > ? ORDER BY productID
    /// LIMIT 2000`) had no index that orders by product id within a game: SQLite walked the game's `(gameID, cardKey)`
    /// index and sorted the rest of the game in a temporary B-tree for every page (`EXPLAIN QUERY PLAN`; about 0.13 s a
    /// page, 59 pages for Magic). A key range is one walk of that index, without a sort.
    ///
    /// `@concurrent`: with approachable concurrency a plain `nonisolated async` function runs on its caller's actor, and
    /// the model calls it from the main actor; the merge and the sort must not run there (final fix follow-up).
    @concurrent nonisolated static func setIndex(game: String, container: ModelContainer) async throws -> SetIndex {
        let ends = nameRangeEnds.map { Optional($0) }
        let lows: [String?] = [nil] + ends, highs: [String?] = ends + [nil]
        let rows = try await withThrowingTaskGroup(of: [SetIndexRow].self) { group in
            for (low, high) in zip(lows, highs) {
                group.addTask { try await CatalogStore(modelContainer: container).setIndexRows(game: game, after: low, through: high) }
            }
            var all: [SetIndexRow] = []
            for try await part in group { all += part }
            return all
        }
        try Task.checkCancellation()
        #if DEBUG
        setIndexMergeHook?(game)
        #endif
        var bySet: [Int: [(number: String, name: String, id: Int)]] = [:]
        for row in rows { bySet[row.groupID, default: []].append((row.number, row.name, row.productID)) }
        return SetIndex(sets: bySet.mapValues(SetOrder.sorted))
    }

    /// One scan each: kept for the catalog report; the views read `facetLists`.
    func rarities(game: String) throws -> [String] {
        try distinct(game: game) { [$0.rarity] }
    }

    func typeFacets(game: String) throws -> [String] {
        try distinct(game: game) { $0.typeFacets }
    }

    func eraseAll() throws {
        try modelContext.delete(model: CatalogProduct.self)
        try modelContext.delete(model: CatalogSet.self)
        try modelContext.save()
    }

    // MARK: Helpers

    private func setRow(_ groupID: Int) throws -> CatalogSet? {
        var descriptor = FetchDescriptor<CatalogSet>(predicate: #Predicate { $0.groupID == groupID })
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }

    private func setRows(game: String) throws -> [CatalogSet] {
        try modelContext.fetch(FetchDescriptor<CatalogSet>(predicate: #Predicate { $0.gameID == game }))
    }

    /// True when `a` comes from an older set than `b` (a missing set date counts as oldest; ties by product id).
    private static func older(_ a: ProductRecord, than b: ProductRecord, dates: [Int: Date]) -> Bool {
        let da = dates[a.groupID] ?? .distantPast, db = dates[b.groupID] ?? .distantPast
        return da != db ? da < db : a.productID < b.productID
    }

    /// Distinct values of one product property, sorted. Reads only the needed property of each product.
    private func distinct(game: String, _ values: (CatalogProduct) -> [String]) throws -> [String] {
        var seen = Set<String>()
        var descriptor = FetchDescriptor<CatalogProduct>(predicate: #Predicate { $0.gameID == game })
        descriptor.propertiesToFetch = [\.rarity, \.facetText]
        for row in try modelContext.fetch(descriptor) {
            for value in values(row) where !value.isEmpty { seen.insert(value) }
        }
        return seen.sorted()
    }
}

// MARK: - Open errors (P8)

extension CatalogStore {
    /// SQLite primary result codes of a file that is bad in itself: SQLITE_CORRUPT, SQLITE_NOTADB.
    private nonisolated static let badFileSQLiteCodes: Set<Int> = [11, 26]
    /// Core Data codes of a migration that failed: NSPersistentStoreIncompatibleVersionHashError, NSMigrationError,
    /// NSMigrationMissingSourceModelError, NSMigrationMissingMappingModelError.
    private nonisolated static let migrationCocoaCodes: Set<Int> = [134100, 134110, 134130, 134140]

    /// `.unreadable` only for a file that is corrupt or not a database (SQLite 11 or 26). For what `init(url:)` throws,
    /// the metadata read of the file decides: a file whose metadata Core Data reads is always kept, whatever stopped the
    /// open (a failed migration, an unknown schema, no space, no permission). Any other error is judged by its causes.
    nonisolated static func classify(_ error: any Error) -> StoreOpenFailure {
        switch error as? StoreOpenError {
        case .cannotOpen(let openError, let fileError)?:
            if let fileError, causes(of: fileError).contains(where: isBadFile) { return .unreadable }
            return .other(statusText(openError))
        case .notEnoughSpace(let needed)?:
            return .other(StatusText.notEnoughSpace(megabytes: Int((Double(needed) / 1_000_000).rounded(.up))))
        case nil:
            break
        }
        return causes(of: error).contains(where: isBadFile) ? .unreadable : .other(statusText(error))
    }

    /// The text of the outermost cause that is not SwiftData's own: a `SwiftDataError` reads "SwiftData.SwiftDataError
    /// error 1" whatever happened.
    nonisolated static func reason(_ error: any Error) -> String {
        (causes(of: error).first { !($0 is SwiftDataError) } ?? error).localizedDescription
    }

    /// The status line for a store that is kept: what happened, and what the person can do.
    private nonisolated static func statusText(_ error: any Error) -> String {
        let causes = causes(of: error)
        if causes.contains(where: { ($0 as? SwiftDataError) == .unknownDataStoreSchema }) {
            return StatusText.storeFromNewerVersion
        }
        if causes.contains(where: { ($0 as NSError).domain == NSCocoaErrorDomain && migrationCocoaCodes.contains(($0 as NSError).code) }) {
            return StatusText.storeNotUpdated(reason(error))
        }
        return StatusText.storeCannotOpen(reason(error))
    }

    private nonisolated static func isBadFile(_ error: any Error) -> Bool {
        let error = error as NSError
        // An extended SQLite code keeps the primary code in its low byte (SQLITE_READONLY_DIRECTORY is 1544 = 8 + 6 << 8).
        func bad(_ code: Int) -> Bool { badFileSQLiteCodes.contains(code & 0xFF) }
        if error.domain == NSSQLiteErrorDomain, bad(error.code) { return true }
        // Core Data also puts an SQLite code in the user info of a Cocoa error (seen: 256 with 1544 for a read-only folder).
        if let code = error.userInfo[NSSQLiteErrorDomain] as? Int, bad(code) { return true }
        return false
    }

    /// The error, the Core Data error that a `SwiftDataError` keeps, and every underlying error, depth first.
    private nonisolated static func causes(of error: any Error) -> [any Error] {
        var found = [error]
        if let wrapped = wrappedCocoaError(error) { found += causes(of: wrapped) }
        for underlying in (error as NSError).underlyingErrors { found += causes(of: underlying) }
        return found
    }

    /// SwiftData keeps the Core Data error that stopped a container in `_underlyingCocoaError`, which it does not make
    /// public (seen on macOS 27). Only the status text uses it (a failed migration, the reason in brackets); nil when the
    /// error has none, or when a later SwiftData no longer has that property.
    private nonisolated static func wrappedCocoaError(_ error: any Error) -> (any Error)? {
        guard error is SwiftDataError else { return nil }
        return Mirror(reflecting: error).children.first { $0.label == "_underlyingCocoaError" }?.value as? any Error
    }
}

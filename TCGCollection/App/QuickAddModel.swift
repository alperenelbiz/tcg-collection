import Foundation
import Observation

/// A card Quick Add found: Enter adds this printing.
nonisolated struct QuickAddMatch: Identifiable, Equatable, Sendable {
    /// The row's own, also after another printing was picked.
    let id: Int
    var product: ProductRecord
    /// The printings to pick from, where the row stands for a card; empty where it is one printing.
    var printings: [ProductRecord] = []
    /// Typed as `30f`.
    var wantsFoil = false
}

/// What Quick Add says to one text.
nonisolated struct QuickAddAnswer: Equatable, Sendable {
    let text: String
    var matches: [QuickAddMatch] = []
    /// Enter goes into the matches first: the text does not name one of them for sure.
    var needsChoice = false
    var message: String?
    /// Found by its name, not by its number.
    var isByName = false
}

/// Adding cards to the collection by typing their numbers or names (efficiency step 3). One for the app: the panel
/// beside each of the Mac's lists shows the same, and so does the iPhone's sheet.
///
/// The answer always belongs to the text on screen: a number is looked up at once in the set's cards in memory; a name is
/// searched off the main thread, and an answer that a newer text overtook is dropped. Enter before the answer waits for it.
@Observable
final class QuickAddModel {
    private let library: UserLibrary
    private let prices: PriceTable
    private let reader: CatalogStore
    private let defaults: UserDefaults
    /// The game's catalog has everything it gets in this run (`AppModel.catalogSettled`).
    private let settled: (String) -> Bool
    private let version: () -> Int
    /// The sets with cards, when that is known (`SetIndex`).
    private let setsWithCards: (String) -> Set<Int>?
    /// Also what a deck's search ranks its names with.
    let names: QuickAddSearch

    init(library: UserLibrary, prices: PriceTable, reader: CatalogStore, defaults: UserDefaults,
         settled: @escaping (String) -> Bool, version: @escaping () -> Int,
         setsWithCards: @escaping (String) -> Set<Int>? = { _ in nil }) {
        self.library = library
        self.prices = prices
        self.reader = reader
        self.defaults = defaults
        self.settled = settled
        self.version = version
        self.setsWithCards = setsWithCards
        names = QuickAddSearch(reader: reader)
    }

    // MARK: The game and its catalog

    struct ReadKey: Equatable {
        let game: String
        let version: Int
        let settled: Bool
    }

    private enum Catalog { case ready, empty, failed }

    private(set) var game = ""
    private var catalog: Catalog?
    private var allSets: [SetRecord] = [] {
        didSet { setsByID = Dictionary(allSets.map { ($0.groupID, $0) }, uniquingKeysWith: { first, _ in first }) }
    }
    private var setsByID: [Int: SetRecord] = [:]
    @ObservationIgnored private var readKey: ReadKey?

    /// What `read` depends on: a view reads again when it changes.
    func key(game: String) -> ReadKey { ReadKey(game: game, version: version(), settled: settled(game)) }

    /// Reads the game's sets, and the cards of the set used last. Once per key; another game starts afresh. A newer
    /// catalog of the same game (also when only another game's cards changed) leaves the cards of the set, the answer and
    /// the marked match in place until the new ones are read.
    func read(game: String) async {
        let key = key(game: game)
        if self.game != game {
            close()
            self.game = game
            catalog = nil
            allSets = []
            groupID = nil
            cards = nil
            readKey = nil
        }
        guard key.settled, key != readKey else { return }
        let isFirst = readKey == nil
        do {
            #if DEBUG
            try beforeCatalogRead?()
            #endif
            let found = try await reader.sets(game: game), hasCards = try await reader.hasProducts(game: game)
            guard !Task.isCancelled, key == self.key(game: self.game) else { return }
            readKey = key
            allSets = found
            catalog = hasCards ? .ready : .empty
        } catch {
            guard !Task.isCancelled, key == self.key(game: self.game) else { return }
            catalog = .failed
            return
        }
        // The first name does not wait for them then. Not at every newer catalog: a search reads them again.
        if isFirst, catalog == .ready { names.warm(game: game, version: key.version) }
        let old = groupID
        if groupID.flatMap({ setsByID[$0] }) == nil { groupID = recent.first { setsByID[$0] != nil } }
        readCards(keeping: old == groupID)
    }

    /// The last read of the catalog failed.
    var canRetry: Bool { catalog == .failed || cardsFailed }

    func retry() async {
        guard canRetry else { return }
        if catalog == .failed {
            readKey = nil
            await read(game: game)
        } else {
            readCards()
        }
    }

    #if DEBUG
    /// Test only: throws in place of a catalog that cannot be read.
    @ObservationIgnored var beforeCatalogRead: (() throws -> Void)?
    #endif

    /// Why nothing can be added now; nil when it can.
    var off: String? {
        if let locked = library.countsLocked(game: game) { return locked }
        guard settled(game) else { return "The catalog is being updated. Cards can be added when the update is done." }
        return switch catalog {
        case .empty: "The catalog is empty. Cards can be added when it has some."
        case .failed: "The catalog could not be read."
        case .ready, nil: nil
        }
    }

    // MARK: The set

    private(set) var groupID: Int?
    private var cards: QuickAddCards?
    private var cardsFailed = false
    @ObservationIgnored private var cardsTask: Task<Void, Never>?

    /// The sets a text in the Set field finds; the ones used last come first without a text.
    func sets(matching text: String) -> [SetRecord] {
        let known = setsWithCards(game), recent = recent
        let sets = known.map { known in allSets.filter { known.contains($0.groupID) || recent.contains($0.groupID) } } ?? allSets
        return QuickAddSets.filtered(sets, text: text, recent: recent)
    }

    var set: SetRecord? { groupID.flatMap { setsByID[$0] } }

    /// The sets used last, newest first: a preference of this device.
    private(set) var recent: [Int] {
        get {
            access(keyPath: \.recent)
            return defaults.array(forKey: Self.recentKey(game)) as? [Int] ?? []
        }
        set { withMutation(keyPath: \.recent) { defaults.set(newValue, forKey: Self.recentKey(game)) } }
    }

    static func recentKey(_ game: String) -> String { "quickAddSets-\(game)" }

    func choose(set id: Int) {
        guard !game.isEmpty else { return }
        recent = QuickAddSets.using(id, recent: recent)
        guard id != groupID || cardsFailed else { return }
        // It was pressed for the old set's card.
        if id != groupID { enterWaits = false }
        groupID = id
        readCards()
    }

    /// Reads the set's cards, then answers the text again, and the Enter that waited for it. `keeping`: the cards in memory
    /// are the set's own, of an older catalog, and go on answering meanwhile.
    private func readCards(keeping: Bool = false) {
        cardsTask?.cancel()
        cardsFailed = false
        if !keeping {
            cards = nil
            answerAgain(keeping: false)
        } else if cards == nil {
            answerAgain(keeping: true)
        }
        guard let id = groupID else { return }
        let game = game, reader = reader
        cardsTask = Task {
            #if DEBUG
            let fails = (try? beforeCatalogRead?()) == nil && beforeCatalogRead != nil
            #else
            let fails = false
            #endif
            let read = fails ? nil : try? await QuickAddCards.read(set: id, game: game, reader: reader)
            guard !Task.isCancelled else { return }
            if let read { cards = read }
            cardsFailed = cards == nil
            answerAgain(keeping: true)
        }
    }

    // MARK: The finish

    /// Chosen by the person; it stays for the next cards.
    var chosenFinish: String?

    @ObservationIgnored private var choices: (key: [AnyHashable], finishes: [String])?

    /// Those of the chosen set's cards; without a set every finish of the game.
    var finishes: [String] {
        guard let table = prices.table(game: game) else { return ["Normal"] }
        // A large set has thousands of cards: not at every keystroke.
        let key: [AnyHashable] = [game, table.day, groupID, cards?.products.count, version()]
        if let choices, choices.key == key { return choices.finishes }
        let priced = cards.map { $0.products.map { table.prices(productID: $0.productID).map(\.finish) } } ?? [table.finishes]
        let finishes = QuickAddFinish.choices(priced: priced, order: table.finishes)
        choices = (key, finishes)
        return finishes
    }

    var finish: String { QuickAddFinish.current(chosen: chosenFinish, choices: finishes) }

    /// The finish Enter adds of a match; nil for `30f` of a card without a foil.
    func finish(of match: QuickAddMatch) -> String? {
        let id = match.product.productID
        let owned = ownedRows[id, default: []].map(\.finish)
        let offered = CollectionRules.finishes(priced: prices.prices(game: game, productID: id).map(\.finish), owned: owned)
        return QuickAddFinish.added(current: finish, offered: offered, wantsFoil: match.wantsFoil)
    }

    // MARK: The text and its answer

    var text = "" {
        didSet {
            guard text != oldValue else { return }
            enterWaits = false
            answerText(keeping: false)
        }
    }

    /// Nil while the answer to the text is still to come.
    private(set) var answer: QuickAddAnswer? = QuickAddAnswer(text: "")
    /// The match Enter adds, once the person is in the list of matches.
    private(set) var chosen: Int?
    @ObservationIgnored private var enterWaits = false
    @ObservationIgnored private var search: Task<Void, Never>?

    var copies: Int { QuickAddEntry(text).copies }

    /// The match that Enter adds now, marked in the list; nil when Enter would go into the matches first.
    var marked: Int? {
        guard let answer, !answer.matches.isEmpty else { return nil }
        return chosen ?? (answer.needsChoice ? nil : answer.matches[0].id)
    }

    /// The same text on other cards. An Enter that waits goes on waiting.
    private func answerAgain(keeping: Bool) {
        answerText(keeping: keeping)
        // A name's answer comes later, and looks for the Enter then.
        if search == nil, answer != nil { enterThatWaited() }
    }

    /// `keeping`: text and set are the ones of the answer shown. The match the person is on, and the printings picked, stay
    /// theirs in the new answer.
    private func put(_ new: QuickAddAnswer, keeping: Bool) {
        let old = answer, marked = chosen
        answer = new
        chosen = nil
        guard keeping, let old, old.text == new.text else { return }
        for match in old.matches {
            let index = new.matches.firstIndex { new in
                new.id == match.id || new.printings.contains { $0.productID == match.product.productID }
            }
            if let index, let printing = new.matches[index].printings.first(where: { $0.productID == match.product.productID }) {
                answer?.matches[index].product = printing
            }
            if match.id == marked {
                chosen = index.map { new.matches[$0].id }
                // It is gone: Enter must not add another card in its place.
                if index == nil { answer?.needsChoice = true }
            }
        }
    }

    /// Nil: the answer is still to come.
    private func putNothing() {
        answer = nil
        chosen = nil
    }

    private func answerText(keeping: Bool) {
        search?.cancel()
        search = nil
        let entry = QuickAddEntry(text)
        func say(_ message: String?) { put(QuickAddAnswer(text: text, message: message), keeping: false) }
        func searchNames(none: String) { self.searchNames(entry.query, none: none, keeping: keeping) }
        if entry.query.isEmpty { return say(nil) }
        // The sets are still read: `read` answers then.
        guard catalog != nil else { return putNothing() }
        guard entry.copiesAreValid else { return say("Type 1 to \(QuickAddEntry.maximumCopies) copies.") }
        guard entry.isNumber else { return searchNames(none: "No card matches \"\(entry.query)\".") }
        guard groupID != nil else {
            let none = "Choose a set first, or type a name."
            return entry.mayBeName ? searchNames(none: none) : say(none)
        }
        guard let cards else {
            if cardsFailed { say("The catalog could not be read.") } else { putNothing() }
            return
        }
        let found = cards.matches(entry.query)
        let matches = found.map { QuickAddMatch(id: $0.product.productID, product: $0.product, wantsFoil: $0.match == .foil) }
            .filter { finish(of: $0) != nil }
        guard let best = found.first else {
            let none = "No card \(entry.query) in this set."
            return entry.mayBeName ? searchNames(none: none) : say(none)
        }
        if matches.isEmpty { return say("Card \(entry.query.dropLast()) has no foil finish.") }
        let first = found.first { $0.product.productID == matches[0].id } ?? best
        let alike = matches.count { match in found.contains { $0.product.productID == match.id && $0.match == first.match } }
        put(QuickAddAnswer(text: text, matches: matches, needsChoice: alike > 1 || !first.match.isExact), keeping: keeping)
    }

    private func searchNames(_ query: String, none: String, keeping: Bool) {
        if !keeping { putNothing() }
        let asked = text, game = game, version = version(), names = names
        search = Task {
            let answer: QuickAddAnswer
            do {
                let found = try await names.cards(query, game: game, version: version)
                answer = Self.answer(asked, cards: found, set: groupID, none: none)
            } catch {
                answer = QuickAddAnswer(text: asked, message: "The catalog could not be read.")
            }
            // A newer text has cancelled this search; its own answer is on the way or here.
            guard !Task.isCancelled, asked == text else { return }
            put(answer, keeping: keeping)
            enterThatWaited()
        }
    }

    /// One card with more printings than this has one row and a menu of them.
    nonisolated static let printingRows = 10

    /// Several cards: a row each. One card: a row per printing, while they are few. The chosen set's printings stand first.
    nonisolated static func answer(_ text: String, cards: [[ProductRecord]], set: Int?, none: String) -> QuickAddAnswer {
        guard let first = cards.first else { return QuickAddAnswer(text: text, message: none) }
        func ordered(_ printings: [ProductRecord]) -> [ProductRecord] {
            printings.filter { $0.groupID == set } + printings.filter { $0.groupID != set }
        }
        let certain = cards.count == 1 && (first.count == 1 || first.count { $0.groupID == set } == 1)
        guard cards.count == 1, first.count <= printingRows else {
            let matches = cards.compactMap { printings -> QuickAddMatch? in
                let printings = ordered(printings)
                return printings.first.map { QuickAddMatch(id: $0.productID, product: $0, printings: printings.count > 1 ? printings : []) }
            }
            return QuickAddAnswer(text: text, matches: matches, needsChoice: !certain, isByName: true)
        }
        return QuickAddAnswer(text: text, matches: ordered(first).map { QuickAddMatch(id: $0.productID, product: $0) },
                              needsChoice: !certain, isByName: true)
    }

    // MARK: Enter

    /// Adds the marked match; without one goes into the matches. Before the answer is there it waits for it.
    func enter() {
        enterWaits = false
        guard off == nil else { return }
        guard let answer, answer.text == text else {
            enterWaits = true
            return
        }
        guard let first = answer.matches.first else { return }
        guard let marked, let match = answer.matches.first(where: { $0.id == marked }) else {
            chosen = first.id
            return
        }
        add(match)
    }

    /// The answer to a text that Enter was pressed on is here. Nobody saw it before the Enter: a card is added only when the
    /// text says all of it, its number or its whole name; else it is marked, for another Enter.
    private func enterThatWaited() {
        guard enterWaits, let answer else { return }
        enterWaits = false
        if answer.isByName, let marked, let match = answer.matches.first(where: { $0.id == marked }),
           match.product.searchKey != CardName.searchKey(QuickAddEntry(text).query) {
            if off == nil { chosen = marked }
        } else {
            enter()
        }
    }

    func choose(_ id: Int) {
        guard answer?.matches.contains(where: { $0.id == id }) == true else { return }
        chosen = id
    }

    /// The arrow keys. False with no match to go to.
    func move(by step: Int) -> Bool {
        guard let matches = answer?.matches, !matches.isEmpty else { return false }
        let from = chosen.flatMap { id in matches.firstIndex { $0.id == id } }
        // The first arrow goes to the first match, and past a match that is marked already.
        let next = from.map { $0 + step } ?? (marked == nil ? 0 : max(0, step))
        chosen = matches[min(max(next, 0), matches.count - 1)].id
        return true
    }

    /// Another printing of the card in a row.
    func pick(_ printing: ProductRecord, for id: Int) {
        guard let index = answer?.matches.firstIndex(where: { $0.id == id }) else { return }
        answer?.matches[index].product = printing
        chosen = id
    }

    private func add(_ match: QuickAddMatch) {
        guard let finish = finish(of: match) else { return }
        let key = PrintingKey(productID: match.product.productID, finish: finish)
        if added.isEmpty {
            records = []
            mark = library.markSteps(game: game)
        } else {
            _ = library.markSteps(game: game)
        }
        let before = library.count(game: game, key: key)
        library.addCopies(copies, game: game, key: key, name: match.product.name)
        guard library.count(game: game, key: key) > before else { return }
        let old = records.firstIndex { $0.key == key }.map { records.remove(at: $0) }
        records.insert(Record(key: key, product: match.product, base: min(old?.base ?? before, before), folder: library.folder), at: 0)
        text = ""
    }

    // MARK: Added now

    private struct Record {
        let key: PrintingKey
        let product: ProductRecord
        /// The copies owned before it was added; fewer when they were lowered elsewhere before it was added again.
        let base: Int
        let folder: URL?
    }

    struct Added: Identifiable {
        let id: PrintingKey
        let product: ProductRecord
        let copies: Int
    }

    private var records: [Record] = []
    /// The undo steps after it are this session's.
    private var mark = 0

    /// The cards added since Quick Add was opened, newest first. Counted from the library, so an undo and another device's
    /// change show too; a card back at the copies it had is not in it.
    var added: [Added] {
        guard !records.isEmpty else { return [] }
        let keys = Set(records.map(\.key))
        var owned: [PrintingKey: Int] = [:]
        for row in library.rows(game: game) where keys.contains(row.key) { owned[row.key] = row.count }
        return records.compactMap { record in
            let copies = owned[record.key, default: 0] - record.base
            guard copies > 0, record.folder == library.folder else { return nil }
            return Added(id: record.key, product: record.product, copies: copies)
        }
    }

    /// A count control of the list: `delta` more or fewer.
    func change(_ card: Added, by delta: Int) {
        library.addCopies(delta, game: game, key: card.id, name: card.product.name)
    }

    /// The newest step of the game was made since Quick Add was opened.
    var canUndo: Bool { !records.isEmpty && library.steps(game: game, since: mark).count > 0 }

    /// "Undo"; the step by its name when it is not a card of this list (a deck's `+`), so it is not taken for one.
    var undoTitle: String {
        guard canUndo, let step = library.undoName(game: game) else { return "Undo" }
        if case .owned(let key) = step.subject, records.contains(where: { $0.key == key }) { return "Undo" }
        return "Undo \(step.menu)"
    }

    /// The step a redo makes again was made since Quick Add was opened.
    var canRedo: Bool { !records.isEmpty && library.redoIsNewer(game: game, than: mark) }

    /// The iPhone's sheet has gone: the message over the list says what was added.
    func sayAdded() {
        let copies = added.reduce(0) { $0 + $1.copies }
        if copies > 0 { library.sayAdded(cards: copies, game: game, since: mark) }
    }

    /// Clears the text and the list, not the cards. The set stays.
    func close() {
        records = []
        chosenFinish = nil
        enterWaits = false
        text = ""
    }

    // MARK: What a row says

    /// `SOC 30`; without a code the set's name.
    func place(of product: ProductRecord) -> String {
        let set = setsByID[product.groupID]
        let code = set?.abbreviation ?? ""
        return code.isEmpty ? [set?.name ?? "", product.number].filter { !$0.isEmpty }.joined(separator: " · ")
                            : "\(code) \(product.number)"
    }

    func owned(_ productID: Int) -> Int { CollectionRules.copies(ownedRows[productID, default: []]) }

    @ObservationIgnored private var rowsRead: (game: String, version: Int, loaded: Bool, rows: [Int: [CollectionRow]])?

    /// The collection by product, made once per change of the library: every row found asks for its card.
    private var ownedRows: [Int: [CollectionRow]] {
        let version = library.version, loaded = library.isLoaded
        if let rowsRead, rowsRead.game == game, rowsRead.version == version, rowsRead.loaded == loaded { return rowsRead.rows }
        let rows = Dictionary(grouping: library.rows(game: game), by: \.productID)
        rowsRead = (game, version, loaded, rows)
        return rows
    }

    func price(_ productID: Int, finish: String) -> ShownPrice? {
        prices.shown(game: game, key: PrintingKey(productID: productID, finish: finish))
    }

    #if DEBUG
    /// Test only: once no read and no search runs.
    func waitForAnswer() async {
        await cardsTask?.value
        await search?.value
    }
    #endif
}

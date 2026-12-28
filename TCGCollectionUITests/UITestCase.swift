import AppKit
import XCTest

/// Starts the Debug app on a fresh temporary store and the fixture network, and keeps pictures of its window.
/// After every test, also a failed one, the app is terminated and a fresh store root is removed. A root the test was
/// given (`launch(storeRoot:)`) is left as it is.
@MainActor
class UITestCase: XCTestCase {
    /// The unit test fixtures, copied into this bundle as the folder `Fixtures`.
    static var fixturesDirectory: URL {
        let bundle = Bundle(for: UITestCase.self)
        return (bundle.resourceURL ?? bundle.bundleURL).appending(path: "Fixtures", directoryHint: .isDirectory)
    }

    /// The Debug app (project.yml). The tests launch, and XCUITest quits, only the app with this id: never the installed
    /// app, which is the Release build (`com.alperenelbiz.tcgcollection2`).
    nonisolated static let debugBundleID = "com.alperenelbiz.tcgcollection2.debug"

    private(set) var app: XCUIApplication?
    /// The store root of the running test (`-store`).
    private(set) var root: URL?
    /// False when the root was given to `launch(storeRoot:)`: tearDown leaves it.
    private var removesRoot = true

    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = false
        #if !DEBUG
        // This bundle and the app under test are built in one configuration. Outside Debug the app under test is the
        // Release build, not the app with `debugBundleID`, and it has no fixture network: stop before any launch.
        throw NotTheDebugApp()
        #endif
    }

    override func tearDown() async throws {
        app?.terminate()
        if let root, removesRoot {
            try? FileManager.default.removeItem(at: root)
            XCTAssertFalse(FileManager.default.fileExists(atPath: root.path), "the store root is left: \(root.path)")
        }
        app = nil
        root = nil
        removesRoot = true
        try await super.tearDown()
    }

    /// Launches the app with `-store <fresh root>`, `-fixtures <Fixtures>` (unless `fixtures` is false) and `-game`.
    /// Every launch opens on All cards (`-screen all-cards`, the catalog the phase 1 and 2A tests expect) unless `extra`
    /// names a `-screen` of its own.
    func launch(game: String? = nil, extra: [String] = [], fixtures: Bool = true) -> XCUIApplication {
        start(root: newRoot(), game: game, extra: extra, fixtures: fixtures)
    }

    /// As `launch`, with `prepare` getting the fresh root before the app starts, to put files into it.
    func launch(game: String? = nil, extra: [String] = [], fixtures: Bool = true,
                prepare: (URL) throws -> Void) throws -> XCUIApplication {
        let root = newRoot()
        self.root = root                                         // tearDown removes it, also when `prepare` fails
        try prepare(root)
        return start(root: root, game: game, extra: extra, fixtures: fixtures)
    }

    /// As `launch(prepare:)`, with launch arguments that name a file in the fresh root (`-exportPDF <root>/out.pdf`).
    func launch(game: String? = nil, extra: (URL) -> [String], fixtures: Bool = true,
                prepare: (URL) throws -> Void) throws -> XCUIApplication {
        let root = newRoot()
        self.root = root                                         // tearDown removes it, also when `prepare` fails
        try prepare(root)
        return start(root: root, game: game, extra: extra(root), fixtures: fixtures)
    }

    /// Launches the app on a store root that exists already, such as a copy of a real store: `-store <storeRoot>
    /// -offline YES`, no fixtures, and `-game`. `-offline YES` comes before `extra`, so `extra` cannot turn it off (the
    /// first value of a flag wins). tearDown leaves the root.
    func launch(storeRoot: URL, game: String? = nil, extra: [String] = []) -> XCUIApplication {
        removesRoot = false
        return start(root: storeRoot, game: game, extra: ["-offline", "YES"] + extra, fixtures: false)
    }

    private func newRoot() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "tcg-ui-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    private func start(root: URL, game: String?, extra: [String], fixtures: Bool) -> XCUIApplication {
        var arguments = ["-store", root.path]
        if fixtures { arguments += ["-fixtures", Self.fixturesDirectory.path] }
        if let game { arguments += ["-game", game] }
        if !extra.contains("-screen") { arguments += ["-screen", "all-cards"] }
        // Without the card panel a list has the window's whole width, as most tests expect.
        if !extra.contains("-inspector") { arguments += ["-inspector", "NO"] }
        let app = XCUIApplication(bundleIdentifier: Self.debugBundleID)
        app.launchArguments = arguments + extra
        self.root = root
        self.app = app
        app.launch()
        return app
    }

    /// A picture of the app's window, kept in the result bundle as the attachment `name`.
    func shot(_ name: String) {
        guard let app else { return XCTFail("shot(\"\(name)\") before launch()") }
        shot(name, of: app.windows.firstMatch)
    }

    /// A picture of one element (a sheet, which can reach past the window's edge), kept as the attachment `name`.
    func shot(_ name: String, of element: XCUIElement) {
        let attachment = XCTAttachment(screenshot: element.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// The element with this accessibility identifier, whatever its type.
    func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    /// Every gallery cell (`card-cell-<card key>`).
    func cardCells(_ app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'card-cell-'"))
    }

    /// Every cell of the Collection's gallery (`collection-cell-<productID>-<finish>`).
    func collectionCells(_ app: XCUIApplication) -> XCUIElementQuery { ElementMatch.collectionCells.query(app) }

    /// Every cell of For Sale's gallery (`for-sale-cell-<productID>-<finish>`).
    func forSaleCells(_ app: XCUIApplication) -> XCUIElementQuery { ElementMatch.forSaleCells.query(app) }

    /// Every cell of Wanted's gallery (`wanted-cell-<card key>`), not the controls under them (`wanted-cell-minus-…`).
    /// A card key has no hyphen (`CardName.searchKey`).
    func wantedCells(_ app: XCUIApplication) -> XCUIElementQuery { ElementMatch.wantedCells.query(app) }

    /// The device's calendar day, as the app writes it in a sold record.
    static func today() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }

    /// The elements of `root` that `match` keeps, read from ONE snapshot of its accessibility tree, in the tree's order (the
    /// order of `match.query(…)`). Lazy grids and stacks make and drop elements while they scroll: resolving a query's
    /// elements one by one (`allElementsBoundByIndex`) counts them in one snapshot and reads each in a later one, so an
    /// element dropped in between fails the test ("Failed to get matching snapshot", phase 4A final fixes). A snapshot is
    /// one consistent picture.
    func snapshotElements(_ root: XCUIElement, _ match: ElementMatch, file: StaticString = #filePath,
                          line: UInt = #line) -> [SnapshotElement] {
        let snapshot: any XCUIElementSnapshot
        do {
            snapshot = try root.snapshot()
        } catch {
            XCTFail("no snapshot of \(root): \(error)", file: file, line: line)
            return []
        }
        var found: [SnapshotElement] = []
        func walk(_ node: any XCUIElementSnapshot, isRoot: Bool) {
            if !isRoot, match.keeps(node) { found.append(SnapshotElement(node)) }
            for child in node.children { walk(child, isRoot: false) }
        }
        walk(snapshot, isRoot: true)
        return found
    }

    /// The identifiers of the elements of `query`, sorted. It resolves the elements one by one: use it only on a gallery
    /// that does not scroll or change while it is read (the fixture galleries' waits and failure messages); a lazy grid
    /// that scrolls needs `identifiers(_:_:)`, which reads one snapshot.
    func identifiers(_ query: XCUIElementQuery) -> [String] {
        query.allElementsBoundByIndex.map(\.identifier).sorted()
    }

    /// The identifiers of the elements `match` keeps in `app`, sorted (one snapshot).
    func identifiers(_ app: XCUIApplication, _ match: ElementMatch) -> [String] {
        snapshotElements(app, match).map(\.identifier).sorted()
    }

    /// The elements `match` keeps in `app` in reading order: by row (tops within 1 pt), then left to right (one snapshot).
    func elementsInOrder(_ app: XCUIApplication, _ match: ElementMatch) -> [SnapshotElement] {
        snapshotElements(app, match).sorted { a, b in
            let sameRow = abs(a.frame.minY - b.frame.minY) <= 1
            return sameRow ? a.frame.minX < b.frame.minX : a.frame.minY < b.frame.minY
        }
    }

    /// The identifiers of the elements `match` keeps in `app` in reading order: by row, then left to right (one snapshot).
    func identifiersInOrder(_ app: XCUIApplication, _ match: ElementMatch) -> [String] {
        elementsInOrder(app, match).map(\.identifier)
    }

    /// The last element of `elements` (reading order) whose centre is inside the app's window (as `isHittable` asks, a
    /// gallery cell is often taller than the part of the 450 pt window it shows): what a scroll is sent to (it moves the
    /// scroll view under it). Nil when none is.
    func lastInWindow(_ app: XCUIApplication, _ elements: [SnapshotElement]) -> XCUIElement? {
        let window = app.windows.firstMatch.frame
        return elements.last { $0.frame.width > 0 && window.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) }
            .map { element(app, $0.identifier).firstMatch }
    }

    /// Opens the page of a list's card: a double-click (one click selects the card).
    func openPage(_ cell: XCUIElement) { cell.doubleClick() }

    /// The field of the list on show: in the page (`<list>-field`), or the toolbar's, which has no identifier of ours.
    func searchField(_ app: XCUIApplication) -> XCUIElement {
        let field = app.textFields.matching(NSPredicate(format: "identifier IN %@", Self.listFields)).firstMatch
        return field.exists ? field : app.searchFields.firstMatch
    }

    private static let listFields = ["collection", "wanted", "for-sale", "sets", "set", "catalog"].map { "\($0)-field" }

    /// Opens a menu of a list's tools: its own, or in a narrow page the submenu of "…" (`<list>-more`).
    func openTool(_ app: XCUIApplication, _ identifier: String, of list: String) {
        let menu = element(app, identifier)
        if menu.exists, menu.isHittable { return menu.click() }
        let sub = moreItem(app, identifier, of: list)
        sub.hover()
    }

    /// An item of a list's "…", which is then open.
    func moreItem(_ app: XCUIApplication, _ identifier: String, of list: String) -> XCUIElement {
        element(app, "\(list)-more").click()
        let item = app.menuItems.matching(identifier: identifier).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "no \(identifier) in the menu")
        return item
    }

    /// Wanted's "…" without "Decisions (n)…": nothing is pending.
    func assertNoDecisions(_ app: XCUIApplication) {
        _ = moreItem(app, "wanted-pdf", of: "wanted")
        XCTAssertFalse(app.menuItems.matching(identifier: "wanted-decisions").firstMatch.exists, "Decisions stays with nothing pending")
        app.typeKey(.escape, modifierFlags: [])
    }

    /// A control at a cell's foot is seen, and takes a press, only with the pointer on the cell.
    /// A gallery cell is taller than the page of the 450 pt window, and without the pointer on it XCUITest calls its control not
    /// hittable and does not scroll to it: the scroll and the pointer are given here.
    func pressInCell(_ control: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        guard let app else { return XCTFail("pressInCell before launch()", file: file, line: line) }
        let window = app.windows.firstMatch
        let page = window.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.7))
        for _ in 0..<6 where control.frame.maxY > window.frame.maxY - 8 {
            page.scroll(byDeltaX: 0, deltaY: -(control.frame.maxY - window.frame.maxY + 24))
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        }
        control.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).hover()
        XCTAssertTrue(waitUntil(timeout: 3) { control.isHittable }, "\(control) does not show under the pointer", file: file, line: line)
        control.click()
    }

    /// One of All cards' filters: its own menu, or in a narrow page the submenu of "Filter".
    func openFilter(_ app: XCUIApplication, _ identifier: String) {
        let menu = element(app, identifier)
        if menu.exists, menu.isHittable { return menu.click() }
        element(app, "catalog-filter").click()
        let item = app.menuItems.matching(identifier: identifier).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "no \(identifier) in the Filter menu")
        item.hover()
    }

    /// The Collection's View menu.
    func showCollection(_ app: XCUIApplication, as view: String) {
        openTool(app, "collection-view", of: "collection")
        // The submenu of "…" has no identifiers of its own.
        let item = app.menuItems.matching(NSPredicate(format: "identifier == %@ OR title == %@", "collection-view-\(view)", view.capitalized))
            .firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "no \(view) in the View menu")
        item.click()
    }

    // MARK: The deck page

    /// The one field of the deck page for cards to add: "Add a card" above the deck, or over the open card search.
    func deckSearchField(_ app: XCUIApplication) -> XCUIElement {
        app.textFields.matching(NSPredicate(format: "identifier IN {'deck-add-field', 'deck-search-field'}")).firstMatch
    }

    /// Opens the card search as a person does: a press in the field, then `text`; the first letter opens it.
    func searchInDeck(_ app: XCUIApplication, _ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let field = deckSearchField(app)
        XCTAssertTrue(field.waitForExistence(timeout: 10), "no field for cards to add", file: file, line: line)
        field.click()
        field.typeText(text)
        XCTAssertTrue(element(app, "deck-add-screen").waitForExistence(timeout: 10), "no card search", file: file, line: line)
        XCTAssertTrue(waitUntil { self.deckSearchField(app).value as? String == text },
                      "the field holds \(String(describing: deckSearchField(app).value))", file: file, line: line)
    }

    /// Opens a menu of the deck's tools and gives its item `item` by title.
    func deckMenuItem(_ app: XCUIApplication, _ item: String, in menu: String = "deck-more", file: StaticString = #filePath,
                      line: UInt = #line) -> XCUIElement {
        let button = element(app, menu)
        XCTAssertTrue(waitUntil { button.exists && button.isEnabled && button.isHittable }, "\(menu) cannot be pressed", file: file, line: line)
        button.click()
        let found = button.menuItems[item].firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 5), "no \(item) in \(menu)", file: file, line: line)
        return found
    }

    /// Shows the deck as "List" or "Gallery".
    func showDeck(as view: String, _ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        deckMenuItem(app, view, in: "deck-tools-view", file: file, line: line).click()
    }

    /// "Units, 2 cards": a heading of the rows with its count; "" without that heading.
    func deckHeading(_ app: XCUIApplication, _ id: String) -> String {
        let heading = element(app, "deck-heading-\(id)")
        return heading.exists ? heading.label.components(separatedBy: ", ").prefix(2).joined(separator: ", ") : ""
    }

    /// The copies a result's badge says the deck has; "0" without a badge.
    func deckCopies(_ app: XCUIApplication, _ cardKey: String) -> String {
        let badge = element(app, "deck-add-value-\(cardKey)")
        return badge.exists ? text(badge) : "0"
    }

    /// The whole fixture sync has ended (every game, prices, the Yu-Gi-Oh! index).
    func waitUntilSynced(_ app: XCUIApplication) -> Bool {
        let status = app.staticTexts["status-line"]
        return waitUntil(timeout: 20) { status.exists && self.text(status).hasPrefix("Catalog up to date") }
    }

    // MARK: The user folder

    /// One row of a game's collection file, as the app writes it (`CollectionRow`).
    struct StoredRow: Equatable {
        var productID: Int
        var finish: String
        var count: Int
        var condition = ""
        var name: String
    }

    /// Writes `<root>/user/<game>.json` in the form the app keeps a game's collection in (`GameUserFile`):
    /// `{"version": 1, "collection": [rows]}`. For `launch(prepare:)`, before the app starts. The UI test target cannot
    /// import the app module, so the JSON is written here by hand.
    func writeCollection(_ rows: [StoredRow], game: String, in root: URL) throws {
        let folder = root.appending(path: "user", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let collection = rows.map { ["productID": $0.productID, "finish": $0.finish, "count": $0.count,
                                     "condition": $0.condition, "name": $0.name] as [String: Any] }
        let data = try JSONSerialization.data(withJSONObject: ["version": 1, "collection": collection], options: [.sortedKeys])
        try data.write(to: folder.appending(path: "\(game).json"))
    }

    /// Writes `json` as `<root>/user/<game>.json` of the running test's root, as it is: a whole game file (the lists of
    /// phase 2C, a version this app refuses). For `launch(prepare:)`, before the app starts.
    func writeUserFile(game: String, json: String) throws {
        let folder = try XCTUnwrap(root).appending(path: "user", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(json.utf8).write(to: folder.appending(path: "\(game).json"))
    }

    /// Writes the test's own price files into `<root>/support` before the launch, for every game, with a day far ahead:
    /// the price step then has that day and downloads nothing, so the fixture archive (which has no Yu-Gi-Oh! price) does
    /// not replace them. Yu-Gi-Oh!: Swiftwind Panther Warrior 719834 (Super Rare) 1st Edition $14.50, Unlimited $9.00;
    /// 719835 (Starlight Rare) 1st Edition $3.10. The other games have none. The form is the app's `GamePrices`.
    /// With `longFinish`, 719834 also has a made-up "1st Edition Holofoil" line (113 pt at 13 pt) without a shown price
    /// ("No price"), for the narrow finish column (fix round 2); the card's prices stay the same.
    func writePinPrices(in root: URL, longFinish: Bool = false) throws {
        let support = root.appending(path: "support", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        let none = #"{"day": "2099-12-31", "finishes": [], "rows": {}}"#
        let long = longFinish ? #", "2": {"mid": 50}"# : ""
        let yugioh = """
        {"day": "2099-12-31", "finishes": ["1st Edition", "Unlimited"\(longFinish ? #", "1st Edition Holofoil""# : "")],
         "rows": {"719834": {"0": {"market": 14.5}, "1": {"market": 9}\(long)}, "719835": {"0": {"market": 3.1}}}}
        """
        for game in ["magic-the-gathering", "yu-gi-oh", "riftbound", "cyberpunk"] {
            try Data((game == "yu-gi-oh" ? yugioh : none).utf8).write(to: support.appending(path: "prices-\(game).json"))
        }
    }

    // MARK: Price history (phase 5A)

    /// The archive day the app's history window ends on: yesterday (UTC) until 20:30 UTC, then today. A copy of
    /// `PriceDay.wanted(now:)` (`TCGCollection/Prices/PriceSync.swift`): the UI test target cannot import the app module.
    /// A test takes it once and passes it to the writer and to its assertions (`writeHistory(…endingOn:)`).
    static func wantedDay(now: Date = Date()) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let parts = calendar.dateComponents([.hour, .minute], from: now)
        let afterPublish = parts.hour! * 60 + parts.minute! >= 20 * 60 + 30
        return day(of: afterPublish ? now : now.addingTimeInterval(-86_400))
    }

    /// `day` (`yyyy-MM-dd`, UTC) moved by `days` days.
    static func day(_ day: String, movedBy days: Int) -> String {
        Self.day(of: noon(day).addingTimeInterval(Double(days) * 86_400))
    }

    /// `2026-10-03` → `Oct 3`, as the chart writes a day.
    static func dayLabel(_ day: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")!
        formatter.dateFormat = "MMM d"
        return formatter.string(from: noon(day))
    }

    private static func day(of date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: "UTC")!
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private static func noon(_ day: String) -> Date {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")!
        formatter.dateFormat = "yyyy-MM-dd HH"
        return formatter.date(from: day + " 12")!
    }

    /// Writes `<root>/user/<game>.prices.json` of the running test's root before the launch, in the app's form
    /// (`PriceHistory.data()`): one finish of one product, one price per day, the last on `day` (the test's
    /// `wantedDay()`) and the others on the days before it.
    func writeHistory(game: String, productID: Int, finish: String, prices: [Double], endingOn day: String) throws {
        try writeHistory(game: game, productID: productID, finishes: [finish: prices], endingOn: day)
    }

    /// As `writeHistory(game:productID:finish:prices:)`, with several finishes of one product; every list is as long as
    /// the longest (shorter ones are padded with no price at the start). `low` names, per finish, the indexes (in that
    /// finish's own list) whose price is the low price.
    func writeHistory(game: String, productID: Int, finishes: [String: [Double]], low: [String: [Int]] = [:],
                      endingOn last: String) throws {
        let count = finishes.values.map(\.count).max() ?? 0
        let days = (0..<count).map { Self.day(last, movedBy: $0 - (count - 1)) }
        var raw: [String: Any] = [:]
        for (finish, prices) in finishes {
            let padded: [Any] = Array(repeating: NSNull(), count: count - prices.count) + prices.map { $0 as Any }
            var entry: [String: Any] = ["prices": padded]
            if let indexes = low[finish], !indexes.isEmpty { entry["low"] = indexes.map { $0 + count - prices.count } }
            raw[finish] = entry
        }
        let object: [String: Any] = ["days": days, "products": [String(productID): raw], "version": 1]
        try writeHistoryFile(game: game, data: JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]))
    }

    /// Writes `data` as `<root>/user/<game>.prices.json` of the running test's root, as it is.
    func writeHistoryFile(game: String, data: Data) throws {
        let folder = try XCTUnwrap(root).appending(path: "user", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: folder.appending(path: "\(game).prices.json"))
    }

    /// Replaces `<root>/user/<game>.json` while the app runs, as another device does: a coordinated write, which the app's
    /// folder presenter reports, so the app reads the file again.
    func changeUserFile(game: String, json: String) throws {
        let file = try XCTUnwrap(root).appending(path: "user").appending(path: "\(game).json")
        var coordination: NSError?
        var writing: (any Error)?
        NSFileCoordinator().coordinate(writingItemAt: file, options: .forReplacing, error: &coordination) { url in
            do { try Data(json.utf8).write(to: url, options: .atomic) } catch { writing = error }
        }
        if let coordination { throw coordination }
        if let writing { throw writing }
    }

    /// `<root>/user/<game>.json` of the running test's root as the app last wrote it, as a JSON object; nil with no file.
    func storedUserFile(game: String) throws -> [String: Any]? {
        let file = try XCTUnwrap(root).appending(path: "user").appending(path: "\(game).json")
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any], "not an object: \(file.path)")
    }

    /// The rows of `<root>/user/<game>.json` of the running test's root, as the app last wrote them; [] with no file.
    func storedCollection(game: String) throws -> [StoredRow] {
        let file = try XCTUnwrap(root).appending(path: "user").appending(path: "\(game).json")
        guard let object = try storedUserFile(game: game) else { return [] }
        let rows = try XCTUnwrap(object["collection"] as? [[String: Any]], "no collection array in \(file.path)")
        return try rows.map { row in
            StoredRow(productID: try XCTUnwrap(row["productID"] as? Int), finish: try XCTUnwrap(row["finish"] as? String),
                      count: try XCTUnwrap(row["count"] as? Int), condition: row["condition"] as? String ?? "",
                      name: row["name"] as? String ?? "")
        }
    }

    /// Quits the app as a person does (Cmd+Q: the app's own quit, which waits for queued writes; `terminate()` is a kill)
    /// and waits until it has ended.
    func quit(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 20), "the app did not quit on Cmd+Q", file: file, line: line)
    }

    /// The text a static text shows: macOS keeps it in `value`, or in `label`. A selectable text
    /// (`.textSelection(.enabled)`) is a wrapper that keeps its first value, around a static text that follows the
    /// view: the inner one is read.
    func text(_ element: XCUIElement) -> String {
        // An empty field's label is its prompt.
        if element.elementType == .textField || element.elementType == .searchField { return element.value as? String ?? "" }
        let inner = element.staticTexts.firstMatch
        let shown = inner.exists ? inner : element
        let value = shown.value as? String ?? ""
        return value.isEmpty ? shown.label : value
    }

    /// Clicks a row of the sidebar, scrolled into sight first (`revealInSidebar`).
    func clickInSidebar(_ app: XCUIApplication, _ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        revealInSidebar(app, identifier, file: file, line: line).click()
    }

    /// Scrolls the sidebar until its row `identifier` is whole between the window's bar and the profile's row. In the 450 pt
    /// window its last rows are below the edge once a game has events and decks.
    @discardableResult
    func revealInSidebar(_ app: XCUIApplication, _ identifier: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        // Not the Settings window, which may be open too.
        let window = app.windows.containing(.any, identifier: "sidebar-profile").firstMatch
        let row = element(app, identifier), foot = element(app, "sidebar-profile")
        XCTAssertTrue(row.waitForExistence(timeout: 10), "no \(identifier)", file: file, line: line)
        func inSight() -> Bool {
            let frame = row.frame
            return frame.height > 0 && frame.minY >= window.frame.minY + 50 && frame.maxY <= foot.frame.minY + 1
        }
        guard !inSight() else { return row }
        let list = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 115, dy: 200))
        list.scroll(byDeltaX: 0, deltaY: 2000)
        for _ in 0..<20 where !waitUntil(timeout: 0.5, { inSight() }) { list.scroll(byDeltaX: 0, deltaY: -60) }
        XCTAssertTrue(inSight(), "\(identifier) does not come into sight: \(row.frame)", file: file, line: line)
        return row
    }

    /// Fails unless the sidebar row `identifier` is drawn on the selection's fill (`Theme.raised`, #3A3A3D): the window's
    /// pixel 180 pt from its left edge, in the row's middle, right of the row's title. Polls for 3 s, so a selection
    /// animation can end.
    func assertSelectedFill(_ app: XCUIApplication, row identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        let window = app.windows.firstMatch
        let row = element(app, identifier)
        var seen: (red: Double, green: Double, blue: Double)?
        let filled = waitUntil(timeout: 3) {
            seen = pixel(of: window, at: CGPoint(x: window.frame.minX + 180, y: row.frame.midY))
            guard let c = seen else { return false }
            return abs(c.red - 0x3A / 255.0) < 0.025 && abs(c.green - 0x3A / 255.0) < 0.025 && abs(c.blue - 0x3D / 255.0) < 0.025
        }
        XCTAssertTrue(filled, "\(identifier) is not on the selection's fill: \(seen.map { "\($0)" } ?? "no pixel")", file: file, line: line)
    }

    /// The colour of one point (screen coordinates, as `XCUIElement.frame`) of a window picture, in sRGB.
    func pixel(of window: XCUIElement, at point: CGPoint) -> (red: Double, green: Double, blue: Double)? {
        let frame = window.frame
        guard frame.contains(point),
              let image = window.screenshot().image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let scale = Double(image.width) / frame.width
        let rep = NSBitmapImageRep(cgImage: image)       // pixel origin at the top left, as the screen coordinates
        guard let color = rep.colorAt(x: Int((point.x - frame.minX) * scale), y: Int((point.y - frame.minY) * scale))?
            .usingColorSpace(.sRGB) else { return nil }
        return (color.redComponent, color.greenComponent, color.blueComponent)
    }

    /// Polls `condition` until it holds or `timeout` seconds have passed; returns its last result.
    func waitUntil(timeout: TimeInterval = 10, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return condition()
    }
}

/// `UITestCase.setUp` outside a Debug build: the app under test is not the Debug app.
private struct NotTheDebugApp: LocalizedError {
    var errorDescription: String? {
        "The UI tests run only on the Debug app (\(UITestCase.debugBundleID)). This run was built in another "
            + "configuration, whose app has the installed app's bundle id, so nothing is launched. "
            + "Run scripts/ui-test.sh, which passes -configuration Debug."
    }
}

/// Which elements a helper reads from a snapshot: an element type (`.any` for all) and a predicate over `identifier`,
/// `label`, `value` and `title`. `query(_:)` is the same choice as a live query (for `count`, waits and clicks).
@MainActor struct ElementMatch {
    let type: XCUIElement.ElementType
    let predicate: NSPredicate

    init(_ type: XCUIElement.ElementType = .any, _ format: String) {
        self.type = type
        predicate = NSPredicate(format: format)
    }

    func query(_ root: XCUIElement) -> XCUIElementQuery { root.descendants(matching: type).matching(predicate) }

    func keeps(_ node: any XCUIElementSnapshot) -> Bool {
        guard type == .any || node.elementType == type else { return false }
        return predicate.evaluate(with: ["identifier": node.identifier, "label": node.label, "title": node.title,
                                         "value": node.value as? String ?? ""])
    }

    static var collectionCells: ElementMatch { ElementMatch(.any, "identifier BEGINSWITH 'collection-cell-'") }
    static var forSaleCells: ElementMatch { ElementMatch(.any, "identifier BEGINSWITH 'for-sale-cell-'") }
    static var wantedCells: ElementMatch { ElementMatch(.any, """
        identifier BEGINSWITH 'wanted-cell-' AND NOT (identifier BEGINSWITH 'wanted-cell-minus-' \
        OR identifier BEGINSWITH 'wanted-cell-value-' OR identifier BEGINSWITH 'wanted-cell-plus-')
        """) }
}

/// One element as a snapshot saw it.
@MainActor struct SnapshotElement {
    let identifier: String
    let label: String
    let frame: CGRect
    /// What `UITestCase.text(_:)` reads: the first static text inside it, else the element itself; its value, else its
    /// label.
    let text: String

    init(_ node: any XCUIElementSnapshot) {
        identifier = node.identifier
        label = node.label
        frame = node.frame
        func firstStaticText(_ n: any XCUIElementSnapshot) -> (any XCUIElementSnapshot)? {
            for child in n.children {
                if child.elementType == .staticText { return child }
                if let found = firstStaticText(child) { return found }
            }
            return nil
        }
        let shown = firstStaticText(node) ?? node
        let value = shown.value as? String ?? ""
        text = value.isEmpty ? shown.label : value
    }
}

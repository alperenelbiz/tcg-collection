import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import TCGCollection2

/// The PNG of a deck and of picked cards.
struct ExportImageTests {
    private static let picture = URL(string: "https://tcgplayer-cdn.tcgplayer.com/product/1_in_1000x1000.jpg")!

    private static func line(_ index: Int, count: Int = 1, kind: CardKind? = nil) -> DeckLine {
        let card = DeckCard(cardKey: "card \(index)", name: "Card \(index)", section: "main", count: count)
        return DeckLine(card: card, shown: nil, kind: kind, isBasic: false, owned: 0, missing: 1, price: nil)
    }

    private static func deck(_ sizes: [Int], pictures: [String: URL] = [:]) -> DeckImage {
        var next = 0
        let headings = sizes.enumerated().map { place, size in
            let lines = (0..<size).map { _ in next += 1; return line(next, count: next == 1 ? 3 : 1) }
            return DeckHeading(id: "h\(place)", name: "Heading \(place)", count: lines.reduce(0) { $0 + $1.card.count }, worth: nil, lines: lines)
        }
        return DeckImage(name: "Wind", format: "Standard", gameID: "riftbound", headings: headings, pictures: pictures, cover: nil)
    }

    private static func cards(_ count: Int, price: Double? = 2) -> CardsImage {
        CardsImage(title: "For Sale", cards: (0..<count).map {
            .init(name: "Card \($0)", detail: "\($0)/100 · Foil", count: $0 == 0 ? 3 : 1, price: price.map { ShownPrice(amount: $0, isLow: false) }, picture: picture)
        })
    }

    private func image(_ data: Data?) throws -> CGImage {
        let bytes = try #require(data)
        let source = try #require(CGImageSourceCreateWithData(bytes as CFData, nil))
        #expect(CGImageSourceGetType(source) as String? == "public.png")
        return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    /// The colour at a place in points from the top left.
    private func colour(_ image: CGImage, _ x: CGFloat, _ y: CGFloat) throws -> [Int] {
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                             space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let scale = ExportImage.scale
        context.draw(image, in: CGRect(x: -x * scale, y: y * scale - CGFloat(image.height) + 1, width: CGFloat(image.width), height: CGFloat(image.height)))
        return pixel.prefix(3).map(Int.init)
    }

    @Test(arguments: [[1], [1, 1, 3, 2, 7, 11, 6], [1, 28, 7, 6, 15, 8, 12]]) func everyCardOfADeckHasItsPlace(_ sizes: [Int]) {
        let layout = ExportImage.layout(Self.deck(sizes))
        #expect(layout.tiles.count == sizes.reduce(0, +))
        #expect(layout.headings.count == sizes.count)
        let page = CGRect(origin: .zero, size: layout.size).insetBy(dx: ExportImage.margin - 0.5, dy: ExportImage.margin - 0.5)
        for tile in layout.tiles {
            #expect(page.contains(tile.frame), "\(tile.frame)")
            #expect(tile.frame.minY > ExportImage.bandHeight)
        }
        for (index, a) in layout.tiles.enumerated() {
            for b in layout.tiles.dropFirst(index + 1) { #expect(!a.frame.intersects(b.frame)) }
        }
        // No heading lies on a card, and none on another.
        for heading in layout.headings {
            let title = CGRect(origin: heading.origin, size: CGSize(width: heading.width, height: 18))
            #expect(!layout.tiles.contains { $0.frame.intersects(title) })
            #expect(layout.headings.filter { CGRect(origin: $0.origin, size: CGSize(width: $0.width, height: 18)).intersects(title) }.count == 1)
        }
    }

    @Test func aDecksPicture() throws {
        let deck = Self.deck([1, 4, 9], pictures: ["card 1|main": Self.picture])
        let layout = ExportImage.layout(deck)
        let png = ExportImage.data(.deck(deck), prices: false, pictures: [Self.picture: try fixture("picture.jpg")])
        let image = try image(png)
        #expect(image.width == Int((layout.size.width * ExportImage.scale).rounded()))
        #expect(image.height == Int((layout.size.height * ExportImage.scale).rounded()))
        #expect(try colour(image, 5, layout.size.height - 5) == [0x1B, 0x1B, 0x1C])
        // The first card has the picture, the second the grey card with its name.
        let ids = layout.tiles.map(\.line.id)
        let first = try #require(layout.tiles.first { $0.line.id == "card 1|main" }, "\(ids)").frame, second = layout.tiles[1].frame
        #expect(try colour(image, first.midX, first.midY) != [0x3A, 0x3A, 0x3D])
        #expect(try colour(image, second.midX, second.midY) == [0x3A, 0x3A, 0x3D])
        // "×3" in its white box; a single copy has none.
        #expect(try colour(image, first.maxX - 8, first.maxY - 20) == [255, 255, 255])
        #expect(try colour(image, second.maxX - 8, second.maxY - 20) == [0x3A, 0x3A, 0x3D])
    }

    /// A Battlefield lies on its side: the upright picture's top is then at the right.
    @Test func aBattlefieldIsTurned() throws {
        let kind = CardKind(group: "Battlefields", flags: [CardKind.battlefield])
        let turned = Self.line(1, kind: kind)
        let deck = DeckImage(name: "Wind", format: "Standard", gameID: "riftbound",
                             headings: [DeckHeading(id: "b", name: "Battlefields", count: 1, worth: nil, lines: [turned])],
                             pictures: [turned.id: Self.picture], cover: nil)
        let frame = try #require(ExportImage.layout(deck).tiles.first?.frame)
        #expect(frame.width > frame.height)
        // The upper half red, the lower blue.
        let context = try #require(CGContext(data: nil, width: 63, height: 88, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 63, height: 88))
        context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 44, width: 63, height: 44))
        let bytes = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(bytes as CFMutableData, "public.png" as CFString, 1, nil))
        let halves = try #require(context.makeImage())
        CGImageDestinationAddImage(destination, halves, nil)
        CGImageDestinationFinalize(destination)
        let image = try image(ExportImage.data(.deck(deck), prices: false, pictures: [Self.picture: bytes as Data]))
        #expect(try colour(image, frame.maxX - 10, frame.midY) == [255, 0, 0])
        #expect(try colour(image, frame.minX + 10, frame.midY) == [0, 0, 255])
    }

    @Test(arguments: [1, 2, 3, 4, 5, 12, 13, 31, 500]) func everyPickedCardHasItsPlace(_ count: Int) {
        let layout = ExportImage.layout(Self.cards(count), prices: true)
        #expect(layout.frames.count == count)
        #expect(Set(layout.frames.map { "\($0.minX) \($0.minY)" }).count == count)
        let page = CGRect(origin: .zero, size: layout.size)
        #expect(layout.frames.allSatisfy { page.insetBy(dx: ExportImage.margin - 0.5, dy: ExportImage.margin - 0.5).contains($0) })
    }

    /// No picture is taller than programs take: a very long list has fewer pixels to a point.
    @Test func aLongListStaysAPictureProgramsOpen() throws {
        let image = try image(ExportImage.data(.cards(Self.cards(500)), prices: true, pictures: [:]))
        #expect(max(image.height, image.width) <= Int(ExportImage.mostPixels))
    }

    @Test func theFactsOfPickedCards() {
        let priced = Self.cards(2).facts(prices: true)
        #expect(priced.cards == 4 && priced.sum == "$8.00" && priced.note == nil)
        let hidden = Self.cards(2).facts(prices: false)
        #expect(hidden.cards == 4 && hidden.sum == nil && hidden.note == nil)
        let none = Self.cards(2, price: nil).facts(prices: true)
        #expect(none.sum == nil && none.note == "2 without a price")
        let mixed = CardsImage(title: "", cards: Self.cards(1).cards + Self.cards(1, price: nil).cards).facts(prices: true)
        #expect(mixed.sum == "$6.00" && mixed.note == "+ 1 without a price")
    }

    @Test func theFileNames() throws {
        func name(_ deck: String) -> String {
            ImageJob(DeckImage(name: deck, format: "", gameID: "riftbound", headings: [], pictures: [:], cover: nil)).fileName
        }
        #expect(name("Kai'Sa Burn") == "Kai'Sa Burn.png")
        #expect(name("A/B: \"best\"") == "A B best.png")
        #expect(name("///") == "Deck.png")
        #expect(name("../../x") == "x.png")
        let day = Date(timeIntervalSince1970: 1_798_200_000)
        let job = ImageJob(Self.cards(1), list: .forSale, gameID: "riftbound", date: day, timeZone: .gmt)
        #expect(job.fileName == "riftbound-for-sale-2026-12-25.png")
        #expect(job.pictures == [Self.picture])
    }

    /// The pictures are asked for once; "Prices" only draws again.
    @Test @MainActor func anExportReadsThePicturesOnce() async throws {
        let fetcher = PictureFetcher(body: try fixture("picture.jpg"))
        let store = PictureStore(directory: tempDir(), fetcher: fetcher)
        let export = ImageExport(ImageJob(Self.cards(3), list: .wanted, gameID: "riftbound", date: .now, timeZone: .gmt))
        #expect(export.png(prices: true) == nil)
        await export.make(prices: true, from: store)
        let first = try #require(export.png(prices: true))
        #expect(export.png(prices: false) == nil, "the picture with prices is not the one without")
        await export.make(prices: false, from: store)
        let second = try #require(export.png(prices: false))
        #expect(second != first)
        #expect(await fetcher.calls == [Self.picture: 1])
    }
}

import CoreGraphics
import Testing
@testable import TCGCollection2

@MainActor
struct DeckCoverTests {
    private struct Entry {
        var name: String
        var section: String
        var price: Double?
        var isKnown = true
    }

    private func cover(_ entries: [Entry], _ gameID: String, _ formatID: String = "standard") -> String? {
        let game = Games.game(gameID)!, format = game.format(formatID)
        let deck = Deck(id: "d", name: "Deck", format: format.id, active: true,
                        cards: entries.map { DeckCard(cardKey: $0.name, name: $0.name, section: $0.section, count: 1) })
        var printings: [String: [ProductRecord]] = [:], prices: [Int: Double] = [:]
        for (id, entry) in entries.enumerated() where entry.isKnown {
            printings[entry.name] = [product(id: id, game: gameID, name: entry.name)]
            prices[id] = entry.price
        }
        let sections = DeckMaths.sections(deck, format: format, game: game, printings: printings, ownedByCard: [:],
                                          ownedByPrinting: [:], isBasic: { _ in false }, kindOf: { _ in nil },
                                          price: { $0.first.flatMap { prices[$0.productID] }.map { ShownPrice(amount: $0, isLow: false) } })
        return DeckCover.product(sections)?.name
    }

    @Test func theCommanderBeforeADearerCard() {
        #expect(cover([Entry(name: "Ring", section: "deck", price: 90), Entry(name: "Atraxa", section: "commander", price: 1)],
                      "magic-the-gathering", "commander") == "Atraxa")
    }

    @Test func theLegendBeforeTheChampion() {
        let champion = Entry(name: "Ahri", section: "champion", price: 30), unit = Entry(name: "Yordle", section: "main", price: 50)
        #expect(cover([champion, Entry(name: "Jinx", section: "legend"), unit], "riftbound") == "Jinx")
        #expect(cover([unit, champion], "riftbound") == "Ahri")
    }

    @Test func theFirstOfTheLegends() {
        #expect(cover([Entry(name: "Royce", section: "legends", price: 9), Entry(name: "Adam", section: "legends", price: 1),
                       Entry(name: "Minotaur", section: "main", price: 20)], "cyberpunk") == "Adam")
    }

    @Test func theDearestCardWithoutASectionOfItsOwn() {
        #expect(cover([Entry(name: "Ash", section: "main", price: 3), Entry(name: "Knight", section: "extra", price: 25),
                       Entry(name: "Veiler", section: "side")], "yu-gi-oh") == "Knight")
        // Nothing has a price: still a card of the deck.
        #expect(cover([Entry(name: "Ash", section: "main"), Entry(name: "Knight", section: "extra")], "yu-gi-oh") == "Ash")
    }

    @Test func aCommanderWithoutAPrintingIsNoCover() {
        #expect(cover([Entry(name: "Gone", section: "commander", isKnown: false), Entry(name: "Forest", section: "deck", price: 1),
                       Entry(name: "Ring", section: "deck", price: 90)], "magic-the-gathering", "commander") == "Ring")
    }

    @Test func noCardNoCover() {
        #expect(cover([], "yu-gi-oh") == nil)
        #expect(cover([Entry(name: "Gone", section: "main", isKnown: false)], "yu-gi-oh") == nil)
    }

    @Test func theArtIsAPartOfEveryGamesCard() {
        for game in Games.all {
            let art = DeckCover.art(game: game.id)
            #expect(art.minX >= 0 && art.minY >= 0 && art.maxX <= 1 && art.maxY <= 1 && art.width > 0.5)
        }
    }

    @Test func theCoverHasItsGamesCardShape() {
        for game in Games.all {
            let card = DeckCover.card(game: game.id, band: CGSize(width: 570, height: 92))
            #expect(abs(card.width / card.height - game.cardShape) < 0.0001, "\(game.id)")
        }
    }

    /// The band is as wide as asked, and lies inside the art also where that is lower than the band.
    @Test func theBandLiesInTheArt() {
        for game in Games.all {
            for width in [300.0, 570, 1400] {
                let art = DeckCover.art(game: game.id), card = DeckCover.card(game: game.id, band: CGSize(width: width, height: 92))
                #expect(card.minX + art.minX * card.width <= 0.01)
                #expect(card.minX + art.maxX * card.width >= width - 0.01)
                #expect(card.minY + art.minY * card.height <= 0.01)
                #expect(card.minY + art.maxY * card.height >= 91.99)
            }
        }
    }

    /// The sharpened art keeps its size, and an edge in it gets stronger.
    @Test func theArtIsSharpened() throws {
        func edge(_ image: CGImage) throws -> Int {
            var row = [UInt8](repeating: 0, count: image.width * 4)
            let context = try #require(CGContext(data: &row, width: image.width, height: 1, bitsPerComponent: 8, bytesPerRow: row.count,
                                                 space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            let greys = stride(from: 0, to: row.count, by: 4).map { Int(row[$0]) }
            return greys.max()! - greys.min()!
        }
        let context = try #require(CGContext(data: nil, width: 40, height: 20, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 0.4, green: 0.4, blue: 0.4, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 40, height: 20))
        context.setFillColor(CGColor(srgbRed: 0.6, green: 0.6, blue: 0.6, alpha: 1))
        context.fill(CGRect(x: 20, y: 0, width: 20, height: 20))
        let soft = try #require(context.makeImage()), sharp = DeckCover.sharpened(soft)
        #expect(sharp.width == 40 && sharp.height == 20)
        #expect(try edge(sharp) > edge(soft) + 5)
    }

    /// The mirrored art fills every band, and its fade only grows.
    @Test func theArtGoesOnToTheBandsLeft() {
        #expect(DeckCover.mirrors(art: 284, band: 284) == 1)
        #expect(DeckCover.mirrors(art: 284, band: 285) == 2)
        #expect(DeckCover.mirrors(art: 284, band: 1700) == 6)
        #expect(DeckCover.mirrors(art: 0, band: 800) == 1)
        #expect(DeckCover.fade.first?.shows == 0 && DeckCover.fade.last?.shows == 1)
        #expect(zip(DeckCover.fade, DeckCover.fade.dropFirst()).allSatisfy { $0.shows < $1.shows && $0.at < $1.at })
    }

    /// The art is never enlarged past what looks sharp, unless the band would stay open under it.
    @Test func theArtIsOnlyAsWideAsItIsSharp() {
        let picture = CGSize(width: 716, height: 1000)
        // The Mac's header: a wide, low band.
        let mac = DeckCover.sharpWidth(game: "magic-the-gathering", picture: picture, band: CGSize(width: 800, height: 92), displayScale: 2)
        #expect(mac < 290 && mac > 280, "\(mac)")
        // A small band has the pixels.
        #expect(DeckCover.sharpWidth(game: "magic-the-gathering", picture: picture, band: CGSize(width: 280, height: 92), displayScale: 2) == 280)
        for game in Games.all {
            for band in [CGSize(width: 402, height: 230), CGSize(width: 800, height: 92), CGSize(width: 1700, height: 92)] {
                let width = DeckCover.sharpWidth(game: game.id, picture: picture, band: band, displayScale: 3)
                let card = DeckCover.card(game: game.id, band: CGSize(width: width, height: band.height)), art = DeckCover.art(game: game.id)
                #expect(width <= band.width)
                // The art covers the band's height.
                #expect(art.height * card.height >= band.height - 1.5 || width == band.width, "\(game.id) \(band)")
            }
        }
    }
}
